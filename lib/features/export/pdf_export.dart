import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../data/annotation.dart';
import '../../data/ink.dart';
import '../../data/ink_line.dart';

/// The colours of an exported PDF, whatever theme the app has.
typedef ExportColors = ({
  Map<HighlightColor, Color> marks,
  Map<PenColor, Color> pens,
});

/// The user closed the question for the password.
class ExportCancelled implements Exception {
  const ExportCancelled();
}

/// Writes a copy of the PDF at [source] to [target], with [marks] in it.
///
/// They become the annotations that every PDF viewer knows, so notes can be
/// read and highlights removed elsewhere. [source] is only read.
///
/// Returns how many could not be placed, such as ink from a newer version.
Future<int> exportPdf({
  required File source,
  required File target,
  required List<Annotation> marks,
  required ExportColors colors,
  Future<String?> Function()? askPassword,
}) async {
  await pdfrxFlutterInitialize();
  var isCancelled = false;
  final PdfDocument document;
  try {
    document = await PdfDocument.openFile(
      source.path,
      passwordProvider: askPassword == null
          ? null
          : () async {
              final password = await askPassword();
              isCancelled = password == null;
              return password;
            },
    );
  } on Exception {
    if (isCancelled) throw const ExportCancelled();
    rethrow;
  }
  try {
    final runner = PdfrxEntryFunctions.instance as PdfrxCooperativeTaskRunner;
    final unread = marks.where((mark) => mark.anchor is! PdfAnchor).length;
    final pens = [
      for (final pen in PenColor.values) colors.pens[pen]!.toARGB32(),
    ];
    final leftOut = await runner.computeCooperativeTask(_Draw.new, <_Mark>[
      for (final mark in marks)
        if (mark.anchor case final PdfAnchor anchor)
          (
            id: mark.id,
            pageIndex: anchor.pageIndex,
            lines: mark.kind == AnnotationKind.ink ? const [] : anchor.rects,
            ink: mark.ink,
            note: mark.note,
            color: colors.marks[mark.color ?? HighlightColor.ochre]!.toARGB32(),
            pens: pens,
          ),
    ], document: document);
    final output = await target.open(mode: FileMode.writeOnly);
    try {
      await document.saveTo((bytes, _) async {
        await output.writeFrom(bytes);
        return bytes.length;
      });
    } finally {
      await output.close();
    }
    return unread + leftOut;
  } finally {
    await document.dispose();
  }
}

typedef _Mark = ({
  String id,
  int pageIndex,
  List<Rect> lines,
  Uint8List? ink,
  String? note,
  int color,

  /// By the index of [PenColor].
  List<int> pens,
});

/// Runs where all of the app's PDF work happens, one page at a time, so that an
/// open book keeps responding.
class _Draw extends BackgroundWorkerTask<int> {
  _Draw(this._marks, this._document);

  /// In the order of their pages.
  final List<_Mark> _marks;
  final int? _document;
  late final _pdf = getPdfium(modulePath: Pdfrx.pdfiumModulePath);
  var _next = 0;

  /// How many marks were left out.
  @override
  int result = 0;

  @override
  bool run() {
    if (_next == _marks.length) return true;
    final index = _marks[_next].pageIndex;
    final page = _pdf.FPDF_LoadPage(Pointer.fromAddress(_document!), index);
    try {
      using((arena) {
        final box = arena<FS_RECTF>();
        final isThere =
            page != nullptr && _pdf.FPDF_GetPageBoundingBox(page, box) != 0;
        final writer = isThere ? _PageWriter(_pdf, page, box.ref, arena) : null;
        for (; _next < _marks.length; _next++) {
          final mark = _marks[_next];
          if (mark.pageIndex != index) break;
          if (writer == null || !writer.write(mark)) result++;
        }
      });
    } finally {
      if (page != nullptr) _pdf.FPDF_ClosePage(page);
    }
    return _next == _marks.length;
  }

  @override
  void dispose() {}
}

