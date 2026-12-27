const _plain = {
  'a': 'àáâãäåāăą',
  'ae': 'æ',
  'c': 'çćĉċč',
  'd': 'ðďđ',
  'e': 'èéêëēĕėęě',
  'g': 'ĝğġģ',
  'h': 'ĥħ',
  'i': 'ìíîïĩīĭįı',
  'j': 'ĵ',
  'k': 'ķ',
  'l': 'ĺļľŀł',
  'n': 'ñńņňŉ',
  'o': 'òóôõöøōŏő',
  'oe': 'œ',
  'r': 'ŕŗř',
  's': 'śŝşšș',
  'ss': 'ß',
  't': 'ţťŧț',
  'th': 'þ',
  'u': 'ùúûüũūŭůűų',
  'w': 'ŵ',
  'y': 'ýÿŷ',
  'z': 'źżž',
};

final _letters = {
  for (final MapEntry(key: plain, value: accented) in _plain.entries)
    for (final letter in accented.split('')) letter: plain,
};

final _leadingMarks = RegExp(r'^[^\p{L}\p{N}]+', unicode: true);

/// What to compare when sorting, so `Ética` stands beside `Ethica` and
/// `¿Qué es?` under Q.
String sortKey(String text) => text
    .toLowerCase()
    .replaceFirst(_leadingMarks, '')
    .replaceAllMapped(
      RegExp('[\u00df-\u024f]'),
      (letter) => _letters[letter[0]] ?? letter[0]!,
    );
