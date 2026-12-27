import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// Hands one e-book, and the page that shows it, to the web view: from this
/// device, at an address nobody else knows. See docs/decisions/m0-epub.md.
class BookServer {
  BookServer._(this._server, this._book, this._load, this._policy);

  final HttpServer _server;
  final File _book;
  final Future<ByteData> Function(String asset) _load;
  final String? _policy;

  /// Without it, any other app on the device could ask for the book.
  final String _token = base64Url.encode(
    List.generate(24, (_) => Random.secure().nextInt(256)),
  );

  /// Allows the app's own scripts, and the pictures, styles and fonts of the
  /// book itself. Everything else is refused, above all the scripts in a book
  /// and anything outside this device.
  static const policy =
      "default-src 'none'; script-src 'self'; "
      "style-src 'self' blob: 'unsafe-inline'; img-src blob: data:; "
      "font-src 'self' blob: data:; media-src blob:; frame-src blob:; "
      "connect-src 'self'; base-uri 'none'; form-action 'none'; "
      "object-src 'none'";

  /// [policy] is null only in the test that shows what it holds back.
  static Future<BookServer> start(
    File book, {
    required Future<ByteData> Function(String asset) load,
    String? policy = BookServer.policy,
  }) async {
    final server = BookServer._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      book,
      load,
      policy,
    );
    server._server.listen((request) => unawaited(server._answer(request)));
    return server;
  }

  Uri get page =>
      Uri.parse('http://127.0.0.1:${_server.port}/$_token/reader/reader.html');

  Future<void> close() => _server.close(force: true);

  static final _file = RegExp(
    r'^(foliate-js/(vendor/)?)?[a-z][a-z-]*\.(html|js|css)$',
  );

  static const _fonts = {
    'regular': 'EBGaramond_400Regular',
    'italic': 'EBGaramond_400Regular_Italic',
    'medium': 'EBGaramond_500Medium',
  };

  Future<void> _answer(HttpRequest request) async {
    final response = request.response;
    try {
      response.headers
        ..set('Cache-Control', 'no-store')
        ..set('X-Content-Type-Options', 'nosniff')
        ..set('Referrer-Policy', 'no-referrer')
        ..set('Cross-Origin-Resource-Policy', 'same-origin');
      if (_policy case final policy?) {
        response.headers.set('Content-Security-Policy', policy);
      }
      final [token, ...path] = request.uri.pathSegments.isEmpty
          ? ['']
          : request.uri.pathSegments;
      final isAllowed =
          token == _token &&
          request.method == 'GET' &&
          // A page elsewhere could lead its own name to this address.
          request.headers.value('host') == '127.0.0.1:${_server.port}';
      switch (path) {
        case ['book'] when isAllowed:
          response.headers.contentType = ContentType.binary;
          response.contentLength = await _book.length();
          await response.addStream(_book.openRead());
        case ['fonts', final name] when isAllowed && _fonts[name] != null:
          // Fonts in a book's chapter are asked for by a page without origin.
          response.headers
            ..contentType = ContentType('font', 'ttf')
            ..set('Access-Control-Allow-Origin', '*')
            ..set('Cross-Origin-Resource-Policy', 'cross-origin');
          response.add(
            await _asset('assets/fonts/eb_garamond/${_fonts[name]}.ttf'),
          );
        case ['reader', ...final file]
            when isAllowed && _file.hasMatch(file.join('/')):
          final name = file.join('/');
          final bytes = await _asset('assets/reader/$name');
          response.headers.contentType = switch (name.split('.').last) {
            'html' => ContentType.html,
            'js' => ContentType('text', 'javascript', charset: 'utf-8'),
            _ => ContentType('text', 'css', charset: 'utf-8'),
          };
          response.add(bytes);
        default:
          response.statusCode = HttpStatus.notFound;
      }
    } catch (_) {
      // The file is gone, or the web view stopped listening. The page says
      // that the book could not be opened.
      try {
        response.statusCode = HttpStatus.internalServerError;
      } on StateError {
        // Its beginning was sent already.
      }
    }
    try {
      await response.close();
    } on Exception {
      // Nobody is waiting for it any more.
    }
  }

  Future<Uint8List> _asset(String name) async {
    final data = await _load(name);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }
}
