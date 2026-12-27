// Makes a chapter harmless and its text resizable, before it is shown.
//
// The Content Security Policy is what keeps scripts and the network out. This
// removes what the policy would block, because a blocked page change leaves a
// blank chapter, and the few things that no policy covers.

const XHTML = 'http://www.w3.org/1999/xhtml'

const UNWANTED = [
    'script', 'iframe', 'object', 'embed', 'base', 'meta[http-equiv]',
    // Such as `preconnect`, which would call an outside server.
    'link:not([rel~="stylesheet" i])',
].join()

/**
 * Cleans [doc] in place. In the text, what goes leaves an empty element behind:
 * the address of a highlight (its CFI) counts elements, and has to mean the
 * same words in this app and in any other.
 */
export const clean = doc => {
    for (const el of doc.querySelectorAll(UNWANTED)) {
        if (!doc.body?.contains(el)) {
            el.remove()
            continue
        }
        const gap = doc.createElementNS(XHTML, 'span')
        gap.setAttribute('hidden', '')
        if (el.id) gap.id = el.id
        el.replaceWith(gap)
    }
    for (const el of doc.querySelectorAll('*'))
        for (const { name } of [...el.attributes])
            if (/^on/i.test(name)) el.removeAttribute(name)
    for (const el of doc.querySelectorAll('style'))
        el.textContent = resizable(el.textContent)
    for (const el of doc.querySelectorAll('[style]'))
        el.setAttribute('style', resizable(el.getAttribute('style')))
    return doc
}

export const cleanText = (text, type) => {
    const doc = new DOMParser().parseFromString(text, type)
    return doc.querySelector('parsererror') ? text : write(clean(doc))
}

/** Without a doctype, a chapter once made taller would never shrink again. */
export const write = doc =>
    (doc.contentType === 'text/html' && !doc.doctype ? '<!DOCTYPE html>' : '')
    + new XMLSerializer().serializeToString(doc)

const PIXELS = { px: 1, pt: 4 / 3, pc: 16, in: 96, cm: 96 / 2.54, mm: 96 / 25.4 }

/** Turns fixed text sizes into ones that follow the size the user chose. */
export const resizable = css => css.replace(
    /((?:font-size|line-height)\s*:\s*)(\d*\.?\d+)(px|pt|pc|in|cm|mm)\b/gi,
    (_, name, size, unit) =>
        `${name}${+(size * PIXELS[unit.toLowerCase()] / 16).toFixed(4)}rem`)
