import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'graph_check.dart';
import 'report.dart';

class OneDriveCheckPage extends StatefulWidget {
  const OneDriveCheckPage({super.key});

  @override
  State<OneDriveCheckPage> createState() => _OneDriveCheckPageState();
}

class _OneDriveCheckPageState extends State<OneDriveCheckPage> {
  final _clientId = TextEditingController();
  final _lines = <String>[];
  var _scope = GraphCheck.appFolder;
  var _running = false;
  (String, String)? _signIn;

  Future<void> _run() async {
    setState(() {
      _running = true;
      _lines
        ..clear()
        ..add('permission asked for: $_scope');
    });
    void log(String line) {
      if (mounted) setState(() => _lines.add(line));
    }

    final check = GraphCheck(clientId: _clientId.text.trim(), scope: _scope, log: log);
    try {
      await check.signIn((url, code) => setState(() => _signIn = (url, code)));
      if (mounted) setState(() => _signIn = null);
      await check.run();
      log('finished');
    } catch (error) {
      log('STOPPED: $error');
    }
    if (mounted) setState(() => _running = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('4. OneDrive')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _clientId,
          decoration: const InputDecoration(labelText: 'Application (client) ID'),
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final (scope, label) in [
              (GraphCheck.appFolder, 'App folder only'),
              (GraphCheck.allFiles, 'All files (fallback)'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _scope == scope,
                onSelected: _running ? null : (_) => setState(() => _scope = scope),
              ),
            FilledButton(onPressed: _running ? null : _run, child: const Text('Run')),
            TextButton(
              onPressed: () => showReport(context, Report('OneDrive')..add('log', '\n${_lines.join('\n')}')),
              child: const Text('Show result'),
            ),
          ],
        ),
        if (_signIn case (final url, final code)) ...[
          SelectableText('Open $url and enter the code $code'),
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: code));
              launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
            },
            child: const Text('Copy the code and open the page'),
          ),
        ],
        SelectableText(_lines.join('\n')),
      ],
    ),
  );
}
