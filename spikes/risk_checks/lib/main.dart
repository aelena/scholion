import 'package:material_ui/material_ui.dart';

import 'epub_check.dart';
import 'onedrive_check.dart';
import 'pdf_check.dart';
import 'pen_check.dart';

void main() => runApp(const RiskChecksApp());

/// Throwaway: plain widgets on purpose, none of docs/DESIGN.md applies here.
class RiskChecksApp extends StatelessWidget {
  const RiskChecksApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Risk checks',
    home: Builder(
      builder: (context) => Scaffold(
        appBar: AppBar(title: const Text('Milestone 0 risk checks')),
        body: ListView(
          children: [
            for (final (title, page) in [
              ('1. Pen', const PenCheckPage()),
              ('2. Large PDFs', const PdfCheckPage()),
              ('3. EPUB', const EpubCheckPage()),
              ('4. OneDrive', const OneDriveCheckPage()),
            ])
              ListTile(
                title: Text(title),
                onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page)),
              ),
          ],
        ),
      ),
    ),
  );
}
