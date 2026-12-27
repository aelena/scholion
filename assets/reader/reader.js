// The page that shows an e-book, inside the app's web view.
//
// The app calls the functions of `reader`, and hears back through `send`.
// lib/ui/reader/ebook/ebook_reader_engine.dart is the other side of both.
import { makeBook } from './foliate-js/view.js'
import * as CFI from './foliate-js/epubcfi.js'
import { clean, cleanText, resizable } from './clean.js'
import { around, depthOf, findText, linesOf, textOf, trimmed } from './words.js'

const send = (type, data = {}) =>
    globalThis.flutter_inappwebview.callHandler('reader', type, data)

const SVG = 'http://www.w3.org/2000/svg'

/** Bytes of a chapter that count as one page, whatever the text size. */
const PAGE = 1500

let view
let book
let look
let entries = []

// Where the window is.

/** Set while the page the user asked for is on its way to the screen. */
let asked = null
let lastPlace = null

const isFixed = () => view.isFixedLayout
const isLinear = section => section.linear !== 'no' && section.size > 0

const bytes = () => book.sections.reduce(
    (sum, section) => sum + (isLinear(section) ? section.size : 0), 0)

let pageCount = 1

/** Where chapter [index] starts and how much of the book it is, from 0 to 1. */
const spanOf = index => {
    const starts = view.getSectionFractions()
    const start = starts[index]
    const end = starts[index + 1]
    return isFixed() || !Number.isFinite(start) || !Number.isFinite(end)
        ? [index / book.sections.length, 1 / book.sections.length]
        : [start, end - start]
}

const pageAt = fraction =>
    Math.min(pageCount, Math.floor(fraction * pageCount + 1e-6) + 1)

const shown = () => {
    // A fixed layout knows its place only once it has shown a page.
    if (isFixed() && !view.lastLocation) return null
    const content = view.renderer.getContents()[0]
    const index = isFixed() ? view.renderer.index : content?.index
    return content && index >= 0 ? { ...content, index } : null
}

/** The part of chapter [index] in the window: where it starts, and its size. */
const windowIn = () => {
    const { renderer } = view
    if (isFixed()) return [0, 1]
    if (renderer.scrolled) {
        const all = renderer.viewSize
        return all ? [renderer.start / all, Math.min(1, renderer.size / all)] : [0, 1]
    }
    const pages = Math.max(1, renderer.pages - 2)
    return [Math.min(pages - 1, Math.max(0, renderer.page - 1)) / pages, 1 / pages]
}

const report = () => {
    const current = shown()
    if (!current || !view.lastLocation) return
    const [start, size] = spanOf(current.index)
    const [from, part] = windowIn()
    const top = from ? start + from * size : start
    const extent = Math.min(1, part * size)
    const isEnd = top + extent > 1 - 1e-3 / pageCount
    let page = isEnd ? pageCount : pageAt(top)
    if (asked) {
        asked.top ??= top
        // The page asked for can begin in the middle of what is shown.
        const last = pageAt(Math.max(top, top + extent - 1e-6))
        const isHere = Math.abs(asked.top - top) < 1e-9
        if (isHere && asked.page >= page - 1 && asked.page <= last + 1) page = asked.page
        else if (!isHere) asked = null
    }
    const { range, tocItem } = view.lastLocation
    let cfi = null
    try {
        cfi = CFI.collapse(view.getCFI(current.index, range))
    } catch { /* The place inside the chapter is lost, not the chapter. */ }
    lastPlace = { page, pageCount, cfi,
        offset: extent >= 1 || current.index === 0 && !from ? 0
            : Math.min(1, top / (1 - extent)),
        extent, entry: tocItem?.id ?? null, target: targetBox() }
    send('moved', lastPlace)
}

let isReporting = false
const reportSoon = () => {
    if (isReporting) return
    isReporting = true
    requestAnimationFrame(() => {
        isReporting = false
        report()
    })
}

// Going somewhere.

const goTo = async (target, page = null) => {
    asked = page ? { page } : null
    await view.goTo(target)
    reportSoon()
}

