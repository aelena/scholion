import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/note_text.dart';

const _a = 'z_01JG3QK5B1C3D4EFGHJKMNPQRS';
const _b = 'z_01JG3QK6C2D4E5FGHJKMNPQRST';

void main() {
  LinkNames names(Map<String, String> titles) => LinkNames(
    titleOf: (id) => titles[id],
    find: (title) => titles.entries
        .where((it) => it.value.toLowerCase() == title.toLowerCase())
        .firstOrNull
        ?.key,
  );

  test('a link shows the title a note has now, and finds its way back', () {
    final it = names({_a: 'New name'});
    final shown = it.toEditor(
      'See [[$_a|Old name]] and [[$_a|Old name|this]].',
    );
    expect(shown, 'See [[New name]] and [[New name|this]].');
    expect(
      it.toStored(shown),
      'See [[$_a|New name]] and [[$_a|New name|this]].',
    );
  });

  test('two notes with one title stay apart', () {
    final it = names({_a: 'Same', _b: 'Same'});
    const stored = '[[$_a|Same]] [[$_b|Same]]';
    final shown = it.toEditor(stored);
    expect(shown, '[[Same]] [[Same (2)]]');
    expect(it.toStored(shown), stored);
  });

  test('typed titles are found, new ones wait, and lost ones keep a name', () {
    final it = names({_a: 'Ethica'});
    expect(it.toStored('[[ethica]] [[Unknown]]'), '[[$_a|Ethica]] [[Unknown]]');
    final lost = it.toEditor('[[$_b|Gone]]');
    expect(lost, '[[Gone]]');
    expect(it.toStored(lost), '[[$_b|Gone]]');
  });

  test('a title with brackets can be linked', () {
    final it = names({_a: 'On [sic] | and\nmore'});
    final shown = it.toEditor('[[$_a|x]]');
    expect(shown, '[[On sic and more]]');
    expect(linkedIn(it.toStored(shown)), {_a});
  });

  test('an excerpt is plain words', () {
    expect(
      excerptOf('# Title\n\n- **one**\n- see [[$_a|Ethica]] or [[$_a|E|it]]'),
      'Title one see Ethica or it',
    );
  });

  test('knows when a link is being typed', () {
    expect(openLinkAt('See [[Att', 9), (start: 6, words: 'Att'));
    expect(openLinkAt('See [[', 6), (start: 6, words: ''));
    expect(openLinkAt('See [[A]] b', 11), isNull);
    expect(openLinkAt('See [[A\nb', 9), isNull);
    expect(openLinkAt('[', 1), isNull);
  });

  test('finds a pressed letter in the source', () {
    const source = 'A **bold** claim, see [[$_a|Ethica]] for more words.';
    const shown = 'A bold claim, see Ethica for more words.';
    int at(String word) => sourceOffset(source, shown, shown.indexOf(word));
    expect(source.substring(at('claim')), startsWith('claim'));
    expect(source.substring(at('more')), startsWith('more'));
    expect(sourceOffset(source, '', 0), source.length);
  });
}
