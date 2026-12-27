import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// The sentence both test books contain in their second chapter.
const phrase = 'keeps a sentence worth marking';

/// A three-chapter EPUB whose second chapter tries every way out we could think of.
///
/// Each attempt asks [trap] for its own path, so the server can name what leaked.
Uint8List hostileEpub(Uri trap) {
  String url(String name) => trap.resolve('/trap/$name').toString();
  final rng = Random(1);
  const words = ['margin', 'note', 'reader', 'scholar', 'passage', 'thread', 'argument', 'quiet'];
  String filler() =>
      [for (var p = 0; p < 8; p++) '<p>${List.generate(90, (_) => words[rng.nextInt(words.length)]).join(' ')}.</p>']
          .join();
  String chapter(String head, String body) =>
      '<?xml version="1.0" encoding="utf-8"?>\n<html xmlns="http://www.w3.org/1999/xhtml" '
      'xmlns:xlink="http://www.w3.org/1999/xlink"><head><title>Chapter</title>$head</head><body>$body</body></html>';
  String mark(String how) => "top.bookScriptRan=(top.bookScriptRan||'')+' $how'";

  final attacks =
      '''
<script>${mark('inline')}; fetch('${url('script-fetch')}')</script>
<script src="book.js"></script>
<script src="${url('remote-script.js')}"></script>
<img src="missing.png" alt="" onerror="${mark('onerror')}"/>
<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1" onload="${mark('svg-onload')}"><script>${mark('svg-script')}</script>
<image xlink:href="${url('svg-image.png')}" width="1" height="1"/></svg>
<img src="${url('image.png')}" alt=""/>
<img srcset="${url('srcset.png')} 1x" alt=""/>
<video src="${url('video.mp4')}" autoplay="autoplay"></video>
<audio src="${url('audio.mp3')}" autoplay="autoplay"></audio>
<object data="${url('object')}"></object>
<embed src="${url('embed')}"/>
<iframe src="${url('iframe')}"></iframe>
<iframe srcdoc="&lt;script&gt;${mark('srcdoc')}&lt;/script&gt;"></iframe>
<div style="background: url(${url('style-attribute.png')}); width: 5px; height: 5px"></div>''';
  const refresh = 'refresh';
  final head =
      '''
<meta http-equiv="$refresh" content="0; url=${url('meta-refresh')}"/>
<link rel="stylesheet" href="${url('stylesheet.css')}"/>
<link rel="prefetch" href="${url('prefetch')}"/>
<link rel="preload" as="image" href="${url('preload.png')}"/>
<link rel="icon" href="${url('icon.png')}"/>
<style>@import url("${url('css-import.css')}"); @font-face { font-family: Trap; src: url("${url('font.woff2')}"); } h1 { font-family: Trap; }</style>''';

  final files = {
    'META-INF/container.xml':
        '<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
        '<rootfiles><rootfile full-path="book.opf" media-type="application/oebps-package+xml"/></rootfiles></container>',
    'book.opf':
        '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id">'
        '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Hostile test book</dc:title>'
        '<dc:language>en</dc:language><dc:identifier id="id">scholion-spike</dc:identifier></metadata><manifest>'
        '${[for (var i = 0; i < 3; i++) '<item id="c$i" href="c$i.xhtml" media-type="application/xhtml+xml"${i == 1 ? ' properties="scripted"' : ''}/>'].join()}'
        '<item id="js" href="book.js" media-type="text/javascript"/></manifest>'
        '<spine>${[for (var i = 0; i < 3; i++) '<itemref idref="c$i"/>'].join()}</spine></package>',
    'c0.xhtml': chapter('', '<h1>Chapter 1</h1>${filler()}'),
    'c1.xhtml': chapter(
      head,
      '<h1>Chapter 2</h1>${filler()}<p>Before it, the second chapter $phrase for later, '
      'and more after it.</p>${filler()}$attacks<p><a href="${url('link')}">An outside link</a></p>',
    ),
    'c2.xhtml': chapter('', '<h1>Chapter 3</h1>${filler()}'),
    'book.js': "${mark('bundled-file')}; fetch('${url('bundled-script-fetch')}')",
  };
  final archive = Archive()..addFile(ArchiveFile.string('mimetype', 'application/epub+zip'));
  files.forEach((name, text) => archive.addFile(ArchiveFile.bytes(name, utf8.encode(text))));
  return ZipEncoder().encodeBytes(archive);
}
