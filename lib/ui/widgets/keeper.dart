import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';

/// Keeps what is being written, at every pause and when the writing ends for
/// any reason, so nothing has to be saved by hand.
class Keeper {
  Keeper(this._text, this._keep) : _kept = _text.text {
    // The window may be closed from here, without anyone being told.
    _lifecycle = AppLifecycleListener(onInactive: now, onHide: now);
  }

  final TextEditingController _text;

  /// False when it failed, such as on a full disk, so that the next pause tries
  /// again.
  final bool Function(String text) _keep;
  late final AppLifecycleListener _lifecycle;
  String _kept;
  Timer? _pause;

  /// Call it whenever the text changed.
  void typed() {
    _pause?.cancel();
    _pause = Timer(Motion.saveRest, now);
  }

  void now() {
    _pause?.cancel();
    final text = _text.text;
    if (text != _kept && _keep(text)) _kept = text;
  }

  /// Call it before the text's own dispose.
  void dispose() {
    _pause?.cancel();
    _lifecycle.dispose();
    final last = _text.text;
    // Those who listen cannot be rebuilt while a widget goes away.
    if (last != _kept) scheduleMicrotask(() => _keep(last));
  }
}
