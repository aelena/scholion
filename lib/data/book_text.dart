import 'dart:convert';

import 'package:flutter/foundation.dart';

enum TextFont { book, garamond }

enum LineSpacing { close, normal, open }

enum LineWidth { narrow, normal, wide }

enum PageFlow { pages, scrolling }

/// How the user likes the text of e-books. It holds for every e-book on this
/// device and is never synced.
@immutable
class BookText {
  const BookText({
    this.size = 1,
    this.font = TextFont.book,
    this.spacing = LineSpacing.normal,
    this.width = LineWidth.normal,
    this.flow = PageFlow.pages,
  });

  /// Anything unreadable falls back to its default.
  factory BookText.parse(String? json) {
    if (json == null) return const BookText();
    try {
      if (jsonDecode(json) case final Map<String, Object?> all) {
        T named<T extends Enum>(List<T> values, String key, T otherwise) =>
            values.asNameMap()[all[key]] ?? otherwise;
        return BookText(
          size: switch (all['size']) {
            final num size => size.toDouble().clamp(minSize, maxSize),
            _ => 1,
          },
          font: named(TextFont.values, 'font', TextFont.book),
          spacing: named(LineSpacing.values, 'spacing', LineSpacing.normal),
          width: named(LineWidth.values, 'width', LineWidth.normal),
          flow: named(PageFlow.values, 'flow', PageFlow.pages),
        );
      }
    } on FormatException {
      // Treated like nothing stored.
    }
    return const BookText();
  }

  static const minSize = 0.6;
  static const maxSize = 3.0;

  /// Compared with the normal size.
  final double size;
  final TextFont font;
  final LineSpacing spacing;
  final LineWidth width;
  final PageFlow flow;

  BookText copyWith({
    double? size,
    TextFont? font,
    LineSpacing? spacing,
    LineWidth? width,
    PageFlow? flow,
  }) => BookText(
    size: size?.clamp(minSize, maxSize) ?? this.size,
    font: font ?? this.font,
    spacing: spacing ?? this.spacing,
    width: width ?? this.width,
    flow: flow ?? this.flow,
  );

  String toJson() => jsonEncode({
    'size': size,
    'font': font.name,
    'spacing': spacing.name,
    'width': width.name,
    'flow': flow.name,
  });

  @override
  bool operator ==(Object other) =>
      other is BookText &&
      other.size == size &&
      other.font == font &&
      other.spacing == spacing &&
      other.width == width &&
      other.flow == flow;

  @override
  int get hashCode => Object.hash(size, font, spacing, width, flow);
}
