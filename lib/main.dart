import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';

void main() {
  LicenseRegistry.addLicense(_fontLicences);
  LicenseRegistry.addLicense(_ebookLicences);
  runApp(const ScholionApp());
}

/// The Open Font License requires its text to travel with the fonts.
Stream<LicenseEntry> _fontLicences() async* {
  const fonts = {
    'Cormorant Garamond': 'cormorant_garamond',
    'EB Garamond': 'eb_garamond',
    'IBM Plex Mono': 'ibm_plex_mono',
  };
  for (final MapEntry(key: name, value: folder) in fonts.entries) {
    final text = await rootBundle.loadString('assets/fonts/$folder/OFL.txt');
    yield LicenseEntryWithLineBreaks([name], text);
  }
}

/// What shows e-books travels inside the app, and its licences with it.
Stream<LicenseEntry> _ebookLicences() async* {
  const parts = {
    'foliate-js': 'LICENSE',
    'zip.js': 'vendor/LICENSE-zip.txt',
    'fflate': 'vendor/LICENSE-fflate.txt',
  };
  for (final MapEntry(key: name, value: file) in parts.entries) {
    final text = await rootBundle.loadString('assets/reader/foliate-js/$file');
    yield LicenseEntryWithLineBreaks([name], text);
  }
}
