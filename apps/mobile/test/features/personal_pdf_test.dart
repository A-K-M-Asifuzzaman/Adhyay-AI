// Personal PDF import: only the file's SHA-256 leaves the device. A match with a processed
// official book adds it to the library; any other answer than "no such book" is an error.
import 'dart:convert';
import 'dart:typed_data';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/features/curriculum/presentation/personal_pdf.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/api_client_test.dart' show FakeAdapter;

void main() {
  final pdf = Uint8List.fromList(utf8.encode('%PDF-1.4 a learner file'));

  ProviderContainer containerAnswering(
    int status,
    Object body,
    List<Object?> sent,
  ) {
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = FakeAdapter((options) async {
        sent.add(options.data);
        return ResponseBody.fromString(
          jsonEncode(body),
          status,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });
    return ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(ApiClient(dio))],
    );
  }

  test('a matching file joins the library; only its hash is sent', () async {
    final sent = <Object?>[];
    final c = containerAnswering(200, {
      'status': 'live',
      'request_id': 'r',
      'data': {'book_id': 'nctb-2026-ExampleToken1', 'in_library': true},
    }, sent);
    final (outcome, file) = await c.read(importPdfProvider)(pdf);
    expect(outcome, ImportOutcome.matchedOfficialBook);
    expect(file, isNull);
    expect(sent.single, {
      'source_sha256': crypto.sha256.convert(pdf).toString(),
    });
  });

  test('a server failure is reported, never treated as "keep it"', () async {
    final c = containerAnswering(503, {
      'error': {'code': 'dependency_unavailable', 'message': 'down'},
    }, []);
    expect(c.read(importPdfProvider)(pdf), throwsA(isA<ApiException>()));
  });
}
