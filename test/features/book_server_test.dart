import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/features/reading/book_server.dart';

void main() {
  late Directory folder;
  late BookServer server;
  // Tests are kept from the network, which includes this device.
  setUpAll(() => HttpOverrides.global = null);
  setUp(() async {
    folder = Directory.systemTemp.createTempSync('scholion');
    server = await BookServer.start(
      File('${folder.path}/book.epub')..writeAsStringSync('the book'),
      load: (name) async =>
          ByteData.sublistView(await File(name).readAsBytes()),
    );
  });
  tearDown(() async {
    await server.close();
    folder.deleteSync(recursive: true);
  });

  Future<HttpClientResponse> ask(
    String path, {
    String method = 'GET',
    String? host,
  }) async {
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final request = await client.openUrl(method, server.page.resolve(path));
    if (host != null) request.headers.set('host', host);
    return request.close();
  }

  test('it hands out the page, the fonts and the book, under rules', () async {
    for (final (path, type) in [
      ('reader.html', 'text/html'),
      ('reader.js', 'text/javascript'),
      ('foliate-js/vendor/zip.js', 'text/javascript'),
      ('../fonts/regular', 'font/ttf'),
      ('../book', 'application/octet-stream'),
    ]) {
      final answer = await ask(path);
      expect(answer.statusCode, 200, reason: path);
      expect(answer.headers.contentType!.mimeType, type);
      expect(
        answer.headers.value('content-security-policy'),
        BookServer.policy,
      );
      if (path == '../book') {
        expect(await utf8.decodeStream(answer), 'the book');
      }
    }
    expect(server.page.host, '127.0.0.1');
    expect(BookServer.policy, isNot(contains('http')));
    expect(BookServer.policy, contains("default-src 'none'"));
    expect(BookServer.policy, contains("script-src 'self';"));
  });

  test('it answers nothing else', () async {
    for (final path in [
      '/',
      '/reader/reader.html',
      '/book',
      '/guess/book',
      '../library.db',
      'missing.js',
      '..%2F..%2Fpubspec.yaml',
      'foliate-js/..%2F..%2F..%2Fpubspec.js',
      '../fonts/other',
    ]) {
      expect((await ask(path)).statusCode, isNot(200), reason: path);
    }
    // A page on the web that leads its own name to this address.
    final port = server.page.port;
    expect(
      (await ask('../book', host: 'evil.example:$port')).statusCode,
      isNot(200),
    );
    expect((await ask('../book', method: 'POST')).statusCode, isNot(200));
  });

  test('no two books share an address, and it ends with the book', () async {
    final other = await BookServer.start(
      File('${folder.path}/book.epub'),
      load: (_) async => ByteData(0),
    );
    expect(other.page.pathSegments.first, hasLength(32));
    expect(
      other.page.pathSegments.first,
      isNot(server.page.pathSegments.first),
    );
    final page = other.page;
    await other.close();
    await expectLater(
      HttpClient().getUrl(page).then((request) => request.close()),
      throwsA(isA<SocketException>()),
    );
  });

  test('a book that is gone is an error, not an empty book', () async {
    File('${folder.path}/book.epub').deleteSync();
    expect((await ask('../book')).statusCode, 500);
  });
}
