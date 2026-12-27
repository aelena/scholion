import 'package:flutter/foundation.dart';

/// What is chosen in the graph: a quote or a note, or with [linkedTo] the link
/// between two notes.
typedef GraphPick = ({String id, String? linkedTo});

GraphPick pickOf(String id) => (id: id, linkedTo: null);

/// Where the user is in the graph, kept while a note or a book is open.
class GraphPlace extends ChangeNotifier {
  String? _theme;
  GraphPick? _pick;
  bool _isList = false;

  /// The theme that is open. Null for all of them.
  String? get theme => _theme;
  GraphPick? get pick => _pick;

  /// Shows the list in place of the drawing.
  bool get isList => _isList;

  void openTheme(String id) => _set(id, pickOf(id));
  void showAll() => _set(null, null);
  void choose(GraphPick? pick) => _set(_theme, pick);

  void _set(String? theme, GraphPick? pick) {
    if (theme == _theme && pick == _pick) return;
    _theme = theme;
    _pick = pick;
    notifyListeners();
  }

  void showList(bool isList) {
    if (isList == _isList) return;
    _isList = isList;
    notifyListeners();
  }
}
