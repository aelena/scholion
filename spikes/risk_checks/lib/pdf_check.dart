import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import 'report.dart';
import 'test_overlays.dart';
import 'test_pdf.dart';

/// One way of drawing overlays and caching pages, so they can be compared.
class PdfSetup {
  const PdfSetup(
    this.name, {
    this.overlays = true,
    this.cheapBlend = true,
    this.inkAsMesh = true,
    this.cacheMegabytes = 100,
    this.cacheExtent = 1,
  });

  /// The first attempt: 40 multiply blends and 1,800 separate lines per page.
  static const first = PdfSetup('first attempt', cheapBlend: false, inkAsMesh: false);
  static const tuned = PdfSetup('tuned', cacheMegabytes: 30, cacheExtent: 0.25);
  static const bare = PdfSetup('no overlays', overlays: false);

  final String name;
  final bool overlays, cheapBlend, inkAsMesh;
  final int cacheMegabytes;
  final double cacheExtent;
}

class PdfCheckPage extends StatefulWidget {
  const PdfCheckPage({super.key});

  @override
  State<PdfCheckPage> createState() => PdfCheckPageState();
}

class PdfCheckPageState extends State<PdfCheckPage> {
  File? _file;
  String _name = '';
  String _status = 'Pick a document';
  PdfSetup setup = PdfSetup.tuned;
  final _overlays = TestOverlays();
  late PdfViewerController _controller;
  final _opening = Stopwatch();
  int _memoryBefore = 0;
  int _openMs = 0;
  final _written = <String, File>{};
  Completer<void> _ready = Completer();

  Future<void> open(String name, Future<File> Function(Directory) make) async {
    setState(() => _status = 'Writing $name...');
    // Written once: a fresh 250 MB file keeps the disk and virus scanner busy,
    // which would disturb whatever is measured next.
    final file = _written[name] ??= await make(await getTemporaryDirectory());
    if (!mounted) return;
    setState(() {
      _file = null;
      _name = name;
    });
    await SchedulerBinding.instance.endOfFrame;
    _controller = PdfViewerController();
    _memoryBefore = ProcessInfo.currentRss;
    _ready = Completer();
    _opening
      ..reset()
      ..start();
    setState(() {
      _file = file;
      _status = '$name, ${(file.lengthSync() / 1e6).toStringAsFixed(1)} MB';
    });
    await _ready.future;
    // Timed here, not in measure(), which starts whenever someone taps the button.
    await _sharp(_controller);
    _openMs = _opening.elapsedMilliseconds;
  }

  Future<void> openText() => open('1,000-page text PDF', (dir) => writeTextPdf(File('${dir.path}/text.pdf')));

  Future<void> openScanned() => open('300-page scanned PDF', (dir) async {
    final scans = [for (var i = 0; i < 6; i++) (await rootBundle.load('assets/scans/scan$i.jpg')).buffer.asUint8List()];
    return writeScannedPdf(File('${dir.path}/scanned.pdf'), scans);
  });

