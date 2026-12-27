import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// The OneDrive questions, asked of Microsoft Graph in order.
///
/// Only step names, status codes and sizes go into the log. Tokens stay in memory.
class GraphCheck {
  GraphCheck({
    required this.clientId,
    required this.scope,
    required this.log,
    this.largeBytes = 100 * 1024 * 1024,
    http.Client? client,
    this.login = 'https://login.microsoftonline.com/consumers/oauth2/v2.0',
    this.graph = 'https://graph.microsoft.com/v1.0',
  }) : _http = client ?? http.Client();

  static const appFolder = 'Files.ReadWrite.AppFolder';
  static const allFiles = 'Files.ReadWrite';

  final String clientId, scope, login, graph;
  final int largeBytes;
  final void Function(String line) log;
  final http.Client _http;
  String _token = '';

  /// Device-code sign-in: no redirect address to set up, so it suits a test.
  Future<void> signIn(void Function(String url, String code) show) async {
    final asked = await _http.post(Uri.parse('$login/devicecode'), body: {'client_id': clientId, 'scope': scope});
    final code = jsonDecode(asked.body) as Map<String, dynamic>;
    if (asked.statusCode != 200) throw StateError('sign-in refused: ${code['error']} ${code['error_description']}');
    show(code['verification_uri'] as String, code['user_code'] as String);
    var pause = Duration(seconds: code['interval'] as int);
    while (true) {
      await Future<void>.delayed(pause);
      final polled = await _http.post(
        Uri.parse('$login/token'),
        body: {
          'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
          'client_id': clientId,
          'device_code': code['device_code'] as String,
        },
      );
      final answer = jsonDecode(polled.body) as Map<String, dynamic>;
      if (polled.statusCode == 200) {
        _token = answer['access_token'] as String;
        log('signed in, granted: ${answer['scope']}');
        return;
      }
      switch (answer['error']) {
        case 'authorization_pending':
          continue;
        case 'slow_down':
          pause += const Duration(seconds: 5);
        default:
          throw StateError('sign-in failed: ${answer['error']} ${answer['error_description']}');
      }
    }
  }

  Future<void> run() async {
    final root = await _json('app folder', 'GET', '/me/drive/special/approot');
    final rootId = root['id'] as String;
    final folder = '/me/drive/items/$rootId';

    // 1. Change queries. Only the whole-drive address is documented, the app folder ones are the hope.
    String? delta;
    for (final (name, path) in [
      ('on the whole drive', '/me/drive/root/delta'),
      ('on the app folder by name', '/me/drive/special/approot/delta'),
      ('on the app folder by id', '$folder/delta'),
    ]) {
      delta = await _changes('change query $name', '$graph$path') ?? delta;
    }

    // 2. Small file: create, overwrite with an old etag, then see it in the change feed.
    final small = await _json('small upload', 'PUT', '$folder:/spike/note.json:/content', body: utf8.encode('{"n":1}'));
    final id = small['id'] as String;
    await _json(
      'overwrite with current etag',
      'PUT',
      '/me/drive/items/$id/content',
      body: utf8.encode('{"n":2}'),
      headers: {'If-Match': small['eTag'] as String},
    );
    await _json(
      'overwrite with OLD etag (want 412)',
      'PUT',
      '/me/drive/items/$id/content',
      body: utf8.encode('{"n":3}'),
      headers: {'If-Match': small['eTag'] as String},
      allowFailure: true,
    );
    if (delta != null) await _changes('changes after editing (want at least 1)', delta);

    // 3. Large upload, dropped half way and resumed from what the server says it has.
    try {
      await _large('$folder:/spike/large.bin:/createUploadSession');
    } catch (error) {
      log('LARGE UPLOAD FAILED: $error');
    }

    // 4. Deletion must show up as a change too.
    final gone = await _call('DELETE', Uri.parse('$graph/me/drive/items/$id'));
    log('delete small file: HTTP ${gone.statusCode}');
    if (delta != null) await _changes('changes after deleting', delta);
  }

