import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../../data/note_text.dart';
import '../../design/tokens.dart';

/// A note as it reads, without its markup. HTML in it is shown as text, and
/// pictures as their description, so a note never fetches anything.
class NoteMarkdown extends StatefulWidget {
  const NoteMarkdown({
    super.key,
    required this.body,
    this.titleOf,
    this.onOpenNote,
    this.onOpenName,
    required this.onOpenAddress,
    this.onPressed,
    this.style = AppType.noteBody,
  });

  /// As it is stored.
  final String body;

  /// The title of a note, or null when it is gone.
  final String? Function(String id)? titleOf;

  /// Null where links to notes are only words.
  final ValueChanged<String>? onOpenNote;

  /// A link to a title that no note had when it was written.
  final ValueChanged<String>? onOpenName;
  final ValueChanged<Uri> onOpenAddress;

  /// Pressed anywhere but on a link: the place in [body] that was meant.
  final ValueChanged<int>? onPressed;

  /// Of its plain text.
  final TextStyle style;

  @override
  State<NoteMarkdown> createState() => _NoteMarkdownState();
}

class _NoteMarkdownState extends State<NoteMarkdown> {
  final _presses = <TapGestureRecognizer>[];

  void _clear() {
    for (final press in _presses) {
      press.dispose();
    }
    _presses.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  void _onTapUp(TapUpDetails details) {
    final box = context.findRenderObject()! as RenderBox;
    final hits = BoxHitTestResult();
    box.hitTest(hits, position: box.globalToLocal(details.globalPosition));
    for (final hit in hits.path) {
      if (hit.target case final RenderParagraph text) {
        final at = text.getPositionForOffset(
          text.globalToLocal(details.globalPosition),
        );
        return widget.onPressed!(
          sourceOffset(widget.body, text.text.toPlainText(), at.offset),
        );
      }
    }
    widget.onPressed!(widget.body.length);
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final nodes = md.Document(
      extensionSet: md.ExtensionSet.none,
      blockSyntaxes: const [md.FencedCodeBlockSyntax()],
      inlineSyntaxes: [
        _NoteLinkSyntax(),
        md.StrikethroughSyntax(),
        md.AutolinkExtensionSyntax(),
      ],
      encodeHtml: false,
    ).parse(widget.body);
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.m,
      children: _blocks(nodes),
    );
    if (widget.onPressed == null) return column;
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // The words `edit` below does the same for a screen reader.
        excludeFromSemantics: true,
        onTapUp: _onTapUp,
        child: column,
      ),
    );
  }

  static const _blockTags = {
    'p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'ul', 'ol', 'blockquote', //
    'pre', 'hr',
  };

  static bool _isBlock(md.Node node) =>
      node is md.Element && _blockTags.contains(node.tag);

  /// Loose text between blocks, as in a short list entry, becomes a paragraph.
  List<Widget> _blocks(List<md.Node> nodes) {
    final blocks = <Widget>[];
    var loose = <md.Node>[];
    void flush() {
      if (loose.isNotEmpty) blocks.add(_text(loose, widget.style));
      loose = [];
    }

    for (final node in nodes) {
      if (_isBlock(node)) {
        flush();
        blocks.add(_block(node as md.Element));
      } else {
        loose.add(node);
      }
    }
    flush();
    return blocks;
  }

  Widget _block(md.Element block) {
    final colors = AppColors.of(context);
    final children = block.children ?? const <md.Node>[];
    switch (block.tag) {
      case 'h1' || 'h2':
        return Semantics(
          header: true,
          child: _text(children, AppType.bookTitle),
        );
      case 'h3' || 'h4' || 'h5' || 'h6':
        return Semantics(
          header: true,
          child: _text(
            children,
            widget.style.copyWith(fontWeight: FontWeight.w500),
          ),
        );
      case 'blockquote':
        return Container(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: colors.lineStrong)),
          ),
          padding: const EdgeInsets.only(left: Space.m),
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontStyle: FontStyle.italic),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.s,
              children: _blocks(children),
            ),
          ),
        );
      case 'ul' || 'ol':
        final first = int.tryParse(block.attributes['start'] ?? '') ?? 1;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.xs,
          children: [
            for (final (index, item)
                in children.whereType<md.Element>().indexed)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: NoteMetrics.indent,
                    ),
                    child: Text(
                      block.tag == 'ul' ? '–' : '${first + index}. ',
                      style: widget.style.copyWith(color: colors.inkSoft),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: Space.xs,
                      children: _blocks(item.children ?? const []),
                    ),
                  ),
                ],
              ),
          ],
        );
      case 'pre':
        return Text(
          block.textContent.trimRight(),
          style: AppType.noteCode.copyWith(color: colors.inkSoft),
        );
      case 'hr':
        return Container(height: LibraryMetrics.hairline, color: colors.line);
      default:
        return _text(children, widget.style);
    }
  }

  Widget _text(List<md.Node> nodes, TextStyle style) => Text.rich(
    TextSpan(children: _spans(nodes)),
    style: style.copyWith(color: AppColors.of(context).ink),
  );

  List<InlineSpan> _spans(List<md.Node> nodes) => [
    for (final node in nodes)
      if (node is md.Element) _span(node) else TextSpan(text: node.textContent),
  ];

  InlineSpan _span(md.Element node) {
    final children = _spans(node.children ?? const []);
    TextSpan styled(TextStyle style) =>
        TextSpan(style: style, children: children);
    switch (node.tag) {
      case 'em':
        return styled(const TextStyle(fontStyle: FontStyle.italic));
      case 'strong':
        return styled(const TextStyle(fontWeight: FontWeight.w500));
      case 'del':
        return styled(const TextStyle(decoration: TextDecoration.lineThrough));
      case 'code':
        return styled(AppType.noteCode.copyWith(height: null));
      case 'br':
        return const TextSpan(text: '\n');
      case 'img':
        return TextSpan(text: node.attributes['alt']);
      case 'a':
        final address = Uri.tryParse(node.attributes['href'] ?? '');
        if (address == null) return TextSpan(children: children);
        return _link(() => widget.onOpenAddress(address), children: children);
      case _NoteLinkSyntax.tag:
        final link = noteLinkPattern.matchAsPrefix(node.textContent)!;
        final target = link[1]!;
        if (!isNoteId(target)) {
          final open = widget.onOpenName;
          if (open == null) return TextSpan(text: node.textContent);
          return _link(() => open(target), text: wordsOf(link), isNew: true);
        }
        final title = widget.titleOf?.call(target);
        final open = widget.onOpenNote;
        if (title == null || open == null) return TextSpan(text: wordsOf(link));
        return _link(
          () => open(target),
          text: wordsOf(link, title: title.isEmpty ? untitled : title),
        );
      default:
        return TextSpan(children: children);
    }
  }

  TextSpan _link(
    VoidCallback onPressed, {
    String? text,
    List<InlineSpan>? children,
    bool isNew = false,
  }) {
    final colors = AppColors.of(context);
    final press = TapGestureRecognizer()..onTap = onPressed;
    _presses.add(press);
    // Each part needs it, because only the part under the mouse is asked.
    return TextSpan(
      text: text,
      children: [
        for (final child in children ?? const <InlineSpan>[])
          if (child is TextSpan && child.text != null)
            TextSpan(text: child.text, style: child.style, recognizer: press)
          else
            child,
      ],
      recognizer: press,
      mouseCursor: SystemMouseCursors.click,
      style: TextStyle(
        color: isNew ? colors.inkSoft : null,
        decoration: TextDecoration.underline,
        decorationStyle: isNew ? TextDecorationStyle.dotted : null,
        decorationColor: colors.lineStrong,
      ),
    );
  }
}

class _NoteLinkSyntax extends md.InlineSyntax {
  _NoteLinkSyntax() : super(noteLinkPattern.pattern, startCharacter: 0x5b);

  static const tag = 'note-link';

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text(tag, match[0]!));
    return true;
  }
}
