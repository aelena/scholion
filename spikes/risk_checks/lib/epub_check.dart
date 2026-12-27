import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

import 'epub_server.dart';
import 'report.dart';

Future<Uint8List> loadAsset(String asset) async => (await rootBundle.load(asset)).buffer.asUint8List();

class EpubCheckPage extends StatefulWidget {
  const EpubCheckPage({super.key, this.onReport});

  /// When set, the page tests itself on opening and hands the result over.
  final void Function(Map<String, dynamic>)? onReport;

  @override
  State<EpubCheckPage> createState() => _EpubCheckPageState();
}

class _EpubCheckPageState extends State<EpubCheckPage> {
  EpubServer? _server;
  InAppWebViewController? _web;

  @override
  void initState() {
    super.initState();
    EpubServer.start(loadAsset).then((server) {
      if (!mounted) return server.close();
      setState(() => _server = server);
      server.report.then((report) {
        if (!mounted) return;
        if (widget.onReport case final done?) return done(report);
        final text = Report('EPUB')..add('result', const JsonEncoder.withIndent('  ').convert(report));
        showReport(context, text);
      });
    });
  }

  @override
  void dispose() {
    _server?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final server = _server;
    if (server == null) return const SizedBox();
    final start = server.page(check: widget.onReport != null);
    return Scaffold(
      appBar: AppBar(
        title: const Text('3. EPUB'),
        actions: [
          TextButton(
            onPressed: () => _web?.loadUrl(urlRequest: URLRequest(url: WebUri.uri(server.page(check: true)))),
            child: const Text('Run the check'),
          ),
        ],
      ),
      body: InAppWebView(
        initialUrlRequest: URLRequest(url: WebUri.uri(start)),
        initialSettings: InAppWebViewSettings(
          useShouldOverrideUrlLoading: true,
          disableContextMenu: true,
          supportZoom: false,
        ),
        onWebViewCreated: (controller) => _web = controller,
        // Nothing but our own page may ever fill the WebView. Frames answer to the policy.
        shouldOverrideUrlLoading: (_, action) async =>
            !action.isForMainFrame || action.request.url?.origin == start.origin
            ? NavigationActionPolicy.ALLOW
            : NavigationActionPolicy.CANCEL,
      ),
    );
  }
}
