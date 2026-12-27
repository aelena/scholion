"""Makes the fixtures committed under assets/. Needs Pillow, numpy and calibre's ebook-convert.

All text is written here, so nothing copyrighted enters the repository.
"""
import pathlib, random, subprocess, tempfile, zipfile
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
WORDS = ("margin note reader scholar passage thread argument chapter evidence memory "
         "reading quiet paper ink question answer slow careful linked idea").split()


def scans():
    """Six A4 pages at 300 dpi with paper grain, about the weight of a real grey scan."""
    out = ROOT / "assets/scans"
    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf", 44)
    for n in range(6):
        rng, noise = random.Random(n), np.random.default_rng(n)
        page = Image.new("L", (2480, 3508), 236)
        draw = ImageDraw.Draw(page)
        for row in range(48):
            line = ""
            while draw.textlength(line, font=font) < 1900:
                line += rng.choice(WORDS) + " "
            draw.text((260, 260 + row * 62), line, font=font, fill=45)
        page = page.rotate(rng.uniform(-0.8, 0.8), fillcolor=230).filter(ImageFilter.GaussianBlur(0.8))
        grain = noise.integers(-7, 8, (3508, 2480), dtype=np.int16)
        pixels = np.clip(np.asarray(page, dtype=np.int16) + grain, 0, 255).astype(np.uint8)
        Image.fromarray(pixels).save(out / f"scan{n}.jpg", quality=55)


def azw3():
    """A plain three-chapter book, converted to AZW3 by calibre."""
    rng = random.Random(1)
    with tempfile.TemporaryDirectory() as tmp:
        epub = pathlib.Path(tmp) / "plain.epub"
        with zipfile.ZipFile(epub, "w") as z:
            z.writestr("mimetype", "application/epub+zip")
            z.writestr("META-INF/container.xml", '<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="book.opf" media-type="application/oebps-package+xml"/></rootfiles></container>')
            items = "".join(f'<item id="c{i}" href="c{i}.xhtml" media-type="application/xhtml+xml"/>' for i in range(3))
            spine = "".join(f'<itemref idref="c{i}"/>' for i in range(3))
            z.writestr("book.opf", f'<package xmlns="http://www.idpf.org/2007/opf" version="2.0" unique-identifier="id"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Plain AZW3 test book</dc:title><dc:language>en</dc:language><dc:identifier id="id">scholion-spike-azw3</dc:identifier></metadata><manifest>{items}</manifest><spine>{spine}</spine></package>')
            for i in range(3):
                paras = "".join("<p>" + " ".join(rng.choice(WORDS) for _ in range(90)) + ".</p>" for _ in range(8))
                target = "<p>Before it, the second chapter keeps a sentence worth marking for later, and more after it.</p>" if i == 1 else ""
                z.writestr(f"c{i}.xhtml", f'<html xmlns="http://www.w3.org/1999/xhtml"><head><title>Chapter {i + 1}</title></head><body><h1>Chapter {i + 1}</h1>{paras}{target}{paras}</body></html>')
        subprocess.run(["ebook-convert", epub, ROOT / "assets/books/plain.azw3"], check=True, stdout=subprocess.DEVNULL)


if __name__ == "__main__":
    scans()
    azw3()
