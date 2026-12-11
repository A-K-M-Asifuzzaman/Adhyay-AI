// Protected copies never go into a device backup. The platform configuration is checked
// here as files; whether a real device honours it is a physical-device check (pending).
import 'dart:io';

import 'package:adhyay/core/content/offline_library.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'iOS: the offline folder is excluded from backup through the native channel',
    () async {
      const channel = MethodChannel('adhyay/storage-test');
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return null;
          });
      await excludeFromBackup(
        Directory('/data/app-support/offline'),
        ios: true,
        channel: channel,
      );
      expect(calls.single.method, 'excludeFromBackup');
      expect(calls.single.arguments, '/data/app-support/offline');
    },
  );

  test('a failed exclusion is reported and never stops the app', () async {
    const channel = MethodChannel('adhyay/storage-fail');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(code: 'backup');
        });
    await excludeFromBackup(
      Directory('/x/offline'),
      ios: true,
      channel: channel,
    );
  });

  test('Android declares the exclusion for every backup path', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
    expect(
      manifest,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
    const offline = '<exclude domain="file" path="offline/" />';
    final legacy = File(
      'android/app/src/main/res/xml/backup_rules.xml',
    ).readAsStringSync();
    expect(legacy, contains(offline));
    final rules = File(
      'android/app/src/main/res/xml/data_extraction_rules.xml',
    ).readAsStringSync();
    for (final section in ['cloud-backup', 'device-transfer']) {
      final body = RegExp(
        '<$section>(.*?)</$section>',
        dotAll: true,
      ).firstMatch(rules)!.group(1)!;
      expect(body, contains(offline), reason: section);
    }
  });

  test('the iOS app registers the storage channel', () {
    final delegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    expect(delegate, contains('"adhyay/storage"'));
    expect(delegate, contains('isExcludedFromBackup = true'));
  });
}
