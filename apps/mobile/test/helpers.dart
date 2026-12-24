import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:adhyay/app/app.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/core/content/pdf_page_renderer.dart';
import 'package:adhyay/core/settings/settings.dart';
import 'package:adhyay/features/tutor/data/tutor_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const phone = Size(390, 844);
const smallPhone = Size(320, 640);
const tablet = Size(1024, 768);

/// The real bundled demonstration book, read from disk once. Asset loading through
/// rootBundle is real async I/O that never completes inside the fake test clock.
final demoBundle = DemoBundle(
  asJson(jsonDecode(File('assets/demo/demo_textbook.json').readAsStringSync())),
);

/// A 1×1 PNG: stands in for a rendered page and records which page was asked for.
final onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

/// Runs a reader toolbar action: a button on wide screens, an item of its menu on phones.
Future<void> tapReaderAction(WidgetTester tester, String label) async {
  final button = find.byTooltip(label);
  if (button.evaluate().isNotEmpty) {
    await tester.tap(button);
  } else {
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
  }
  await tester.pumpAndSettle();
}

class FakePdfRenderer implements PdfPageRenderer {
  final requests = <int>[];
  final digests = <String>[];

  /// Region of each request (null for a whole page), in order.
  final regions = <Rect?>[];
  final widths = <int>[];

  @override
  Future<RenderedPdfPage> render({
    required String sha256,
    required Future<Uint8List> Function() bytes,
    required int pageIndex,
    required int widthPx,
    Rect? region,
  }) async {
    requests.add(pageIndex);
    digests.add(sha256);
    regions.add(region);
    widths.add(widthPx);
    return RenderedPdfPage(
      png: onePixelPng,
      width: 148,
      height: 210,
      pageCount: 5,
    );
  }
}

/// Serves the real demo PDF pages, rasterised once by PDFKit into test/fixtures/pdf_pages,
/// so rendered screens show the actual page.
class PageImageRenderer extends FakePdfRenderer {
  @override
  Future<RenderedPdfPage> render({
    required String sha256,
    required Future<Uint8List> Function() bytes,
    required int pageIndex,
    required int widthPx,
    Rect? region,
  }) async {
    requests.add(pageIndex);
    return RenderedPdfPage(
      png: File('test/fixtures/pdf_pages/p$pageIndex.png').readAsBytesSync(),
      width: 700,
      height: 993,
      pageCount: 5,
    );
  }
}

/// Firebase stand-in: any email signs in as `uid-<email>`; each forced refresh issues a new
/// token and is counted.
class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({String? signedInAs}) {
    if (signedInAs != null) {
      current = AuthUser(uid: 'uid-$signedInAs', email: signedInAs);
    }
  }

  final _changes = StreamController<AuthUser?>.broadcast();
  AuthUser? current;
  int refreshes = 0;

  /// While set, token requests wait for it (a slow token service).
  Completer<void>? tokenGate;

  String get token => 'token-${current?.uid}-$refreshes';

  @override
  String? get currentUid => current?.uid;

  @override
  Stream<AuthUser?> userChanges() async* {
    yield current;
    yield* _changes.stream;
  }

  @override
  Future<IdToken> idToken({bool forceRefresh = false}) async {
    final user = current;
    if (user == null) throw const ApiException(ApiErrorCode.unauthenticated);
    if (forceRefresh) refreshes++;
    final issued = (uid: user.uid, token: 'token-${user.uid}-$refreshes');
    await tokenGate?.future;
    return issued;
  }

  @override
  Future<void> signIn(String email, String password) async {
    if (password == 'wrong') {
      throw const SignInException(SignInError.credentials);
    }
    current = AuthUser(uid: 'uid-$email', email: email);
    _changes.add(current);
  }

  @override
  Future<void> createAccount(String email, String password) =>
      signIn(email, password);

  /// Emails a reset was requested for.
  final resets = <String>[];

  @override
  Future<void> sendPasswordReset(String email) async {
    if (!email.contains('@')) {
      throw const SignInException(SignInError.invalidEmail);
    }
    resets.add(email);
  }

  @override
  Future<void> signOut() async {
    current = null;
    _changes.add(null);
  }
}

void setScreen(WidgetTester tester, Size size, {double dpr = 3}) {
  tester.view.physicalSize = size * dpr;
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.reset);
}

/// Pumps the real app with in-memory preferences and no network access.
Future<SharedPreferences> pumpApp(
  WidgetTester tester, {
  Size size = phone,
  Map<String, Object> prefs = const {},
  List<Override> overrides = const [],
  Future<ServiceHealth> Function()? health,
  double textScale = 1,
  PdfPageRenderer? pdf,
  TutorRepository? tutor,
  DemoBundle? bundle,
  bool settle = true,
  double dpr = 3,
  bool apiMode = false,
}) async {
  setScreen(tester, size, dpr: dpr);
  SharedPreferences.setMockInitialValues(prefs);
  final store = await SharedPreferences.getInstance();
  await forgetDeviceWideState(store);
  await tester.pumpWidget(
    ProviderScope(
      // A fresh key per call: each pumpApp is a cold start with new provider state,
      // never an update of the previous tree.
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(store),
        serviceHealthProvider.overrideWith(
          (ref) =>
              health?.call() ??
              Future.value(
                const ServiceHealth(ok: true, contractVersion: '1.0.0-draft.1'),
              ),
        ),
        demoBundleProvider.overrideWith((ref) async => bundle ?? demoBundle),
        pdfPageRendererProvider.overrideWithValue(pdf ?? FakePdfRenderer()),
        // API mode keeps the real API tutor; callers supply the API client.
        if (apiMode)
          usesApiProvider.overrideWithValue(true)
        else
          tutorRepositoryProvider.overrideWithValue(
            tutor ??
                DemoTutorRepository(
                  () async => demoBundle,
                  step: Duration.zero,
                ),
          ),
        ...overrides,
      ],
      child: MediaQuery(
        data: MediaQueryData.fromView(
          tester.view,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: const AdhyayApp(),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return store;
}
