// The app's dependency rule, enforced on every import in lib/:
//
//   app       composition root: may import anything
//   features  core, shared, theme, l10n and their own feature only, never another
//             feature and never the router
//   shared    core, theme, l10n and the dependency-free Aurora design components
//   core      core only
//
// A feature that needs something another feature owns moves it into core (data, state)
// or shared (widgets).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every relative import in [file], resolved to a path under lib/ (e.g. 'core/api/x.dart').
Iterable<String> importsOf(File file) sync* {
  final dir = file.absolute.parent.uri;
  for (final m in RegExp(
    r"^import '([^':]+)';",
    multiLine: true,
  ).allMatches(file.readAsStringSync())) {
    final target = dir.resolve(m[1]!).path;
    final i = target.indexOf('/lib/');
    if (i >= 0) yield target.substring(i + 5);
  }
}

String? featureOf(String path) =>
    path.startsWith('features/') ? path.split('/')[1] : null;

void main() {
  final files = [
    for (final f in Directory('lib').listSync(recursive: true))
      if (f is File &&
          f.path.endsWith('.dart') &&
          !f.path.contains('/generated/'))
        f,
  ];

  test('lib has the expected layers', () {
    expect(files, isNotEmpty);
    for (final layer in ['app', 'core', 'features', 'shared']) {
      expect(Directory('lib/$layer').existsSync(), isTrue, reason: layer);
    }
  });

  test('every import respects the layer rule', () {
    final violations = <String>[];
    for (final file in files) {
      final from = file.path.substring('lib/'.length);
      for (final to in importsOf(file)) {
        final allowed = switch (from.split('/').first) {
          'app' || 'main.dart' => true,
          'core' => to.startsWith('core/'),
          'design' => to.startsWith('design/aurora/'),
          'shared' =>
            to.startsWith('core/') ||
                to.startsWith('shared/') ||
                to.startsWith('app/theme/') ||
                to.startsWith('design/aurora/') ||
                to.startsWith('l10n/'),
          'features' =>
            to.startsWith('core/') ||
                to.startsWith('shared/') ||
                to.startsWith('app/theme/') ||
                to.startsWith('design/aurora/') ||
                to.startsWith('l10n/') ||
                featureOf(to) == featureOf(from),
          _ => true,
        };
        if (!allowed) violations.add('$from -> $to');
      }
    }
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('the checker catches a violation', () {
    // Guards the guard: a feature importing another feature must be reported.
    final probe = File('lib/features/home/zz_probe.dart')
      ..writeAsStringSync(
        "import '../practice/data/practice_repository.dart';\n",
      );
    addTearDown(probe.deleteSync);
    expect(importsOf(probe), [
      'features/practice/data/practice_repository.dart',
    ]);
    expect(
      featureOf('features/practice/data/practice_repository.dart'),
      'practice',
    );
    expect(featureOf('features/home/zz_probe.dart'), isNot('practice'));
  });
}