/** Shows the screen that holds [fraction] of the whole book. */
const goToFraction = async (fraction, page = null) => {
    asked = page ? { page } : null
    const wanted = Math.min(1, Math.max(0, fraction))
    const { sections } = book
    let index = -1
    for (let i = 0; i < sections.length; i++) {
        const [start, size] = spanOf(i)
        if (size > 0 && start <= wanted + 1e-9) index = i
    }
    if (index < 0) index = 0
    const [start, size] = spanOf(index)
    const depth = size ? Math.min(1, Math.max(0, (wanted - start) / size)) : 0
    await view.renderer.goTo({ index, anchor: () => {
        const { renderer } = view
        if (isFixed() || renderer.scrolled) return depth
        const last = renderer.pages - 3
        return last > 0
            ? Math.min(last, Math.floor(depth * (last + 1) + 1e-6)) / last : 0
    } })
    reportSoon()
}

/** Follows a scroll bar: only the newest of many places is worth loading. */
let wantedFraction = null
let isFollowing = false
const scrollTo = async offset => {
    const extent = lastPlace?.extent ?? 0
    wantedFraction = offset * (1 - extent)
    if (isFollowing) return
    isFollowing = true
    try {
        while (wantedFraction !== null) {
            const next = wantedFraction
            wantedFraction = null
            await goToFraction(next)
        }
    } finally {
        isFollowing = false
    }
}

/**
 * Moves on by [distance], or a page. Past the last chapter there is nothing,
 * which foliate-js does not check while scrolling, and then stops for good.
 */
const step = (isNext, distance) => {
    const { renderer } = view
    if (renderer.scrolled) {
        const isEdge = isNext ? renderer.viewSize - renderer.end <= 2 : renderer.start <= 0
        const index = shown()?.index ?? 0
        const rest = isNext ? book.sections.slice(index + 1) : book.sections.slice(0, index)
        if (isEdge && !rest.some(section => section.linear !== 'no')) return
    }
    return isNext ? view.next(distance) : view.prev(distance)
}

const STEP = 0.85
const turn = way => {
    const isRtl = book.dir === 'rtl'
    const isNext = way === 'next' || way === (isRtl ? 'left' : 'right')
    const distance = view.renderer.scrolled
        ? view.renderer.size * (way === 'up' || way === 'down' ? 0.12 : STEP)
        : undefined
    return step(isNext || way === 'down', distance)
}

// How the text looks.

const styles = () => {
    const { ink, paper, line, selection, isDark, size, font, lines } = look
    const serif = '"EB Garamond", Georgia, serif'
    const face = (file, more) => `@font-face { font-family: "EB Garamond"; ${more}
        src: url("${new URL(`../fonts/${file}`, location.href)}"); }`
    const before = `
        ${face('regular', 'font-weight: 400;')}
        ${face('italic', 'font-weight: 400; font-style: italic;')}
        ${face('medium', 'font-weight: 500 700;')}
        html { font-family: ${serif}; line-height: ${lines}; color: ${ink}; }
        a:any-link { text-decoration-color: ${line}; }`
    const after = `
        html { font-size: ${size}px !important; background: ${paper} !important; }
        body { background: transparent !important; }
        a:any-link { color: inherit !important; }
        ::selection { background: ${selection}; }
        ${[10, 13, 16, 18, 24, 32, 48].map((px, i) =>
        `font[size="${i + 1}"] { font-size: ${px / 16}rem; }`).join('\n')}
        ${look.forcesLines ? `html, body, p, li, blockquote, dd, dt, div
            { line-height: ${lines} !important; }` : ''}
        ${font === 'garamond' ? `html, body, body *:not(pre, pre *, code, kbd, samp, svg *)
            { font-family: ${serif} !important; }` : ''}
        ${isDark ? `html, body { color: ${ink} !important; }
            body *:not(svg, svg *) { color: inherit !important;
                background-color: transparent !important;
                border-color: ${line} !important; }` : ''}`
    return [before, after]
}

