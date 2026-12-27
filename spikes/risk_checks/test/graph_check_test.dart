import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:risk_checks/graph_check.dart';

/// Proves the test code only. How the real OneDrive behaves is the open question.
void main() {
  test('runs every step, resumes the upload and never sends the token to the upload address', () async {
    final lines = <String>[];
    final files = <String, List<int>>{};
    final upload = <int>[];
    final changed = <Map<String, Object>>[];
    http.Response json(Object body, [int status = 200]) => http.Response(jsonEncode(body), status);

    final fake = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/devicecode')) {
        return json({'device_code': 'd', 'user_code': 'ABC', 'verification_uri': 'https://x', 'interval': 0});
      }
      if (path.endsWith('/token')) return json({'access_token': 'secret', 'scope': 'granted'});
      if (path == '/upload') {
        expect(request.headers, isNot(contains('Authorization')));
        if (request.method == 'GET') {
          return json({
            'nextExpectedRanges': ['${upload.length}-'],
          });
        }
        final range = RegExp(r'bytes (\d+)-(\d+)/(\d+)').firstMatch(request.headers['Content-Range']!)!;
        expect(int.parse(range[1]!), upload.length);
        upload.addAll(request.bodyBytes);
        if (upload.length < int.parse(range[3]!)) return json({}, 202);
        files['large'] = upload;
        return json({'id': 'large'}, 201);
      }
      expect(request.headers['Authorization'], 'Bearer secret');
      if (path.endsWith('/approot')) return json({'id': 'folder'});
      if (path.contains('/special/approot/delta') || path.endsWith('/root/delta')) {
        return json({
          'error': {'code': 'notSupported', 'message': 'no'},
        }, 400);
      }
      if (path.endsWith('/delta')) {
        final answer = json({
          'value': [...changed],
          '@odata.deltaLink': '${request.url}',
        });
        changed.clear();
        return answer;
      }
      if (path.endsWith('/createUploadSession')) return json({'uploadUrl': 'https://up.example/upload'});
      if (request.method == 'DELETE') {
        changed.add({'id': 'x', 'deleted': <String, Object>{}});
        return http.Response('', 204);
      }
      if (request.method == 'PUT') {
        if ((request.headers['If-Match'] ?? 'v${files.length}') != 'v${files.length}') {
          return json({
            'error': {'code': 'preconditionFailed', 'message': ''},
          }, 412);
        }
        files['small${files.length}'] = request.bodyBytes;
        changed.add({'id': 'small'});
        return json({'id': 'small', 'eTag': 'v${files.length}'});
      }
      return http.Response.bytes(files['large']!, 200);
    });

    final check = GraphCheck(
      clientId: 'c',
      scope: GraphCheck.appFolder,
      log: lines.add,
      client: fake,
      largeBytes: 25 * pow(2, 20).toInt(),
    );
    await check.signIn((_, _) {});
    await check.run();

    expect(lines, contains('change query on the app folder by name: REFUSED, HTTP 400 notSupported: no'));
    expect(lines, contains('change query on the app folder by id: OK, 0 items, 0 of them deletions'));
    expect(lines, contains(startsWith('overwrite with OLD etag (want 412): HTTP 412')));
    expect(lines, contains('changes after editing (want at least 1): OK, 2 items, 0 of them deletions'));
    expect(lines, contains(contains('server asks to resume from')));
    expect(lines.where((line) => line.contains('DIFFERENT')), isEmpty);
    expect(lines, contains('large download matches: true'));
    expect(lines.join(), isNot(contains('secret')));
  });
}
