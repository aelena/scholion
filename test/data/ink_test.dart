import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/ink.dart';

Uint8List pack(Object? json) =>
    Uint8List.fromList(gzip.encode(utf8.encode(jsonEncode(json))));

void main() {
  const stroke = InkStroke(
    points: [
      (x: 0.1234567, y: 0.5, pressure: 0.31249, millis: 0),
      (x: 0.2, y: 0.25, pressure: 0.8, millis: 4),
    ],
  );

  test('is stored in the form of the spec', () {
    expect(jsonDecode(utf8.decode(gzip.decode(encodeInk([stroke])))), {
      'schema_version': 3,
      'strokes': [
        {
          'tool': 'pen',
          'color': 'ink',
          'width': 0.003,
          'points': [
            [0.12346, 0.5, 0.312, 0],
            [0.2, 0.25, 0.8, 4],
          ],
        },
      ],
    });
  });

  test('a colour from a newer version is drawn as ink and keeps its name', () {
    final [back] = decodeInk(
      encodeInk([InkStroke(points: stroke.points, color: 'gold')]),
    )!;
    expect(back.penColor, PenColor.ink);
    expect(back.color, 'gold');
  });

  test('the pen comes back as it was left', () {
    const pen = Pen(color: PenColor.rose, width: 0.008);
    final back = Pen.parse(pen.toJson());
    expect((back.color, back.width), (pen.color, pen.width));
    for (final broken in [null, '', '[]', '{"color": 1}', 'pen']) {
      final usual = Pen.parse(broken);
      expect((usual.color, usual.width), (PenColor.ink, InkStroke.normalWidth));
    }
    expect(Pen.parse('{"color": "gold", "width": 9}').width, Pen.thickest);
  });

  test('comes back as it was stored', () {
    final back = decodeInk(encodeInk([stroke, stroke]))!;
    expect(back, hasLength(2));
    expect(back.first.points.last, stroke.points.last);
    expect(encodeInk(back), encodeInk([stroke, stroke]));
  });

  test('damaged ink and ink of a newer version are not read', () {
    expect(decodeInk(Uint8List.fromList([1, 2, 3])), isNull);
    final whole = encodeInk([stroke]);
    expect(decodeInk(whole.sublist(0, whole.length ~/ 2)), isNull);
    expect(
      decodeInk(pack({'schema_version': 4, 'strokes': <Object>[]})),
      isNull,
    );
    expect(decodeInk(pack([1])), isNull);
  });

  test('skips strokes and points that make no sense', () {
    final strokes = decodeInk(
      pack({
        'schema_version': 3,
        'strokes': [
          'nothing',
          {
            'width': 0.003,
            'points': [
              [0.1],
              [0.1, 0.2, 0.3, 4, 'later'],
            ],
          },
        ],
      }),
    )!;
    expect(strokes.single.points, [(x: 0.1, y: 0.2, pressure: 0.3, millis: 4)]);
  });

  test('covers what its points cover', () {
    expect(inkBounds([stroke]), const Rect.fromLTRB(0.1234567, 0.25, 0.2, 0.5));
    expect(inkBounds(const []), Rect.zero);
  });
}