const applyLook = () => {
    document.documentElement.style.setProperty('--paper', look.paper)
    const { renderer } = view
    if (isFixed()) return
    const set = (name, value) => {
        if (renderer.getAttribute(name) !== value) renderer.setAttribute(name, value)
    }
    set('margin', `${look.margin}px`)
    set('gap', '6%')
    set('max-column-count', '1')
    set('max-block-size', '4000px')
    set('max-inline-size', `${look.width}px`)
    set('flow', look.flow === 'scrolling' ? 'scrolled' : 'paginated')
    renderer.setStyles(styles())
}

// What is marked and found.

let marks = []
/** Where each mark is: `{ key, index, cfi }`, or null when it is nowhere. */
const places = new Map()
let pressed = null
let found = []
let current = -1

const rangeOf = (cfi, doc) => {
    const range = view.resolveCFI(cfi).anchor(doc)
    return range?.startContainer ? range : null
}

const paint = (range, { color, line }) => () => {
    const group = document.createElementNS(SVG, 'g')
    group.setAttribute('fill', color)
    if (!look.isDark) group.style.mixBlendMode = 'multiply'
    const box = (x, y, width, height, fill) => {
        const el = document.createElementNS(SVG, 'rect')
        for (const [name, value] of Object.entries({ x, y, width, height }))
            el.setAttribute(name, value)
        if (fill) el.setAttribute('fill', fill)
        group.append(el)
    }
    for (const { left, top, right, bottom } of linesOf(range)) {
        box(left, top, right - left, bottom - top)
        if (line) box(left, bottom - 1, right - left, 1, line)
    }
    return group
}

let drawn = []
const draw = () => {
    if (isFixed()) return
    const content = shown()
    if (!content?.overlayer) return
    const { overlayer, doc, index } = content
    for (const key of drawn) overlayer.remove(key)
    drawn = []
    const add = (key, cfi, how) => {
        try {
            const range = rangeOf(cfi, doc)
            if (!range) return
            overlayer.add(key, range, paint(range, how))
            drawn.push(key)
        } catch (error) {
            console.warn(error)
        }
    }
    for (const mark of marks) {
        const place = places.get(mark.id)
        if (place?.index !== index) continue
        add(mark.id, place.cfi, {
            color: look.washes[mark.color] ?? look.washes.ochre,
            line: mark.id === pressed ? look.accent : null,
        })
    }
    found.forEach((match, i) => {
        if (match.index === index) add(`found ${i}`, match.cfi,
            { color: i === current ? look.foundCurrent : look.found })
    })
}

/** A chapter as a document of its own, with the same elements as on screen. */
const documentOf = async index => {
    const section = book.sections[index]
    if (!section?.createDocument) return null
    let doc = await section.createDocument()
    if (doc.querySelector('parsererror')) {
        // Loading it finds out that it is not the XHTML it claims to be.
        const isShown = shown()?.index === index
        await section.load()
        if (!isShown) section.unload?.()
        doc = await section.createDocument()
    }
    return clean(doc)
}

const keyOf = mark => `${mark.cfi} ${mark.text}`

const findMark = async mark => {
    let at = -1
    try {
        const { index, anchor } = view.resolveCFI(mark.cfi)
        const doc = await documentOf(index)
        if (doc) {
            at = index
            const range = anchor(doc)
            if (range?.startContainer && (!mark.text || textOf(range) === mark.text))
                return { index, cfi: mark.cfi, depth: depthOf(doc, range) }
        }
    } catch { /* The words may still be somewhere. */ }
    if (!mark.text) return null
    const order = [...book.sections.keys()].sort((a, b) =>
        Math.abs(a - at) - Math.abs(b - at))
    let best = null
    for (const index of at < 0 ? book.sections.keys() : order) {
        const doc = await documentOf(index).catch(() => null)
        if (!doc) continue
        for (const { range, fit } of findText(doc, mark.text, mark))
            if (!best || fit > best.fit) best = { fit, index,
                cfi: view.getCFI(index, range), depth: depthOf(doc, range) }
        // Its own chapter comes first, and is right when the words around fit.
        if (best && best.fit >= 8) break
    }
    return best
}

