import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// What the page that shows an e-book has to say: a name, and what goes with
/// it. See `send` in assets/reader/reader.js.
typedef PageMessage = void Function(String type, Map<String, Object?> data);

/// The page that shows an e-book, as [EbookReaderEngine] talks to it. Tests
/// put another one in its place, because a widget test has no web view.
abstract class BookPage {
  /// Shows [address]. Everything the page says goes to [onMessage].
  Widget build(Uri address, PageMessage onMessage, VoidCallback onFailed);

  /// Calls a function of the page.
  void call(String function, [List<Object?> arguments = const []]);

  /// Takes the keyboard back from the page.
  void releaseKeyboard();
}

/// The page in the web view of the system.
class WebBookPage implements BookPage {
  InAppWebViewController? _web;

  /// To look into the page itself.
  @visibleForTesting
  InAppWebViewController? get web => _web;

  static const _window = MethodChannel('io.github.aelena.scholion/window');

  /// On Windows the web view keeps its files beside the program unless told
  /// otherwise, where an installed app may not write.
  static Future<WebViewEnvironment?>? _environment;

  static Future<WebViewEnvironment?> _findEnvironment() async {
    if (!Platform.isWindows) return null;
    if (await WebViewEnvironment.getAvailableVersion() == null) {
      throw StateError('WebView2 is not installed');
    }
    final folder = await getApplicationSupportDirectory();
    return WebViewEnvironment.create(
      settings: WebViewEnvironmentSettings(
        userDataFolder: p.join(folder.path, 'webview'),
        // A crash report can hold what was on the page. It stays on the PC.
        isCustomCrashReportingEnabled: true,
      ),
    );
  }

  @override
  Widget build(Uri address, PageMessage onMessage, VoidCallback onFailed) =>
      FutureBuilder(
        future: _environment ??= _findEnvironment(),
        builder: (context, found) {
          if (found.hasError) {
            _environment = null;
            scheduleMicrotask(onFailed);
          }
          if (found.connectionState != ConnectionState.done || found.hasError) {
            return const SizedBox.expand();
          }
          return _view(address, onMessage, onFailed, found.data);
        },
      );

  Widget _view(
    Uri address,
    PageMessage onMessage,
    VoidCallback onFailed,
    WebViewEnvironment? environment,
  ) => InAppWebView(
    webViewEnvironment: environment,
    initialUrlRequest: URLRequest(url: WebUri.uri(address)),
    initialSettings: InAppWebViewSettings(
      useShouldOverrideUrlLoading: true,
      // The words of the app stand beside a selection instead.
      disableContextMenu: true,
      supportZoom: false,
      transparentBackground: true,
      browserAcceleratorKeysEnabled: false,
      isInspectable: kDebugMode,
      // Nothing of a book stays behind.
      incognito: true,
      // SmartScreen would ask Microsoft about addresses. Only the app's own page
      // is ever shown, and links open in the system browser.
      reputationCheckingRequired: false,
      cacheEnabled: false,
      javaScriptCanOpenWindowsAutomatically: false,
      javaScriptBridgeForMainFrameOnly: true,
      allowFileAccess: false,
      allowContentAccess: false,
      geolocationEnabled: false,
      verticalScrollBarEnabled: false,
      horizontalScrollBarEnabled: false,
      disallowOverScroll: true,
      allowsLinkPreview: false,
      allowsBackForwardNavigationGestures: false,
    ),
    // A finger on the page belongs to the page.
    gestureRecognizers: {
      Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
    },
    onWebViewCreated: (web) {
      _web = web;
      web.addJavaScriptHandler(
        handlerName: 'reader',
        callback: (arguments) {
          if (arguments case [
            final String type,
            final Map<Object?, Object?> data,
          ]) {
            onMessage(type, data.cast());
          }
        },
      );
    },
    // Nothing but the app's own page ever fills the web view.
    shouldOverrideUrlLoading: (_, action) async =>
        !action.isForMainFrame || action.request.url?.uriValue == address
        ? NavigationActionPolicy.ALLOW
        : NavigationActionPolicy.CANCEL,
    onReceivedError: (_, request, _) {
      if (request.isForMainFrame ?? false) onFailed();
    },
    // Android stops the page to free memory, and iPadOS too.
    onRenderProcessGone: (_, _) => onFailed(),
    onWebContentProcessDidTerminate: (_) => onFailed(),
  );

  @override
  void call(String function, [List<Object?> arguments = const []]) {
    // JSON is JavaScript, but for two line breaks that older engines refuse.
    final list = [for (final it in arguments) jsonEncode(it)]
        .join(',')
        .replaceAll('\u2028', r'\u2028')
        .replaceAll('\u2029', r'\u2029');
    // The page may be gone already.
    unawaited(
      _web
          ?.evaluateJavascript(source: 'void reader.$function($list)')
          .catchError((_) {}),
    );
  }

  @override
  void releaseKeyboard() {
    if (!Platform.isWindows) return;
    unawaited(_window.invokeMethod<void>('focus').catchError((_) {}));
  }
}
