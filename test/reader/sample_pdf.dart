import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A small book with every kind of link that tables of contents use, built
/// here so that each test shows what is in its file.
///
/// Page 1 is a printed table of contents. Its lines link, in this order, by a
/// direct destination, a named one, an action with a destination, and an
/// action with a named one. The last two lines are a web address and a link
/// that tries to start a program.
///
/// Every essay fills [pagesEach] pages. The outline has the essays in two
/// parts, and "Of Studies" has a section halfway down its first page.
class SamplePdf {
  SamplePdf._(this.bytes);

  static const essays = [
    'Of Truth',
    'Of Studies',
    'Of Gardens',
    'Of Friendship',
  ];
  static const pagesEach = 5;
  static const pageCount = 1 + 4 * pagesEach;
  static const width = 420.0;
  static const height = 595.0;

  /// The baseline of the line at [index] on page 1, from the page's top.
  static double linkLine(int index) => 150 + index * 32;

  /// How far down the page the section "Of Expert Men" starts.
  static const sectionTop = 300.0;

  /// The page an essay starts on.
  static int pageOf(int essay) => 2 + essay * pagesEach;

  final Uint8List bytes;

  /// Every essay holds [text], again and again until its pages are full. With
  /// [hasSection], "Of Expert Men" interrupts "Of Studies".
  static Future<SamplePdf> build({
    bool hasOutline = true,
    String text = _studies,
    bool hasSection = true,
  }) async {
    final font = (await rootBundle.load(
      'assets/fonts/eb_garamond/EBGaramond_400Regular.ttf',
    )).buffer.asUint8List();
    final widths = [for (var code = 32; code < 127; code++) _widthOf(code)];
    double measure(String text, double size) =>
        [for (final code in text.codeUnits) widths[code - 32]]
            .fold(0.0, (sum, width) => sum + width * size / 1000);

    final out = BytesBuilder();
    final offsets = <int, int>{};
    void object(int id, String body, [List<int>? stream]) {
      offsets[id] = out.length;
      out.add(latin1.encode('$id 0 obj\n$body\n'));
      if (stream != null) {
        out
          ..add(latin1.encode('stream\n'))
          ..add(stream)
          ..add(latin1.encode('\nendstream\n'));
      }
      out.add(latin1.encode('endobj\n'));
    }

    // Pages take two objects each from 100 on, outline entries start at 20,
    // links at 40.
    int pageId(int page) => 100 + page * 2;
    String at(int page, [double top = 0]) =>
        '[${pageId(page)} 0 R /XYZ null ${height - top} null]';

    out.add(latin1.encode('%PDF-1.7\n'));
    object(
      1,
      '<< /Type /Catalog /Pages 2 0 R '
      '${hasOutline ? '/Outlines 20 0 R ' : ''}'
      '/Names << /Dests << /Names [(friendship) ${at(pageOf(3))} '
      '(studies) ${at(pageOf(1))}] >> >> >>',
    );
    object(
      2,
      '<< /Type /Pages /Count $pageCount /Kids '
      '[${[for (var i = 1; i <= pageCount; i++) '${pageId(i)} 0 R'].join(' ')}]'
      ' >>',
    );
    object(
      3,
      '<< /Type /Font /Subtype /TrueType /BaseFont /EBGaramond /FirstChar 32 '
      '/LastChar 126 /Widths [${widths.map((w) => w.round()).join(' ')}] '
      '/Encoding /WinAnsiEncoding /FontDescriptor 4 0 R >>',
    );
    object(
      4,
      '<< /Type /FontDescriptor /FontName /EBGaramond /Flags 32 '
      '/FontBBox [-200 -300 1200 1000] /ItalicAngle 0 /Ascent 1000 '
      '/Descent -300 /CapHeight 650 /StemV 80 /FontFile2 5 0 R >>',
    );
    object(5, '<< /Length ${font.length} /Length1 ${font.length} >>', font);

    void outline(int id, String title, String links) => object(
      id,
      '<< /Title ($title) ${id == 21 || id == 24 ? '/Parent 20 0 R' : ''} '
      '$links >>',
    );
    if (hasOutline) {
      object(20, '<< /Type /Outlines /First 21 0 R /Last 24 0 R /Count 2 >>');
      outline(
        21,
        'Of the Mind',
        '/Next 24 0 R /First 22 0 R /Last 23 0 R /Count 2',
      );
      outline(
        22,
        essays[0],
        '/Parent 21 0 R /Next 23 0 R /Dest ${at(pageOf(0))}',
      );
      outline(
        23,
        essays[1],
        '/Parent 21 0 R /Prev 22 0 R /First 27 0 R /Last 27 0 R /Count 1 '
        '/Dest [${pageId(pageOf(1))} 0 R /Fit]',
      );
      outline(
        24,
        'Of the World',
        '/Prev 21 0 R /First 25 0 R /Last 26 0 R /Count 2 '
            '/Dest ${at(pageOf(2))}',
      );
      outline(
        25,
        essays[2],
        '/Parent 24 0 R /Next 26 0 R /Dest ${at(pageOf(2))}',
      );
      outline(
        26,
        essays[3],
        '/Parent 24 0 R /Prev 25 0 R '
        '/A << /S /GoTo /D (friendship) >>',
      );
      outline(
        27,
        'Of Expert Men',
        '/Parent 23 0 R /Dest ${at(pageOf(1), sectionTop - 30)}',
      );
    }

    final links = [
      '/Dest ${at(pageOf(0))}',
      '/Dest (studies)',
      '/A << /S /GoTo /D ${at(pageOf(2))} >>',
      '/A << /S /GoTo /D (friendship) >>',
      '/A << /S /URI /URI (https://example.org/essays) >>',
      '/A << /S /URI /URI (file:///C:/Windows/System32/calc.exe) >>',
    ];
    for (final (index, link) in links.indexed) {
      final bottom = height - linkLine(index) - 6;
      object(
        40 + index,
        '<< /Type /Annot /Subtype /Link /Border [0 0 0] '
        '/Rect [60 $bottom 360 ${bottom + 22}] $link >>',
      );
    }

    for (var page = 1; page <= pageCount; page++) {
      final drawn = StringBuffer();
      void line(String line, double x, double top, double size) => drawn.write(
        'BT /F1 $size Tf $x ${height - top} Td '
        '(${line.replaceAll('(', r'\(').replaceAll(')', r'\)')}) Tj ET\n',
      );
      void centred(String words, double top, double size) =>
          line(words, (width - measure(words, size)) / 2, top, size);
      if (page == 1) {
        centred('Contents', 90, 20);
        for (final (index, essay) in essays.indexed) {
          line(essay, 60, linkLine(index), 14);
          line('${pageOf(index)}', 345, linkLine(index), 14);
        }
        line('More essays on the web', 60, linkLine(4), 14);
        line('A link to a program', 60, linkLine(5), 14);
      } else {
        final essay = (page - 2) ~/ pagesEach;
        final isFirst = page == pageOf(essay);
        var top = 80.0;
        if (isFirst) {
          centred(essays[essay], top, 20);
          top += 40;
        }
        final breaksHere = hasSection && isFirst && essay == 1;
        var words = text.split(' ');
        while (words.isNotEmpty && top < 540) {
          if (breaksHere && top >= sectionTop - 20 && top < sectionTop) {
            top = sectionTop;
            centred('Of Expert Men', top, 15);
            top += 28;
          }
          var count = 0;
          while (count < words.length &&
              measure(words.take(count + 1).join(' '), 13) <= width - 110) {
            count++;
          }
          line(words.take(count).join(' '), 55, top, 13);
          words = words.sublist(count);
          if (words.isEmpty) words = text.split(' ');
          top += 20;
        }
        centred('$page', 565, 11);
      }
      final annotations = page == 1
          ? '/Annots [${[for (var i = 0; i < links.length; i++) '${40 + i} 0 R'].join(' ')}]'
          : '';
      object(
        pageId(page),
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $width $height] '
        '/Contents ${pageId(page) + 1} 0 R $annotations '
        '/Resources << /Font << /F1 3 0 R >> >> >>',
      );
      final content = latin1.encode('$drawn');
      object(pageId(page) + 1, '<< /Length ${content.length} >>', content);
    }