let markRun = 0
const placeMarks = async () => {
    const run = ++markRun
    const here = shown()?.index
    const waiting = marks.filter(mark => places.get(mark.id)?.key !== keyOf(mark))
    const indexOf = mark => {
        try {
            return view.resolveCFI(mark.cfi).index
        } catch {
            return -1
        }
    }
    waiting.sort((a, b) => (indexOf(b) === here) - (indexOf(a) === here))
    for (const mark of waiting) {
        const place = await findMark(mark).catch(() => null)
        if (run !== markRun) return
        const key = keyOf(mark)
        if (!place) {
            places.set(mark.id, { key, index: null })
            send('placed', { id: mark.id, page: null })
            continue
        }
        places.set(mark.id, { key, index: place.index, cfi: place.cfi })
        const [start, size] = spanOf(place.index)
        send('placed', { id: mark.id, page: pageAt(start + size * place.depth) })
        if (place.index === shown()?.index) draw()
        if (mark.id === pressed) reportSoon()
    }
}

// The place of what the row of words is about.

/** The part of the chapter's frame that can be seen, in the window. */
const frameOf = doc => {
    const frame = doc.defaultView?.frameElement
    if (!frame) return null
    const { left, top } = frame.getBoundingClientRect()
    const box = frame.parentElement.parentElement?.getBoundingClientRect?.()
    // How much a fixed page is made larger or smaller to fit.
    const scale = frame.offsetWidth
        ? frame.getBoundingClientRect().width / frame.offsetWidth : 1
    return { left, top, scale, seen: isFixed() || !box
        ? { left: 0, top: 0, right: innerWidth, bottom: innerHeight } : box }
}

const boxOf = range => {
    const frame = frameOf(range.startContainer.ownerDocument)
    if (!frame) return null
    let all = null
    for (const line of linesOf(range)) {
        const left = Math.max(frame.seen.left, line.left * frame.scale + frame.left)
        const right = Math.min(frame.seen.right, line.right * frame.scale + frame.left)
        const top = Math.max(frame.seen.top, line.top * frame.scale + frame.top)
        const bottom = Math.min(frame.seen.bottom, line.bottom * frame.scale + frame.top)
        if (right <= left || bottom <= top) continue
        all = all ? { left: Math.min(all.left, left), top: Math.min(all.top, top),
            right: Math.max(all.right, right), bottom: Math.max(all.bottom, bottom) }
            : { left, top, right, bottom }
    }
    return all
}

const selectedRange = () => {
    for (const { doc } of view?.renderer.getContents() ?? []) {
        const selection = doc?.getSelection()
        if (selection?.rangeCount && !selection.isCollapsed)
            return trimmed(selection.getRangeAt(0))
    }
    return null
}

const targetBox = () => {
    try {
        if (pressed) {
            const content = shown()
            const place = places.get(pressed)
            if (!place?.cfi || place.index !== content?.index) return null
            const range = rangeOf(place.cfi, content.doc)
            return range ? boxOf(range) : null
        }
        const range = selectedRange()
        return range ? boxOf(range) : null
    } catch {
        return null
    }
}

// Selecting and pressing.

let hasSelection = false
let isPointerDown = false
let pointerType = 'mouse'
let selecting = null

const reportSelection = () => {
    clearTimeout(selecting)
    const range = selectedRange()
    if (!range) {
        if (hasSelection) send('selected', { text: null })
        hasSelection = false
        return
    }
    hasSelection = true
    pressed = null
    draw()
    const index = shown()?.index
    const text = textOf(range)
    send('selected', { text, box: boxOf(range),
        // A page with a fixed layout offers no place to draw a highlight.
        ...(isFixed() ? {} : { cfi: view.getCFI(index, range), ...around(range) }) })
}

const press = id => {
    pressed = id
    draw()
    send('pressed', { id, box: targetBox() })
}

const clearTarget = () => {
    pressed = null
    hasSelection = false
    view?.deselect()
    draw()
}

/** Whether the last press began while something was selected or pressed. */
let hadTarget = false
let tapping = null

const onPointerDown = event => {
    isPointerDown = true
    pointerType = event.pointerType
    hadTarget = hasSelection || pressed !== null
    clearTimeout(tapping)
}
const onPointerUp = () => {
    isPointerDown = false
    setTimeout(reportSelection)
}

