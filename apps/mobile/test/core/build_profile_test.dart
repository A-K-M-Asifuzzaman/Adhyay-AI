// Phase E-03: the academic-demo build may use loopback HTTP and the Auth Emulator in a
// release build; the normal release build never may.
import 'package:adhyay/core/config/build_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const http = 'http://127.0.0.1:8016', https = 'https://api.example.org';
  const lan = 'http://192.168.1.20:8016', name = 'http://localhost:8016';

  test('a normal release build is HTTPS-only', () {
    for (final url in [http, lan, name, 'ftp://127.0.0.1', 'not a url']) {
      expect(
        resolveApiBaseUrl(url, release: true, academicDemo: false),
        isNull,
        reason: url,
      );
    }
    expect(resolveApiBaseUrl(https, release: true, academicDemo: false), https);
    expect(resolveApiBaseUrl('', release: true, academicDemo: false), isNull);
  });

  test('the academic-demo release allows plain HTTP to loopback only', () {
    expect(resolveApiBaseUrl(http, release: true, academicDemo: true), http);
    expect(resolveApiBaseUrl(name, release: true, academicDemo: true), name);
    expect(resolveApiBaseUrl(https, release: true, academicDemo: true), https);
    expect(resolveApiBaseUrl(lan, release: true, academicDemo: true), isNull);
    expect(
      resolveApiBaseUrl(
        'http://127.0.0.1.evil.test',
        release: true,
        academicDemo: true,
      ),
      isNull,
    );
  });

  test('debug builds are unchanged', () {
    expect(
      resolveApiBaseUrl('', release: false, academicDemo: false),
      'http://127.0.0.1:8000',
    );
    expect(resolveApiBaseUrl(lan, release: false, academicDemo: false), lan);
  });

  test(
    'the Auth Emulator: never in a normal release; loopback demo- projects only',
    () {
      const e = '127.0.0.1:9199';
      expect(
        resolveAuthEmulator(
          e,
          'demo-adhyay-instructor',
          release: true,
          academicDemo: false,
        ),
        isNull,
      );
      expect(
        resolveAuthEmulator(
          e,
          'demo-adhyay-instructor',
          release: true,
          academicDemo: true,
        ),
        (host: '127.0.0.1', port: 9199),
      );
      expect(
        resolveAuthEmulator(
          e,
          'adhyay-prod',
          release: true,
          academicDemo: true,
        ),
        isNull,
      );
      expect(
        resolveAuthEmulator(
          '10.0.2.2:9199',
          'demo-x',
          release: true,
          academicDemo: true,
        ),
        isNull,
      );
      expect(
        resolveAuthEmulator(
          '127.0.0.1:0',
          'demo-x',
          release: true,
          academicDemo: true,
        ),
        isNull,
      );
      expect(
        resolveAuthEmulator('', 'demo-x', release: true, academicDemo: true),
        isNull,
      );
      expect(
        resolveAuthEmulator(e, 'demo-x', release: false, academicDemo: false),
        isNotNull,
      );
    },
  );

  test('the switch is off unless the build asks for it', () {
    expect(academicDemoBuild, isFalse); // flutter test passes no ADHYAY_BUILD
  });
}