  Future<void> _openOwn() async {
    final picked = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'PDF',
          extensions: ['pdf'],
          mimeTypes: ['application/pdf'],
          uniformTypeIdentifiers: ['com.adobe.pdf'],
        ),
      ],
    );
    if (picked != null) await open(picked.name, (_) async => File(picked.path));
  }

  /// Scrolls, zooms and jumps on its own while recording frames and memory.
  Future<Report> measure() async {
    final report = Report('PDF: $_name, ${setup.name}');
    final controller = _controller;
    var peak = ProcessInfo.currentRss;
    final memory = Timer.periodic(const Duration(milliseconds: 100), (_) => peak = max(peak, ProcessInfo.currentRss));
    final frames = <FrameTiming>[];
    void record(List<FrameTiming> timings) => frames.addAll(timings);
    SchedulerBinding.instance.addTimingsCallback(record);

    Future<List<FrameTiming>> phase(Future<void> Function() action) async {
      await Future<void>.delayed(const Duration(milliseconds: 1200)); // timings arrive in batches
      frames.clear();
      await action();
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      return [...frames];
    }

    final pages = controller.pageCount;
    final scroll = await phase(() async {
      for (final page in [1, pages ~/ 2]) {
        await controller.goToPage(pageNumber: page, duration: Duration.zero);
        await controller.goToPage(pageNumber: page + 12, duration: const Duration(seconds: 5));
      }
    });
    final zoom = await phase(() async {
      for (final page in [1, pages ~/ 2, pages]) {
        await controller.goToPage(pageNumber: page, duration: Duration.zero);
        for (final scale in [4.0, 1.0]) {
          await controller.setZoom(controller.centerPosition, scale, duration: const Duration(seconds: 1));
        }
      }
    });
    final jumps = <double>[];
    final rng = Random(7);
    for (var i = 0; i < 15; i++) {
      final watch = Stopwatch()..start();
      await controller.goToPage(pageNumber: 1 + rng.nextInt(pages), duration: Duration.zero);
      await _sharp(controller);
      jumps.add(watch.elapsedMicroseconds / 1000);
    }
    SchedulerBinding.instance.removeTimingsCallback(record);
    memory.cancel();

    report
      ..add('pages', pages)
      ..add('overlays', setup.overlays ? '40 highlights and 30 ink strokes per page' : 'off')
      ..add(
        'screen',
        '${controller.viewSize.width.round()}x${controller.viewSize.height.round()} at '
            '${ui.PlatformDispatcher.instance.views.first.devicePixelRatio}x, '
            '${ui.PlatformDispatcher.instance.views.first.display.refreshRate.round()} Hz',
      )
      ..add('open to sharp first page', '$_openMs ms')
      ..add('scroll', _frames(scroll))
      ..add(
        'scroll, late frames',
        '${_late(scroll.take(scroll.length ~/ 2))} in the first half, '
            '${_late(scroll.skip(scroll.length ~/ 2))} in the second',
      )
      ..add('zoom', _frames(zoom))
      ..add('jump to sharp page', 'median ${percentile(jumps, 50).round()} ms, worst ${jumps.reduce(max).round()} ms')
      ..add('memory', '${(_memoryBefore / 1e6).round()} MB before opening, ${(peak / 1e6).round()} MB at peak');
    return report;
  }

  /// Measures the open kind of document with every setup, lightest first, because
  /// memory a process once used is rarely given back.
  Future<String> compare(Future<void> Function() open) async {
    final reports = <Report>[];
    for (final next in [PdfSetup.bare, PdfSetup.tuned, PdfSetup.first]) {
      setup = next;
      await open();
      reports.add(await measure());
    }
    setState(() => setup = PdfSetup.tuned);
    return reports.join('\n\n');
  }

  Future<void> _report(Future<Object> Function() run) async {
    Object result;
    try {
      result = await run();
    } catch (error) {
      result = 'Measuring failed: $error';
    }
    if (mounted) showReport(context, result);
  }

  static int _late(Iterable<FrameTiming> frames) =>
      frames.where((f) => max(f.buildDuration.inMicroseconds, f.rasterDuration.inMicroseconds) > 16700).length;

  static String _frames(List<FrameTiming> frames) {
    double ms(Duration d) => d.inMicroseconds / 1000;
    final build = [for (final f in frames) ms(f.buildDuration)];
    final raster = [for (final f in frames) ms(f.rasterDuration)];
    return '${frames.length} frames, ${_late(frames)} over 16.7 ms, '
        'build p50/p99 ${percentile(build, 50).toStringAsFixed(1)}/${percentile(build, 99).toStringAsFixed(1)} ms, '
        'raster p50/p99 ${percentile(raster, 50).toStringAsFixed(1)}/${percentile(raster, 99).toStringAsFixed(1)} ms';
  }

  static Future<void> _sharp(PdfViewerController controller) async {
    // The state is only re-evaluated once the new position has been painted.
    await SchedulerBinding.instance.endOfFrame;
    final deadline = Stopwatch()..start();
    while (controller.visibleRenderState.value != PdfVisibleRenderState.ready) {
      if (deadline.elapsed > const Duration(seconds: 30)) throw TimeoutException('page never became sharp');
      await Future<void>.delayed(const Duration(milliseconds: 4));
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    return Scaffold(
      appBar: AppBar(title: const Text('2. Large PDFs')),
      body: Column(
        children: [
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(onPressed: openText, child: const Text('Text, 1,000 pages')),
              TextButton(onPressed: openScanned, child: const Text('Scanned, 300 pages')),
              TextButton(onPressed: _openOwn, child: const Text('My own PDF')),
              FilledButton(
                onPressed: () => _report(() => compare(openText)),
                child: const Text('Compare on text (2 min, hands off)'),
              ),
              FilledButton(
                onPressed: () => _report(() => compare(openScanned)),
                child: const Text('Compare on scans (2 min, hands off)'),
              ),
              TextButton(
                onPressed: file == null ? null : () => _report(measure),
                child: const Text('Measure the open document (30 s)'),
              ),
              Text(_status),
            ],
          ),
          Expanded(
            child: file == null
                ? const SizedBox()
                : PdfViewer.file(
                    file.path,
                    key: ObjectKey(_controller),
                    controller: _controller,
                    params: PdfViewerParams(
                      maxImageBytesCachedOnMemory: setup.cacheMegabytes * 1024 * 1024,
                      horizontalCacheExtent: setup.cacheExtent,
                      verticalCacheExtent: setup.cacheExtent,
                      pagePaintCallbacks: [
                        if (setup.overlays)
                          (canvas, rect, page) => _overlays.paint(
                            canvas,
                            rect,
                            page.pageNumber,
                            cheapBlend: setup.cheapBlend,
                            inkAsMesh: setup.inkAsMesh,
                          ),
                      ],
                      onViewerReady: (_, _) {
                        if (!_ready.isCompleted) _ready.complete();
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