const markAt = (doc, x, y) => {
    if (isFixed()) return null
    let best = null
    for (const mark of marks) {
        const place = places.get(mark.id)
        if (!place?.cfi || place.index !== shown()?.index) continue
        const lines = linesOf(rangeOf(place.cfi, doc))
        if (!lines.some(line => x >= line.left && x < line.right
            && y >= line.top && y < line.bottom)) continue
        // The smallest, because it may lie inside another.
        const size = lines.reduce((sum, line) => sum + line.right - line.left, 0)
        if (!best || size < best.size) best = { id: mark.id, size }
    }
    return best?.id
}

/** The outer part of a touch screen that turns the page. */
const EDGE = 0.18

const onClick = (event, doc) => {
    if (event.target.closest?.('a[href]')) return
    if (doc && selectedRange()) return
    const id = doc && markAt(doc, event.clientX, event.clientY)
    if (id) return press(id)
    if (hadTarget) {
        clearTarget()
        send('cleared')
        return
    }
    const frame = doc && frameOf(doc)
    const x = frame ? event.clientX * frame.scale + frame.left : event.clientX
    if (!view.renderer.scrolled) {
        const isEdge = pointerType === 'touch' || !doc
        if (isEdge && x < innerWidth * (doc ? EDGE : 0.5)) return turn('left')
        if (isEdge && x > innerWidth * (doc ? 1 - EDGE : 0.5)) return turn('right')
    }
    // The second press of a double click selects a word instead.
    tapping = setTimeout(() => {
        if (!selectedRange()) send('tapped')
    }, pointerType === 'touch' ? 0 : 250)
}

const onKey = event => {
    if (event.isComposing || ['Control', 'Shift', 'Alt', 'Meta'].includes(event.key)) return
    const isCommand = event.ctrlKey || event.metaKey
    // The web view copies by itself, and widens a selection with Shift.
    if (isCommand && ['c', 'a'].includes(event.key.toLowerCase())) return
    if (event.shiftKey && event.key.startsWith('Arrow')) return
    event.preventDefault()
    send('key', { key: event.key, control: event.ctrlKey, shift: event.shiftKey,
        alt: event.altKey, meta: event.metaKey })
}

let wheeled = 0
let turnedAt = 0
const onWheel = event => {
    const now = performance.now()
    if (event.ctrlKey) {
        event.preventDefault()
        if (now - turnedAt < 80) return
        turnedAt = now
        send('zoomed', { isIn: event.deltaY < 0 })
        return
    }
    const { renderer } = view
    const delta = Math.abs(event.deltaY) >= Math.abs(event.deltaX)
        ? event.deltaY : event.deltaX
    const isDown = delta > 0
    if (renderer.scrolled) {
        const isAtEdge = isDown ? renderer.viewSize - renderer.end <= 2 : renderer.start <= 0
        if (!isAtEdge) return void (wheeled = 0)
    } else event.preventDefault()
    if (now - turnedAt < 250) return
    if (Math.sign(wheeled) !== Math.sign(delta)) wheeled = 0
    wheeled += event.deltaMode ? delta * 40 : delta
    if (Math.abs(wheeled) < (renderer.scrolled ? 200 : 50)) return
    wheeled = 0
    turnedAt = now
    step(isDown)
}

/** While scrolling, a finger pulls the next chapter in from the edge. */
let pull = null
const PULL = 70
const onTouchStart = event => {
    const { renderer } = view
    if (!renderer.scrolled || event.touches.length !== 1) return void (pull = null)
    pull = { y: event.touches[0].screenY, isEnd: renderer.viewSize - renderer.end <= 2,
        isStart: renderer.start <= 0 }
}
const onTouchEnd = event => {
    if (!pull || selectedRange()) return
    const moved = event.changedTouches[0].screenY - pull.y
    if (pull.isEnd && moved < -PULL) step(true)
    else if (pull.isStart && moved > PULL) step(false)
    pull = null
}