    final table = out.length;
    final size = offsets.keys.reduce((a, b) => a > b ? a : b) + 1;
    final rows = StringBuffer('xref\n0 $size\n');
    for (var id = 0; id < size; id++) {
      final offset = offsets[id];
      rows.write(
        offset == null
            ? '0000000000 65535 f \n'
            : '${'$offset'.padLeft(10, '0')} 00000 n \n',
      );
    }
    rows.write(
      'trailer\n<< /Size $size /Root 1 0 R >>\nstartxref\n$table\n%%EOF\n',
    );
    out.add(latin1.encode('$rows'));
    return SamplePdf._(out.takeBytes());
  }

  static double _widthOf(int code) {
    final painter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(code),
        style: const TextStyle(fontFamily: 'EB Garamond', fontSize: 1000),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  /// Francis Bacon, 1625.
  static const _studies =
      'Crafty men contemn studies, simple men admire them, and wise men use '
      'them; for they teach not their own use; but that is a wisdom without '
      'them, and above them, won by observation. Read not to contradict and '
      'confute; nor to believe and take for granted; nor to find talk and '
      'discourse; but to weigh and consider. Some books are to be tasted, '
      'others to be swallowed, and some few to be chewed and digested; that '
      'is, some books are to be read only in parts; others to be read, but '
      'not curiously; and some few to be read wholly, and with diligence and '
      'attention. Reading maketh a full man; conference a ready man; and '
      'writing an exact man.';
}
