import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// What every check produces: plain text the tester copies into the reply.
class Report {
  Report(this.name);
  final String name;
  final _lines = <String>[];

  void add(String label, Object? value) => _lines.add('$label: $value');

  @override
  String toString() => [
    '== $name ==',
    'device: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
    'build: ${kReleaseLabel()}',
    ..._lines,
  ].join('\n');
}

String kReleaseLabel() => const bool.fromEnvironment('dart.vm.product') ? 'release' : 'debug or profile';

void showReport(BuildContext context, Object report) {
  final text = report.toString();
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Result'),
      content: SingleChildScrollView(child: SelectableText(text)),
      actions: [
        TextButton(
          onPressed: () => Clipboard.setData(ClipboardData(text: text)),
          child: const Text('Copy'),
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      ],
    ),
  );
}

/// The p-th percentile, 0 to 100, of an unsorted list.
double percentile(List<double> values, int p) {
  if (values.isEmpty) return 0;
  final sorted = [...values]..sort();
  return sorted[((sorted.length - 1) * p / 100).round()];
}
