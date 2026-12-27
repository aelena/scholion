import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/annotation_repository.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/zettel.dart';
import 'package:scholion/data/zettel_repository.dart';

/// The books, quotes, themes and notes of the approved graph screens. The ids
/// are fixed, because the places in the graph follow from them.
void fillGraph(LibraryDatabase database) {
  final books = BookRepository(database);
  for (final (id, title, author) in _books) {
    books.add(
      Book(
        id: id,
        title: title,
        authors: [author],
        year: null,
        format: BookFormat.pdf,
      ),
      sha256: id,
      localPath: id,
    );
  }
  AnnotationRepository(database).apply(
    saved: [
      for (final (index, (book, color, text, _)) in _quotes.indexed)
        Annotation(
          id: quoteId(index + 1),
          bookId: book,
          kind: AnnotationKind.highlight,
          text: text,
          colorName: color.name,
          anchorJson: PdfAnchor(
            pageIndex: 11 + index * 7,
            rects: const [],
          ).toJson(),
          createdAt: '2026-12-27T12:00:00Z',
        ),
    ],
  );
  final notes = ZettelRepository(database);
  for (final (id, title, body) in _notes) {
    notes.restore(
      Zettel(
        id: id,
        title: title,
        body: body,
        createdAt: '2026-12-27T12:00:00Z',
        tags: [if (id != saying && id != choice) themeTag],
        sources: [
          for (final (index, (book, _, _, cited)) in _quotes.indexed)
            if (cited.contains(id))
              Citation.of(annotationId: quoteId(index + 1), bookId: book),
        ],
        links: [
          for (final (from, to, relation) in _links)
            if (from == id) NoteLink.of(to, relation),
        ],
      ),
    );
  }
}

/// The highlights are numbered from 1.
String quoteId(int number) => 'ann_${'$number'.padLeft(26, '0')}';

const manifesting = 'z_00000000000000000000000001';
const darkPsychology = 'z_00000000000000000000000002';
const attention = 'z_00000000000000000000000003';
const habit = 'z_00000000000000000000000004';
const saying = 'z_00000000000000000000000005';
const choice = 'z_00000000000000000000000006';

const _books = [
  ('bk_wattles', 'The Science of Getting Rich', 'Wallace D. Wattles'),
  ('bk_allen', 'As a Man Thinketh', 'James Allen'),
  ('bk_coue', 'Self Mastery Through Conscious Autosuggestion', 'Émile Coué'),
  ('bk_lebon', 'The Crowd', 'Gustave Le Bon'),
  ('bk_machiavelli', 'The Prince', 'Niccolò Machiavelli'),
  ('bk_bernays', 'Propaganda', 'Edward Bernays'),
  ('bk_james', 'The Principles of Psychology', 'William James'),
  ('bk_bacon', 'The Essays', 'Francis Bacon'),
  ('bk_marcus', 'Meditations', 'Marcus Aurelius'),
];

/// Book, colour, words, and the notes that cite them.
const _quotes = [
  (
    'bk_wattles',
    HighlightColor.ochre,
    'There is a thinking stuff from which all things are made.',
    [manifesting],
  ),
  (
    'bk_wattles',
    HighlightColor.ochre,
    'A thought, in this substance, produces the thing that is imaged by the thought.',
    [manifesting],
  ),
  (
    'bk_allen',
    HighlightColor.sage,
    'Men do not attract that which they want, but that which they are.',
    [manifesting],
  ),
  (
    'bk_coue',
    HighlightColor.slate,
    'When the will and the imagination are in conflict, it is always the imagination which wins.',
    [manifesting],
  ),
  (
    'bk_coue',
    HighlightColor.ochre,
    'Every day, in every respect, I am getting better and better.',
    [manifesting, saying],
  ),
  (
    'bk_lebon',
    HighlightColor.rose,
    'Affirmation pure and simple, kept free of all reasoning and all proof, is one of the surest means of making an idea enter the mind of crowds.',
    [darkPsychology, manifesting, saying],
  ),
  (
    'bk_machiavelli',
    HighlightColor.rose,
    'He who seeks to deceive will always find someone who will allow himself to be deceived.',
    [darkPsychology],
  ),
  (
    'bk_machiavelli',
    HighlightColor.ochre,
    'Every one sees what you appear to be, few really know what you are.',
    [darkPsychology],
  ),
  (
    'bk_machiavelli',
    HighlightColor.rose,
    'It is much safer to be feared than loved, when, of the two, either must be dispensed with.',
    [darkPsychology],
  ),
  (
    'bk_bernays',
    HighlightColor.ochre,
    'We are governed, our minds are molded, our tastes formed, our ideas suggested, largely by men we have never heard of.',
    [darkPsychology],
  ),
  (
    'bk_lebon',
    HighlightColor.rose,
    'The repeated statement is embedded in the long run in those profound regions of our unconscious selves in which the motives of our actions are forged.',
    [darkPsychology, habit, saying],
  ),
  (
    'bk_lebon',
    HighlightColor.rose,
    'Whoever can supply them with illusions is easily their master.',
    [darkPsychology],
  ),
  (
    'bk_james',
    HighlightColor.ochre,
    'My experience is what I agree to attend to.',
    [attention, choice],
  ),
  (
    'bk_james',
    HighlightColor.sage,
    'The faculty of voluntarily bringing back a wandering attention, over and over again.',
    [attention, habit, choice],
  ),
  (
    'bk_bacon',
    HighlightColor.ochre,
    'Read not to contradict and confute; nor to believe and take for granted; nor to find talk and discourse; but to weigh and consider.',
    [attention],
  ),
  (
    'bk_wattles',
    HighlightColor.slate,
    'There is no labor from which most people shrink as they do from that of sustained and consecutive thought.',
    [manifesting, attention],
  ),
  (
    'bk_marcus',
    HighlightColor.sage,
    'Such as thy thoughts and ordinary cogitations are, such will thy mind be in time.',
    [habit, manifesting],
  ),
  (
    'bk_allen',
    HighlightColor.sage,
    'Clean thoughts make clean habits.',
    [habit],
  ),
  (
    'bk_bacon',
    HighlightColor.slate,
    'Their deeds, are after as they have been accustomed.',
    [habit],
  ),
];

const _notes = [
  (
    manifesting,
    'manifesting',
    'Does the thought change the world, or only the person thinking it? Wattles says the first. Allen and Coué, read closely, say the second.',
  ),
  (
    darkPsychology,
    'dark psychology',
    'How people are moved without noticing. The same tools turn up in the self-help books, pointed the other way.',
  ),
  (
    attention,
    'attention',
    'What I look at becomes what I live in. So who chooses what I look at?',
  ),
  (
    habit,
    'habit',
    'Whatever is repeated settles in, whether I chose it or not.',
  ),
  (
    saying,
    'Saying it until it is so',
    'Coué has me repeat a sentence to myself. Le Bon says repetition is how you put an idea into a crowd. It is one tool. What differs is who is holding it.',
  ),
  (
    choice,
    'Attention is a choice',
    'James calls it agreement. If I can agree, I can also refuse.',
  ),
];

const _links = [
  (saying, manifesting, LinkRelation.extending),
  (saying, darkPsychology, LinkRelation.exampleOf),
  (choice, habit, LinkRelation.contradicts),
  (choice, attention, LinkRelation.extending),
  (darkPsychology, habit, LinkRelation.extending),
];