  Future<void> _large(String sessionPath) async {
    const chunk = 10 * 1024 * 1024; // Graph wants multiples of 320 KiB
    final rng = Random(1);
    final data = Uint8List(largeBytes);
    for (var i = 0; i < data.length; i += 97) {
      data[i] = rng.nextInt(256);
    }
    final session = await _json(
      'open upload session',
      'POST',
      sessionPath,
      body: utf8.encode('{"item":{"@microsoft.graph.conflictBehavior":"replace"}}'),
      headers: {'Content-Type': 'application/json'},
    );
    final url = Uri.parse(session['uploadUrl'] as String);
    final watch = Stopwatch()..start();
    var at = 0, resumed = false;
    Map<String, dynamic>? item;
    while (item == null) {
      final end = min(at + chunk, data.length);
      // The upload address carries its own permission, so no token is sent to it.
      final sent = await _http.put(
        url,
        headers: {'Content-Range': 'bytes $at-${end - 1}/${data.length}'},
        body: Uint8List.sublistView(data, at, end),
      );
      if (sent.statusCode == 200 || sent.statusCode == 201) {
        item = jsonDecode(sent.body) as Map<String, dynamic>;
      } else if (sent.statusCode == 202) {
        at = end;
        if (!resumed && at >= data.length ~/ 2) {
          resumed = true;
          final status = await _http.get(url);
          final expected =
              ((jsonDecode(status.body) as Map<String, dynamic>)['nextExpectedRanges'] as List).first as String;
          at = int.parse(expected.split('-').first);
          log('paused at $end, server asks to resume from $at: ${at == end ? 'OK' : 'DIFFERENT'}');
        }
      } else {
        throw StateError('large upload failed at byte $at: HTTP ${sent.statusCode} ${sent.body}');
      }
    }
    log('large upload: ${data.length} bytes in ${watch.elapsed.inSeconds} s');
    final back = await _call('GET', Uri.parse('$graph/me/drive/items/${item['id']}/content'));
    log('large download matches: ${sha256.convert(back.bodyBytes) == sha256.convert(data)}');
    final removed = await _call('DELETE', Uri.parse('$graph/me/drive/items/${item['id']}'));
    log('delete large file: HTTP ${removed.statusCode}');
  }

  /// Follows the feed to its end. Returns the address for the next call, or null if refused.
  Future<String?> _changes(String name, String url) async {
    var count = 0, deleted = 0;
    while (true) {
      final answer = await _call('GET', Uri.parse(url));
      if (answer.statusCode != 200) {
        log('$name: REFUSED, HTTP ${answer.statusCode} ${_error(answer)}');
        return null;
      }
      final page = jsonDecode(answer.body) as Map<String, dynamic>;
      for (final item in page['value'] as List) {
        count++;
        if ((item as Map).containsKey('deleted')) deleted++;
      }
      if (page['@odata.nextLink'] case final String next) {
        url = next;
        continue;
      }
      log('$name: OK, $count items, $deleted of them deletions');
      return page['@odata.deltaLink'] as String?;
    }
  }

  Future<Map<String, dynamic>> _json(
    String name,
    String method,
    String path, {
    List<int>? body,
    Map<String, String> headers = const {},
    bool allowFailure = false,
  }) async {
    final answer = await _call(method, Uri.parse('$graph$path'), body: body, headers: headers);
    final ok = answer.statusCode < 300;
    log('$name: HTTP ${answer.statusCode}${ok ? '' : ' ${_error(answer)}'}');
    if (!ok && !allowFailure) throw StateError('stopped at "$name"');
    return ok ? jsonDecode(answer.body) as Map<String, dynamic> : const {};
  }

  Future<http.Response> _call(String method, Uri url, {List<int>? body, Map<String, String> headers = const {}}) async {
    final request = http.Request(method, url)..headers.addAll({'Authorization': 'Bearer $_token', ...headers});
    if (body != null) request.bodyBytes = body;
    return http.Response.fromStream(await _http.send(request));
  }

  static String _error(http.Response answer) {
    try {
      final error = (jsonDecode(answer.body) as Map)['error'] as Map;
      return '${error['code']}: ${error['message']}';
    } catch (_) {
      return '';
    }
  }
}