/// Writes annotations on one page. Places in the file are points from the bottom
/// left, before the page is turned.
class _PageWriter {
  _PageWriter(this._pdf, this._page, FS_RECTF box, this._arena)
    : _left = box.left,
      _top = math.max(box.top, box.bottom),
      _width = box.right - box.left,
      _height = (box.top - box.bottom).abs();

  final PDFium _pdf;
  final FPDF_PAGE _page;
  final Arena _arena;
  final double _left;
  final double _top;
  final double _width;
  final double _height;

  /// Returns whether there was something to write.
  bool write(_Mark mark) {
    final strokes = mark.ink == null ? null : decodeInk(mark.ink!);
    if (mark.lines.isEmpty && (strokes == null || strokes.isEmpty)) {
      return false;
    }
    final annotation = _pdf.FPDFPage_CreateAnnot(
      _page,
      strokes == null ? FPDF_ANNOT_HIGHLIGHT : FPDF_ANNOT_INK,
    );
    if (annotation == nullptr) {
      throw const FormatException('The page takes no annotation');
    }
    try {
      _pdf.FPDFAnnot_SetFlags(annotation, FPDF_ANNOT_FLAG_PRINT);
      _setText(annotation, 'NM', mark.id);
      if (mark.note case final note?) _setText(annotation, 'Contents', note);
      if (strokes == null) {
        _setColor(annotation, Color(mark.color));
        _highlight(annotation, mark.lines);
      } else {
        // An annotation has one colour, for programs that draw it themselves.
        _setColor(annotation, Color(mark.pens[strokes.first.penColor.index]));
        _draw(annotation, strokes, mark.pens);
      }
      return true;
    } finally {
      _pdf.FPDFPage_CloseAnnot(annotation);
    }
  }

  void _setColor(FPDF_ANNOTATION annotation, Color color) {
    final (r, g, b) = _bytes(color);
    _pdf.FPDFAnnot_SetColor(
      annotation,
      FPDFANNOT_COLORTYPE.FPDFANNOT_COLORTYPE_Color,
      r,
      g,
      b,
      255,
    );
  }

  static (int, int, int) _bytes(Color color) {
    final argb = color.toARGB32();
    return (argb >> 16 & 255, argb >> 8 & 255, argb & 255);
  }

  void _setText(FPDF_ANNOTATION annotation, String key, String text) =>
      _pdf.FPDFAnnot_SetStringValue(
        annotation,
        key.toNativeUtf8(allocator: _arena).cast(),
        text.toNativeUtf16(allocator: _arena).cast(),
      );

  void _setRect(FPDF_ANNOTATION annotation, Rect inPoints) {
    final rect = _arena<FS_RECTF>();
    rect.ref
      ..left = inPoints.left
      ..right = inPoints.right
      // The larger of the two is the upper one.
      ..top = inPoints.bottom
      ..bottom = inPoints.top;
    _pdf.FPDFAnnot_SetRect(annotation, rect);
  }

  void _highlight(FPDF_ANNOTATION annotation, List<Rect> lines) {
    Rect? all;
    for (final line in lines) {
      final tight = Rect.fromLTRB(
        _left + line.left * _width,
        _top - line.bottom * _height,
        _left + line.right * _width,
        _top - line.top * _height,
      );
      // As much larger than the letters as on the screen.
      final place = tight.inflate(tight.shortestSide * _markRoom);
      all = all?.expandToInclude(place) ?? place;
      final corners = _arena<FS_QUADPOINTSF>();
      // Around the page from its upper left, where a larger number is higher.
      final around = [
        place.bottomLeft,
        place.bottomRight,
        place.topRight,
        place.topLeft,
      ];
      // Upper left, upper right, lower left, lower right, as the page is seen.
      // Viewers round the ends of the line by this order.
      final turns = _pdf.FPDFPage_GetRotation(_page);
      Offset corner(int index) => around[(index - turns) % 4];
      corners.ref
        ..x1 = corner(0).dx
        ..y1 = corner(0).dy
        ..x2 = corner(1).dx
        ..y2 = corner(1).dy
        ..x3 = corner(3).dx
        ..y3 = corner(3).dy
        ..x4 = corner(2).dx
        ..y4 = corner(2).dy;
      _pdf.FPDFAnnot_AppendAttachmentPoints(annotation, corners);
    }
    _setRect(annotation, all!);
  }

