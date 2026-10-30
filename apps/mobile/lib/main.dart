import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/auth/auth.dart';
import 'core/content/content_repository.dart';
import 'core/settings/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Bundled fonts are OFL-licensed; list them on the in-app licences page.
  for (final (family, file) in [
    ('Inter', 'Inter'),
    ('Noto Sans Bengali', 'NotoSansBengali'),
    ('Tiro Bangla', 'TiroBangla'),
  ]) {
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks([
        family,
      ], await rootBundle.loadString('assets/fonts/$file-OFL.txt'));
    });
  }
  final prefs = await SharedPreferences.getInstance();
  await forgetDeviceWideState(prefs);
  final auth = dataSource == 'api' ? await FirebaseAuthGateway.start() : null;
  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authGatewayProvider.overrideWithValue(auth),
      ],
      child: const AdhyayApp(),
    ),
  );
}
