import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'test_epub.dart';

/// Allows the app's own scripts and the book's own (blob) images, styles and
/// fonts. Everything else, including any script in the book, is refused.
const readerPolicy =
    "default-src 'none'; script-src 'self'; style-src 'self' blob: 'unsafe-inline'; "
    "img-src blob: data:; font-src blob: data:; media-src blob:; frame-src blob:; connect-src 'self'; "
    "base-uri 'none'; form-action 'none'; object-src 'none'";

/// Serves the reader page to the WebView from a loopback origin.
///
/// A second server plays the outside world: anything that reaches it leaked.
class EpubServer {
  EpubServer._(this._own, this._outside, this._load);

  final HttpServer _own, _outside;
  final Future<Uint8List> Function(String asset) _load;
  final _token = base64Url.encode(List.generate(18, (_) => Random.secure().nextInt(256)));
  final _leaks = <String>{};
  final _report = Completer<Map<String, dynamic>>();

  /// The result the page posts after `?check`.
  Future<Map<String, dynamic>> get report => _report.future;

  /// The reader. With [check] it tests itself and posts a report, starting on a
  /// copy of the page without the policy to prove that the traps do fire.
  Uri page({bool check = false}) =>
      Uri.parse('http://127.0.0.1:${_own.port}/$_token/reader/${check ? 'unsafe.html?check' : 'reader.html'}');

  static Future<EpubServer> start(Future<Uint8List> Function(String asset) load) async {
    final server = EpubServer._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      load,
    );
    server._outside.listen((request) {
      server._leaks.add(request.uri.pathSegments.last);
      request.response
        ..headers.set('Access-Control-Allow-Origin', '*')
        ..close();
    });
    server._own.listen(server._serve);
    return server;
  }

  Future<void> close() async {
    await _own.close(force: true);
    await _outside.close(force: true);
  }

  Future<void> _serve(HttpRequest request) async {
    final response = request.response;
    final segments = request.uri.pathSegments;
    if (segments.isEmpty || segments.first != _token) {
      response.statusCode = HttpStatus.notFound;
      return response.close();
    }
    final path = segments.skip(1).join('/');
    switch (path) {
      case 'leaks':
        response.write(jsonEncode(_leaks.toList()..sort()));
        _leaks.clear();
      case 'report':
        final body = await utf8.decodeStream(request);
        if (!_report.isCompleted) _report.complete(jsonDecode(body) as Map<String, dynamic>);
      case 'hostile.epub':
        response.add(hostileEpub(Uri.parse('http://127.0.0.1:${_outside.port}')));
      default:
        try {
          final unsafe = path == 'reader/unsafe.html';
          final bytes = await _load('assets/${unsafe ? 'reader/reader.html' : path}');
          response.headers.contentType = switch (path.split('.').last) {
            'html' => ContentType.html,
            'js' => ContentType('text', 'javascript', charset: 'utf-8'),
            'css' => ContentType('text', 'css', charset: 'utf-8'),
            _ => ContentType.binary,
          };
          if (!unsafe) response.headers.set('Content-Security-Policy', readerPolicy);
          response.add(bytes);
        } catch (_) {
          response.statusCode = HttpStatus.notFound;
        }
    }
    await response.close();
  }
}