const listen = (target, doc = null) => {
    target.addEventListener('pointerdown', onPointerDown)
    target.addEventListener('pointerup', onPointerUp)
    target.addEventListener('pointercancel', onPointerUp)
    target.addEventListener('click', event => onClick(event, doc))
    target.addEventListener('dblclick', () => clearTimeout(tapping))
    target.addEventListener('keydown', onKey)
    target.addEventListener('wheel', onWheel, { passive: false })
    target.addEventListener('contextmenu', event => event.preventDefault())
    target.addEventListener('dragstart', event => event.preventDefault())
    if (!doc) return
    target.addEventListener('touchstart', onTouchStart, { passive: true })
    target.addEventListener('touchend', onTouchEnd)
    target.addEventListener('selectionchange', () => {
        clearTimeout(selecting)
        if (isPointerDown && pointerType === 'mouse') {
            // The words beside a selection go while another one is being made.
            if (hasSelection) send('selected', { text: null })
            hasSelection = false
        } else selecting = setTimeout(reportSelection, 200)
    })
}

// Finding words in the book.

const fold = letter => letter.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '')

let findRun = 0
const reportFound = isRunning => send('found',
    { count: found.length, current: current < 0 ? null : current + 1, isRunning })

const showFound = async index => {
    if (!found.length) return
    current = (index + found.length) % found.length
    reportFound(false)
    await goTo(found[current].cfi)
    draw()
}

const find = async text => {
    const run = ++findRun
    found = []
    current = -1
    draw()
    if (!text) return
    const here = shown()?.index ?? 0
    const from = lastPlace?.cfi
    for (const index of book.sections.keys()) {
        const doc = await documentOf(index).catch(() => null)
        if (run !== findRun) return
        if (!doc) continue
        const matches = findText(doc, text, { fold })
        if (!matches.length) continue
        for (const { range } of matches) found.push({ index, cfi: view.getCFI(index, range) })
        reportFound(true)
        if (index === here) draw()
    }
    if (!found.length) return reportFound(false)
    const next = found.findIndex(match => match.index > here || match.index === here
        && (!from || CFI.compare(match.cfi, from) >= 0))
    await showFound(Math.max(0, next))
}

// The table of contents.

const readContents = async () => {
    const bySection = new Map()
    const all = []
    const walk = async items => {
        const result = []
        for (const item of items ?? []) {
            const entry = { id: item.id, title: item.label ?? '', href: item.href ?? null,
                page: null, children: [] }
            try {
                const [id, fragment] = await book.splitTOCHref(item.href) ?? []
                const index = book.sections.findIndex(section => section.id === id)
                if (index >= 0) {
                    all.push(entry)
                    if (!bySection.has(index)) bySection.set(index, [])
                    bySection.get(index).push({ entry, fragment })
                } else entry.href = null
            } catch {
                entry.href = null
            }
            entry.children = await walk(item.subitems)
            result.push(entry)
        }
        return result
    }
    const tree = await walk(book.toc)
    for (const [index, list] of bySection) {
        const [start, size] = spanOf(index)
        const needsDepth = list.some(({ fragment }) => fragment) && !isFixed()
        const doc = needsDepth ? await documentOf(index).catch(() => null) : null
        for (const { entry, fragment } of list) {
            let depth = 0
            try {
                const el = doc && fragment ? book.getTOCFragment(doc, fragment) : null
                if (el) {
                    const range = doc.createRange()
                    range.setStartBefore(el)
                    depth = depthOf(doc, range)
                }
            } catch { /* Then it is said to be where its chapter starts. */ }
            entry.page = pageAt(start + size * depth)
        }
    }
    entries = all
    send('contents', { entries: tree })
}

// Opening.

/** [isRaw] leaves out the cleaning, to test the policy by itself. */
const secure = isRaw => {
    book.transformTarget?.addEventListener('data', ({ detail }) => {
        if (isRaw) return
        const change = how =>
            detail.data = Promise.resolve(detail.data).then(data =>
                typeof data === 'string' ? how(data) : data)
        if (/^(application\/xhtml\+xml|text\/html|image\/svg\+xml)$/.test(detail.type))
            change(text => cleanText(text, detail.type))
        else if (detail.type === 'text/css') change(resizable)
    })
    // MOBI and AZW3 have no such event for their chapters, but write each one
    // out with this before it is shown.
    if ('serializer' in book && !isRaw) book.serializer = {
        serializeToString: doc => new XMLSerializer().serializeToString(clean(doc)),
    }
}

