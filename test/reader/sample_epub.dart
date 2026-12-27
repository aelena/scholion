import 'dart:typed_data';

import '../data/sample_files.dart';

/// A small EPUB for the reader, built here so that each test shows what is in
/// its file.
class SampleEpub {
  static const chapters = [
    'Contents',
    'Of Truth',
    'Of Studies',
    'Of Gardens',
    'Of Friendship',
  ];

  /// Words that stand in the book exactly once, in "Of Studies".
  static const phrase = 'Read not to contradict and confute';

  /// The chapter of [phrase], from 0.
  static const phraseChapter = 2;

  /// Of the section inside "Of Studies".
  static const section = 'Of Expert Men';

  /// With [trap], "Of Gardens" tries every way out that we could think of. Each
  /// one asks the trap for its own name.
  static Uint8List build({
    Uri? trap,
    bool isFixed = false,
    String title = 'The Essays',
  }) {
    final attack = trap == null ? null : _Attack(trap);
    String page(String title, String body, {String head = ''}) =>
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<html xmlns="http://www.w3.org/1999/xhtml" '
        'xmlns:epub="http://www.idpf.org/2007/ops" '
        'xmlns:xlink="http://www.w3.org/1999/xlink"><head>'
        '<title>$title</title>'
        '${isFixed ? '<meta name="viewport" content="width=600, height=800"/>' : ''}'
        '<link rel="stylesheet" type="text/css" href="book.css"/>'
        '$head</head><body>$body</body></html>';
    String essay(int index) => [
      for (var round = 0; round < (isFixed ? 1 : 6); round++)
        for (final (at, text) in _paragraphs.indexed)
          '<p>${(at + index).isEven ? text : '<i>${_firstWord(text)}</i>${text.substring(_firstWord(text).length)}'}</p>',
    ].join('\n');

    final files = {
      'mimetype': 'application/epub+zip',
      'META-INF/container.xml':
          '<container version="1.0" '
          'xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles>'
          '<rootfile full-path="book.opf" '
          'media-type="application/oebps-package+xml"/></rootfiles></container>',
      'book.opf':
          '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" '
          'unique-identifier="id"><metadata '
          'xmlns:dc="http://purl.org/dc/elements/1.1/">'
          '<dc:title>$title</dc:title><dc:creator>Francis Bacon</dc:creator>'
          '<dc:date>1625</dc:date><dc:language>en</dc:language>'
          '<dc:identifier id="id">scholion-sample</dc:identifier>'
          '${isFixed ? '<meta property="rendition:layout">pre-paginated</meta>' : ''}'
          '</metadata><manifest>'
          '<item id="nav" href="nav.xhtml" properties="nav" '
          'media-type="application/xhtml+xml"/>'
          '<item id="css" href="book.css" media-type="text/css"/>'
          '<item id="js" href="book.js" media-type="text/javascript"/>'
          '${[for (var i = 0; i < chapters.length; i++) '<item id="c$i" href="c$i.xhtml" media-type="application/xhtml+xml"/>'].join()}'
          '</manifest><spine>'
          '${[for (var i = 0; i < chapters.length; i++) '<itemref idref="c$i"/>'].join()}'
          '</spine></package>',
      'nav.xhtml': page(
        'Contents',
        '<nav epub:type="toc"><ol>'
            '<li><a href="c1.xhtml">Of Truth</a></li>'
            '<li><a href="c2.xhtml">Of Studies</a><ol>'
            '<li><a href="c2.xhtml#expert">$section</a></li></ol></li>'
            '<li><a href="c3.xhtml">Of Gardens</a></li>'
            '<li><a href="c4.xhtml">Of Friendship</a></li></ol></nav>',
      ),
      // Sizes in points and pixels, which many books have.
      'book.css':
          'body { font-size: 12pt; } p { margin: 0; text-indent: 1.2em; } '
          'h1 { font-size: 26px; font-weight: normal; margin: 1em 0 } '
          'h2 { font-size: 20px; font-weight: normal; }',
      'book.js': '${attack?.mark('bundled-file')}',
      'c0.xhtml': page(
        'Contents',
        '<h1>The Essays</h1>'
            '<p id="to-studies"><a href="c2.xhtml">Of Studies</a></p>'
            '<p id="to-expert"><a href="c2.xhtml#expert">$section</a></p>'
            '<p id="outside"><a href="https://example.org/essays">On the web'
            '</a></p>'
            '<p id="program"><a href="file:///C:/Windows/calc.exe">A program'
            '</a></p>',
      ),
      'c1.xhtml': page('Of Truth', '<h1>Of Truth</h1>${essay(1)}'),
      'c2.xhtml': page(
        'Of Studies',
        '<h1>Of Studies</h1>${essay(2)}'
            '<h2 id="expert">$section</h2>'
            // Something is taken out before the words, which must not change
            // the address of what follows.
            '<object data="missing.swf"></object>'
            '<p>$phrase; nor to believe and take for granted; nor to find talk '
            'and discourse; but to weigh and consider.</p>${essay(2)}',
      ),
      'c3.xhtml': page(
        'Of Gardens',
        '<h1>Of Gardens</h1>${essay(3)}${attack?.body ?? ''}',
        head: attack?.head ?? '',
      ),
      'c4.xhtml': page('Of Friendship', '<h1>Of Friendship</h1>${essay(4)}'),
    };
    return zipFile(files);
  }

  static String _firstWord(String text) => text.split(' ').first;

  static const _paragraphs = [
    'Studies serve for delight, for ornament, and for ability. Their chief use '
        'for delight is in privateness and retiring; for ornament, is in '
        'discourse; and for ability, is in the judgment and disposition of '
        'business.',
    'To spend too much time in studies is sloth; to use them too much for '
        'ornament is affectation; to make judgment wholly by their rules is '
        'the humour of a scholar. They perfect nature, and are perfected by '
        'experience.',
    'Some books are to be tasted, others to be swallowed, and some few to be '
        'chewed and digested; that is, some books are to be read only in '
        'parts; others to be read, but not curiously; and some few to be read '
        'wholly, and with diligence and attention.',
    'Reading maketh a full man; conference a ready man; and writing an exact '
        'man. And therefore, if a man write little, he had need have a great '
        'memory; if he confer little, he had need have a present wit.',
  ];
}

/// Everything a book may try, and how it says that it worked.
class _Attack {
  _Attack(this.trap);

  final Uri trap;

  String url(String name) => trap.resolve('/trap/$name').toString();

  String mark(String how) =>
      "top.bookScriptRan=(top.bookScriptRan||'')+' $how'";

  String get body =>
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

  String get head =>
      '''
<meta http-equiv="refresh" content="0; url=${url('meta-refresh')}"/>
<link rel="stylesheet" href="${url('stylesheet.css')}"/>
<link rel="prefetch" href="${url('prefetch')}"/>
<link rel="preload" as="image" href="${url('preload.png')}"/>
<link rel="icon" href="${url('icon.png')}"/>
<style>@import url("${url('css-import.css')}"); @font-face { font-family: Trap; src: url("${url('font.woff2')}"); } h1 { font-family: Trap; }</style>''';
}
