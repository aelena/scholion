import '../foliate-js/view.js'
import { Overlayer } from '../foliate-js/overlayer.js'

const PHRASE = 'keeps a sentence worth marking'
const BOOKS = { epub: '../hostile.epub', azw3: '../books/plain.azw3' }
const $ = id => document.getElementById(id)
const wait = ms => new Promise(resolve => setTimeout(resolve, ms))

let view
let fontSize = 100
let current = 'epub'
let selected // CFI of the last non-empty selection
const highlights = { epub: new Set(), azw3: new Set() }

const style = () => `html { font-size: ${fontSize}% } p { line-height: 1.5 }`

/** Removes what the policy would block anyway, so that a blocked page change cannot blank the chapter. */
function disarm(text, type) {
    const doc = new DOMParser().parseFromString(text, type)
    if (doc.querySelector('parsererror')) return text
    for (const el of doc.querySelectorAll('script, iframe, object, embed, meta[http-equiv]')) el.remove()
    return new XMLSerializer().serializeToString(doc)
}

async function open(name, { raw = false } = {}) {
    view?.close()
    view?.remove()
    current = name
    selected = null
    view = document.createElement('foliate-view')
    document.querySelector('main').append(view)
    view.addEventListener('load', ({ detail: { doc, index } }) => {
        doc.addEventListener('selectionchange', () => {
            const selection = doc.getSelection()
            if (!selection.rangeCount || selection.isCollapsed) return
            selected = view.getCFI(index, selection.getRangeAt(0))
            $('status').value = `Selected: ${selection.toString().slice(0, 40)}`
        })
    })
    view.addEventListener('create-overlay', () => {
        for (const value of highlights[current]) view.addAnnotation({ value })
    })
    view.addEventListener('draw-annotation', ({ detail: { draw } }) =>
        draw(Overlayer.highlight, { color: '#d9a441' }))
    view.addEventListener('external-link', event => {
        event.preventDefault()
        $('status').value = 'Outside link stopped'
    })
    // A File, not a URL, because foliate-js tells formats apart by content and name.
    const url = new URL(BOOKS[name], location.href)
    const blob = await (await fetch(url)).blob()
    await view.open(new File([blob], url.pathname.split('/').pop()))
    if (!raw) view.book.transformTarget?.addEventListener('data', ({ detail }) => {
        if (detail.type === 'application/xhtml+xml' || detail.type === 'text/html')
            detail.data = Promise.resolve(detail.data).then(text => disarm(text, detail.type))
    })
    view.renderer.setStyles(style())
    await view.goTo(1)
}

function resize(size) {
    fontSize = Math.min(300, Math.max(60, size))
    view.renderer.setStyles(style())
    $('status').value = `Text ${fontSize}%`
}

async function highlight() {
    if (!selected) return
    highlights[current].add(selected)
    await view.addAnnotation({ value: selected })
    $('status').value = selected
    view.deselect()
}

function findPhrase(doc) {
    const walker = doc.createTreeWalker(doc.body, NodeFilter.SHOW_TEXT)
    for (let node; (node = walker.nextNode());) {
        const at = node.data.indexOf(PHRASE)
        if (at < 0) continue
        const range = doc.createRange()
        range.setStart(node, at)
        range.setEnd(node, at + PHRASE.length)
        return range
    }
}

/** Largest distance in px between the painted highlight and the words, or null if nothing is painted. */
function highlightOffset(cfi) {
    const { doc, overlayer } = view.renderer.getContents()[0]
    const words = [...view.resolveCFI(cfi).anchor(doc).getClientRects()]
    const painted = [...overlayer.element.querySelectorAll('rect')].map(el => el.getBoundingClientRect())
    if (!painted.length || painted.length !== words.length) return null
    const frame = doc.defaultView.frameElement.getBoundingClientRect()
    return Math.max(...words.flatMap((word, i) => [
        Math.abs(word.left + frame.left - painted[i].left),
        Math.abs(word.top + frame.top - painted[i].top),
        Math.abs(word.width - painted[i].width),
    ]))
}

async function settledOffset(cfi) {
    let offset = null
    for (let i = 0; i < 40; i++) {
        offset = highlightOffset(cfi)
        if (offset !== null && offset < 1) break
        await wait(50)
    }
    return offset === null ? null : Math.round(offset * 100) / 100
}

const wordsAt = cfi => view.resolveCFI(cfi).anchor(view.renderer.getContents()[0].doc).toString()

async function checkBook(name) {
    const result = {}
    const started = performance.now()
    fontSize = 100
    await open(name)
    result.openMs = Math.round(performance.now() - started)

    const { doc, index } = view.renderer.getContents()[0]
    const range = findPhrase(doc)
    result.title = view.book.metadata?.title
    result.phraseFound = !!range
    doc.getSelection().setBaseAndExtent(
        range.startContainer, range.startOffset, range.endContainer, range.endOffset)
    await wait(200)
    result.selectionEvent = !!selected
    const cfi = view.getCFI(index, range)
    result.cfi = cfi
    selected = cfi
    await highlight()
    await view.goTo(cfi)
    result.offsetPx = await settledOffset(cfi)

    const before = view.resolveCFI(cfi).anchor(doc).getBoundingClientRect()
    resize(180)
    await wait(500)
    const after = view.resolveCFI(cfi).anchor(doc).getBoundingClientRect()
    result.textMovedOnResize = before.left !== after.left || before.top !== after.top
    result.sameWordsAfterResize = wordsAt(cfi) === PHRASE
    result.offsetPxAfterResize = await settledOffset(cfi)

    await open(name)
    await view.goTo(cfi)
    result.sameWordsAfterReopen = wordsAt(cfi) === PHRASE
    result.offsetPxAfterReopen = await settledOffset(cfi)
    highlights[name].clear()
    return result
}

/** What the hostile chapter managed to do in this page. */
async function attack(options) {
    window.bookScriptRan = undefined
    await (await fetch('../leaks')).json() // empty the list
    await open('epub', options).catch(() => {})
    await wait(2500)
    return {
        scriptsRan: (window.bookScriptRan ?? '').trim(),
        requests: await (await fetch('../leaks')).json(),
        chapterStillShown: !!view.renderer.getContents()[0]?.doc?.body,
    }
}

async function check() {
    if (location.pathname.endsWith('/unsafe.html')) {
        sessionStorage.setItem('withoutPolicy', JSON.stringify(await attack({ raw: true })))
        location.replace('reader.html?check')
        return
    }
    const report = { userAgent: navigator.userAgent }
    try {
        report.withoutPolicy = JSON.parse(sessionStorage.getItem('withoutPolicy'))
        report.withPolicy = await attack({ raw: true })
        report.withPolicyAndCleaning = await attack()
        report.epub = await checkBook('epub')
        report.azw3 = await checkBook('azw3')
    } catch (error) {
        report.error = `${error}\n${error.stack}`
    }
    await fetch('../report', { method: 'POST', body: JSON.stringify(report) })
    $('status').value = 'Check finished'
}

$('epub').onclick = () => open('epub')
$('azw3').onclick = () => open('azw3')
$('prev').onclick = () => view.goLeft()
$('next').onclick = () => view.goRight()
$('smaller').onclick = () => resize(fontSize - 20)
$('larger').onclick = () => resize(fontSize + 20)
$('highlight').onclick = highlight
// Keep the text selected when the button is pressed.
$('highlight').onpointerdown = event => event.preventDefault()

if (location.search === '?check') check()
else open('epub').then(() => { $('status').value = 'Select some words, then Highlight' })