const open = async options => {
    try {
        look = options.look
        marks = options.marks
        document.documentElement.style.setProperty('--paper', look.paper)
        const response = await fetch('../book')
        if (!response.ok) throw new Error('The file is gone')
        book = await makeBook(new File([await response.blob()], 'book'))
        if (!book.sections?.length) throw new Error('The book is empty')
        secure(options.isRaw)
        view = document.createElement('foliate-view')
        document.body.append(view)
        view.addEventListener('load', ({ detail: { doc } }) => listen(doc, doc))
        view.addEventListener('create-overlay', () => queueMicrotask(draw))
        view.addEventListener('relocate', () => {
            draw()
            reportSoon()
        })
        view.addEventListener('external-link', event => {
            event.preventDefault()
            send('address', { href: event.detail.href_ ?? event.detail.href })
        })
        view.addEventListener('link', () => {
            asked = null
            send('leaving')
        })
        await view.open(book)
        view.renderer.addEventListener('scroll', () => {
            if (view.renderer.scrolled) reportSoon()
        })
        listen(document)
        applyLook()
        pageCount = isFixed() ? book.sections.length
            : Math.max(1, Math.ceil(bytes() / PAGE))
        if (options.start) await view.goTo(options.start)
        if (!shown()) await view.renderer.goTo({
            index: Math.max(0, book.sections.findIndex(section => section.linear !== 'no')) })
        if (!shown()) throw new Error('Nothing to show')
        send('opened', { isFixed: isFixed() })
        report()
        await readContents()
        await placeMarks()
    } catch (error) {
        console.error(error)
        send('failed', { reason: `${error}` })
    }
}

globalThis.reader = {
    open, goTo, goToFraction, scrollTo, turn, find, clearTarget,
    goToPage: page => goToFraction((page - 1) / pageCount, page),
    findNext: () => showFound(current + 1),
    findPrevious: () => showFound(current - 1),
    setLook(next) {
        look = next
        if (!view?.renderer) return
        applyLook()
        draw()
        reportSoon()
    },
    showMarks(next) {
        marks = next
        if (pressed && !marks.some(mark => mark.id === pressed)) pressed = null
        for (const id of places.keys())
            if (!marks.some(mark => mark.id === id)) places.delete(id)
        if (!view?.renderer) return
        draw()
        placeMarks()
    },
    async goToMark(id, isPressed) {
        const mark = marks.find(mark => mark.id === id)
        if (!mark) return
        if (places.get(id)?.key !== keyOf(mark)) {
            const place = await findMark(mark).catch(() => null)
            places.set(id, { key: keyOf(mark), index: place?.index ?? null, cfi: place?.cfi })
        }
        const place = places.get(id)
        if (isPressed) view.deselect()
        const before = pressed
        pressed = id
        if (place.cfi && !targetBox()) {
            send('leaving')
            await goTo(place.cfi)
        }
        pressed = isPressed ? id : before
        hasSelection = false
        draw()
        if (isPressed) send('pressed', { id, box: targetBox() })
    },
    /** For tests: the words under each highlight as it is painted. */
    painted: () => drawn.map(key => {
        const { doc, overlayer } = shown()
        const place = places.get(key)
        const words = place && linesOf(rangeOf(place.cfi, doc))
        const boxes = [...overlayer.element.querySelectorAll('g')][drawn.indexOf(key)]
        const first = boxes?.querySelector('rect')?.getBoundingClientRect()
        const frame = doc.defaultView.frameElement.getBoundingClientRect()
        return { id: key, text: place && textOf(rangeOf(place.cfi, doc)),
            off: first && words?.[0] ? Math.max(
                Math.abs(first.left - frame.left - words[0].left),
                Math.abs(first.top - frame.top - words[0].top)) : null }
    }),
}

const start = () => send('ready')
if (globalThis.flutter_inappwebview?.callHandler) start()
else addEventListener('flutterInAppWebViewPlatformReady', start, { once: true })
