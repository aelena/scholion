import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/ui/reader/pdf/pdf_places.dart';

void main() {
  for (final (from, to) in [
    ('two\r\nlines  here', 'two lines here'),
    ('wis-\r\ndom', 'wisdom'),
    ('wis\u0002\r\ndom', 'wisdom'),
    ('wis\u0002dom', 'wisdom'),
    ('1914-\n1918', '1914-1918'),
    ('well-known', 'well-known'),
  ]) {
    test('${from.codeUnits} reads "$to"', () => expect(readable(from), to));
  }
}
