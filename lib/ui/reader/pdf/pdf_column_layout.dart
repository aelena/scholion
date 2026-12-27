import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../design/tokens.dart';

/// Pages below each other in one centred column, all equally wide.
///
/// At a zoom of 1 the column has its normal width, or that of a narrower
/// window. The space above and below keeps the ends of the book clear of the
/// reader's words.
@immutable
class PdfColumnLayout extends PdfPageLayoutStrategy {
  const PdfColumnLayout();

  @override
  PdfPageLayout resolve(PdfPageLayoutContext context) {
    final window = context.viewport.width;
    final width = math.min(window, ReaderMetrics.pageWidth);
    final left = (window - width) / 2;
    final pages = <Rect>[];
    var top = ReaderMetrics.headerHeight;
    for (final page in context.pages) {
      final height = width * page.height / page.width;
      pages.add(Rect.fromLTWH(left, top, width, height));
      top += height + ReaderMetrics.pageGap;
    }
    final end = top - ReaderMetrics.pageGap + ReaderMetrics.footerHeight;
    return PdfPageLayout(
      pageLayouts: pages,
      documentSize: Size(window, end),
      // Lets the reader zoom out until one whole page fits.
      fitMode: PdfFitMode.fit,
      primaryAxis: Axis.vertical,
    );
  }

  /// Keeps the column centred while it fits the window, and the window inside
  /// the column when it does not.
  static Matrix4 keepInside(
    Matrix4 matrix,
    Size window,
    PdfPageLayout layout,
    PdfViewerController? _,
  ) {
    if (layout.pageLayouts.isEmpty) return matrix;
    final zoom = matrix.storage[0];
    final column = layout.pageLayouts.first;
    double inside(double moved, double start, double end, double room) {
      final length = (end - start) * zoom;
      return length <= room
          ? (room - length) / 2 - start * zoom
          : moved.clamp(room - end * zoom, -start * zoom);
    }

    return matrix.clone()..setTranslationRaw(
      inside(matrix.storage[12], column.left, column.right, window.width),
      inside(matrix.storage[13], 0, layout.documentSize.height, window.height),
      0,
    );
  }

  @override
  bool operator ==(Object other) => other is PdfColumnLayout;

  @override
  int get hashCode => (PdfColumnLayout).hashCode;
}
