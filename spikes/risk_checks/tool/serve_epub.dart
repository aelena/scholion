import 'dart:convert';
import 'dart:io';

import 'package:risk_checks/epub_server.dart';

/// Runs the EPUB check in any desktop browser: prints the address, then the report.
Future<void> main(List<String> args) async {
  final server = await EpubServer.start((asset) => File(asset).readAsBytes());
  stdout.writeln(server.page(check: !args.contains('--manual')));
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(await server.report));
  await server.close();
}
