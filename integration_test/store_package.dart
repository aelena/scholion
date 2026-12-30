import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'ebook_test.dart' as ebooks;
import 'handwriting_test.dart' as handwriting;

/// The tests of what Windows treats differently in an installed package. Not run
/// by `flutter test`, which starts the program itself: windows/store/test.ps1
/// packs this instead of the app, installs it and reads the report.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  group('e-books:', ebooks.main);
  group('handwriting:', handwriting.main);
  binding.allTestsPassed.future.then((_) {
    // Written under another name first, so that nobody reads half of it.
    File('$_report.part')
      ..writeAsStringSync(
        [
          for (final failure in binding.failureMethodsDetails)
            'FAILED ${failure.methodName}\n${failure.details}',
          'passed ${binding.results.length - binding.failureMethodsDetails.length}',
        ].join('\n'),
      )
      ..renameSync(_report);
  });
}

const _report = String.fromEnvironment('REPORT');
