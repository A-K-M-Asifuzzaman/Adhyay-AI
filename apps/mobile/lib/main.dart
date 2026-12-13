import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/startup.dart';
import 'core/api/api_client.dart' show providerRetry;
import 'core/auth/auth.dart';
import 'core/content/content_repository.dart';
import 'core/content/install_identity.dart';
import 'core/content/offline_library.dart';
import 'core/photo/photo_questions.dart';
import 'core/settings/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Bundled fonts are OFL-licensed; list them on the in-app licences page.
  for (final (family, file) in [
    ('Anek Bangla', 'AnekBangla'),
    ('Hind Siliguri', 'HindSiliguri'),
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
  runApp(const AppStartup(initialize: _initialize));
}

Future<Widget> _initialize() async {
  final prefs = await SharedPreferences.getInstance();
  await forgetDeviceWideState(prefs);
  final auth = dataSource == 'api' ? await FirebaseAuthGateway.start() : null;
  // Downloads and photo questions live in application support storage, which the OS
  // does not purge and other apps cannot read.
  final storage = await getApplicationSupportDirectory();
  // Never in a device backup: a restored copy would bypass the server's permission.
  await excludeFromBackup(
    Directory('${storage.path}/offline'),
    ios: Platform.isIOS,
  );
  // This installation's identifier, kept where no backup reaches; rights records written
  // under another one (a restore, a transfer) are not trusted.
  final installDir = installIdentityDirectory(
    storage,
    android: Platform.isAndroid,
  );
  await excludeFromBackup(installDir, ios: Platform.isIOS);
  final installId = installIdentity(installDir);
  return ProviderScope(
    retry: providerRetry,
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      authGatewayProvider.overrideWithValue(auth),
      offlineStorageProvider.overrideWithValue(
        dataSource == 'api' ? storage : null,
      ),
      installIdProvider.overrideWithValue(installId),
      photoStorageProvider.overrideWithValue(storage),
    ],
    child: const AdhyayApp(),
  );
}