  /// A PDF line has one colour and one width. Pieces of nearly the same width are drawn
  /// together, and their round ends hide where the width changes.
  void _draw(
    FPDF_ANNOTATION annotation,
    List<InkStroke> strokes,
    List<int> pens,
  ) {
    final pieces = <(PenColor, int), List<List<Offset>>>{};
    Rect? all;
    for (final stroke in strokes) {
      final line = [
        for (final (at, radius) in inkLine(stroke, _height / _width))
          (Offset(_left + at.dx * _width, _top - at.dy * _width), radius),
      ];
      if (line.isEmpty) continue;
      _addPoints(annotation, line);
      final color = stroke.penColor;
      int? last;
      for (var i = 0; i < line.length; i++) {
        final (at, radius) = line[i];
        final spot = Rect.fromCircle(center: at, radius: radius * _width + 1);
        all = all?.expandToInclude(spot) ?? spot;
        final step = (math.log(math.max(radius, _thinnest)) / _widthStep)
            .round();
        if (step == last) {
          pieces[(color, step)]!.last.add(at);
        } else {
          (pieces[(color, step)] ??= []).add([if (i > 0) line[i - 1].$1, at]);
          last = step;
        }
      }
    }
    if (all == null) return;
    _setRect(annotation, all);
    for (final MapEntry(key: (color, step), value: lines) in pieces.entries) {
      final (r, g, b) = _bytes(Color(pens[color.index]));
      final path = _pdf.FPDFPageObj_CreateNewPath(
        lines.first.first.dx,
        lines.first.first.dy,
      );
      for (final (index, line) in lines.indexed) {
        if (index > 0) {
          _pdf.FPDFPath_MoveTo(path, line.first.dx, line.first.dy);
        }
        for (final at in line.skip(1)) {
          _pdf.FPDFPath_LineTo(path, at.dx, at.dy);
        }
        // A dot. A line without any length would not be drawn everywhere.
        if (line.length == 1) {
          _pdf.FPDFPath_LineTo(path, line.first.dx + 0.01, line.first.dy);
        }
      }
      _pdf
        ..FPDFPageObj_SetStrokeColor(path, r, g, b, 255)
        ..FPDFPageObj_SetStrokeWidth(
          path,
          2 * math.exp(step * _widthStep) * _width,
        )
        ..FPDFPageObj_SetLineCap(path, FPDF_LINECAP_ROUND)
        ..FPDFPageObj_SetLineJoin(path, FPDF_LINEJOIN_ROUND)
        ..FPDFPath_SetDrawMode(path, FPDF_FILLMODE_NONE, 1);
      if (_pdf.FPDFAnnot_AppendObject(annotation, path) == 0) {
        _pdf.FPDFPageObj_Destroy(path);
        throw const FormatException('The ink was not taken');
      }
    }
  }

  /// The bare line, for programs that let the user change it.
  void _addPoints(FPDF_ANNOTATION annotation, List<(Offset, double)> line) {
    final points = _arena<FS_POINTF_>(line.length);
    for (final (index, (at, _)) in line.indexed) {
      points[index]
        ..x = at.dx
        ..y = at.dy;
    }
    _pdf.FPDFAnnot_AddInkStroke(annotation, points, line.length);
  }

  /// How far a highlight reaches beyond the letters, as on the screen.
  static const _markRoom = 0.1;

  /// Widths that differ by less than 6 percent look the same.
  static const _widthStep = 0.06;
  static const _thinnest = 1e-5;
}
