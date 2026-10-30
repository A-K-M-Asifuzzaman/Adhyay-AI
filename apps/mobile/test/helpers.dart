import 'dart:convert';
import 'dart:io';

import 'package:adhyay/app/app.dart';
import 'package:adhyay/core/api/api_client.dart';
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

class FakePdfRenderer implements PdfPageRenderer {
  final requests = <int>[];

  @override
  Future<RenderedPdfPage> render({
    required String documentKey,
    required Future<Uint8List> Function() bytes,
    required int pageIndex,
    required int widthPx,
  }) async {
    requests.add(pageIndex);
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
    required String documentKey,
    required Future<Uint8List> Function() bytes,
    required int pageIndex,
    required int widthPx,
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
}) async {
  setScreen(tester, size, dpr: dpr);
  SharedPreferences.setMockInitialValues(prefs);
  final store = await SharedPreferences.getInstance();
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
        tutorRepositoryProvider.overrideWithValue(
          tutor ??
              DemoTutorRepository(() async => demoBundle, step: Duration.zero),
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
