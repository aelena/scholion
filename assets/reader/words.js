// The words of a range, as they are stored with a highlight, and finding them
// again.

const BLOCK = 'p, div, li, h1, h2, h3, h4, h5, h6, blockquote, td, th, dt, dd, '
    + 'pre, section, article, figure, figcaption, body'

const SKIPPED = 'script, style, [hidden]'

/** The pieces of text in [range], in order: a node and the part inside. */
export const pieces = range => {
    const root = range.commonAncestorContainer
    const doc = root.ownerDocument ?? root
    const found = []
    const add = node => {
        const start = node === range.startContainer ? range.startOffset : 0
        const end = node === range.endContainer ? range.endOffset : node.length
        if (end > start && !node.parentElement?.closest(SKIPPED))
            found.push({ node, start, end })
    }
    if (root.nodeType === 3 || root.nodeType === 4) {
        add(root)
        return found
    }
    const walker = doc.createTreeWalker(
        root, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_CDATA_SECTION)
    for (let node; (node = walker.nextNode());) {
        const side = range.comparePoint(node, 0)
        if (side > 0) break
        if (range.intersectsNode(node)) add(node)
    }
    return found
}

const blockOf = node => node.parentElement?.closest(BLOCK)

/** Readable text of [found], and which letter of which piece each one is. */
const read = found => {
    let text = ''
    const from = []
    let last
    for (const { node, start, end } of found) {
        const block = blockOf(node)
        if (last && last !== block && text && !text.endsWith(' ')) {
            text += ' '
            from.push([node, start])
        }
        last = block
        for (let i = start; i < end; i++) {
            let letter = node.data[i]
            if (letter === '\u00ad') continue
            if (/\s/.test(letter)) {
                if (!text || text.endsWith(' ')) continue
                letter = ' '
            }
            text += letter
            from.push([node, i])
        }
    }
    return { text, from }
}

export const textOf = range => read(pieces(range)).text.trim()

/** [range] without the blanks at its ends. Null when there is nothing else. */
export const trimmed = range => {
    const found = pieces(range)
    const isBlank = ({ node }, i) => /\s/.test(node.data[i])
    let first, last
    for (const piece of found) for (let i = piece.start; i < piece.end; i++)
        if (!isBlank(piece, i)) {
            first ??= [piece.node, i]
            last = [piece.node, i + 1]
        }
    if (!first) return null
    const result = range.cloneRange()
    result.setStart(...first)
    result.setEnd(...last)
    return result
}

const QUOTED = 32

const all = doc => {
    const range = doc.createRange()
    range.selectNodeContents(doc.body ?? doc.documentElement)
    return range
}

/** The words just before and after [range]. */
export const around = range => {
    const doc = range.startContainer.ownerDocument
    const before = all(doc)
    before.setEnd(range.startContainer, range.startOffset)
    const after = all(doc)
    after.setStart(range.endContainer, range.endOffset)
    // Only the nearest pieces, because a chapter can be long.
    const near = pieces(before)
    let length = 0
    let from = near.length
    while (from > 0 && length < QUOTED * 4)
        length += near[--from].node.length
    const next = pieces(after)
    let to = 0
    for (length = 0; to < next.length && length < QUOTED * 4; to++)
        length += next[to].node.length
    return {
        prefix: read(near.slice(from)).text.slice(-QUOTED),
        suffix: read(next.slice(0, to)).text.slice(0, QUOTED),
    }
}

/** How far into its chapter [range] starts, from 0 to 1, by letters. */
export const depthOf = (doc, range) => {
    const count = found => found.reduce((sum, x) => sum + x.end - x.start, 0)
    const before = all(doc)
    const total = count(pieces(before))
    before.setEnd(range.startContainer, range.startOffset)
    return total ? count(pieces(before)) / total : 0
}

const sameEnd = (a, b) => {
    let n = 0
    while (n < a.length && n < b.length && a.at(-1 - n) === b.at(-1 - n)) n++
    return n
}
const sameStart = (a, b) => {
    let n = 0
    while (n < a.length && n < b.length && a[n] === b[n]) n++
    return n
}

/**
 * Every place in [doc] that reads [text], as ranges. With [prefix] and
 * [suffix], how well each one fits them. [fold] makes letters equal.
 */
export const findText = (doc, text, { prefix = '', suffix = '', fold = x => x } = {}) => {
    const { text: whole, from } = read(pieces(all(doc)))
    // Folding must keep every letter in its place.
    const folded = Array.from({ length: whole.length }, (_, i) => {
        const letter = fold(whole[i])
        return letter.length === 1 ? letter : whole[i]
    }).join('')
    const wanted = Array.from({ length: text.length }, (_, i) => {
        const letter = fold(text[i])
        return letter.length === 1 ? letter : text[i]
    }).join('').replace(/\s+/g, ' ')
    const found = []
    if (!wanted.trim()) return found
    for (let at = -1; (at = folded.indexOf(wanted, at + 1)) >= 0;) {
        const end = at + wanted.length
        const range = doc.createRange()
        range.setStart(...from[at])
        const [node, offset] = from[end - 1]
        range.setEnd(node, Math.min(offset + 1, node.length))
        found.push({
            range,
            fit: sameEnd(whole.slice(0, at), prefix) + sameStart(whole.slice(end), suffix),
        })
    }
    return found
}

/** One box for each line of [range], in the coordinates of its chapter. */
export const linesOf = range => {
    const lines = []
    for (const { node, start, end } of pieces(range)) {
        // The breaks between paragraphs in the file have no place on the page.
        if (!node.data.slice(start, end).trim()) continue
        const part = node.ownerDocument.createRange()
        part.setStart(node, start)
        part.setEnd(node, end)
        for (const { left, top, right, bottom } of part.getClientRects()) {
            if (right - left < 0.5 || bottom <= top) continue
            const last = lines.at(-1)
            const shared = last
                && Math.min(last.bottom, bottom) - Math.max(last.top, top)
            if (last && shared > Math.min(last.bottom - last.top, bottom - top) / 2
                && left >= last.left - 1 && left - last.right < bottom - top) {
                last.right = Math.max(last.right, right)
                last.top = Math.min(last.top, top)
                last.bottom = Math.max(last.bottom, bottom)
            } else lines.push({ left, top, right, bottom })
        }
    }
    return lines
}
