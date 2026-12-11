/// Which kind of build this is (Phase E-03). One compile-time switch, also read by Gradle:
///
///   --dart-define=ADHYAY_BUILD=academic-demo
///
/// An academic-demo build is a signed release APK for instructor assessment. It may reach a
/// demo backend over plain HTTP on the device's own loopback (127.0.0.1 / localhost, tunnelled
/// with `adb reverse`) and sign in with the Firebase Auth Emulator for `demo-` projects only.
/// Every other build, including the normal release, keeps HTTPS-only and never uses the
/// emulator. Gradle gives the academic-demo build its own application ID, label and a
/// network policy that permits cleartext to loopback only.
library;

const buildProfile = String.fromEnvironment('ADHYAY_BUILD');
const academicDemoBuild = buildProfile == 'academic-demo';

const _loopback = {'127.0.0.1', 'localhost'};

/// The API origin a build may use, or null (the app then runs on its bundled book).
String? resolveApiBaseUrl(
  String configured, {
  required bool release,
  required bool academicDemo,
}) {
  if (configured.isEmpty) return release ? null : 'http://127.0.0.1:8000';
  if (!release) return configured;
  final uri = Uri.tryParse(configured);
  if (uri == null) return null;
  if (uri.scheme == 'https') return configured;
  final loopbackHttp = uri.scheme == 'http' && _loopback.contains(uri.host);
  return academicDemo && loopbackHttp ? configured : null;
}

/// The Auth Emulator a build may use, or null. Loopback hosts and `demo-` projects only,
/// matching the backend's own emulator rules; release builds only when academic-demo.
({String host, int port})? resolveAuthEmulator(
  String configured,
  String projectId, {
  required bool release,
  required bool academicDemo,
}) {
  if ((release && !academicDemo) || !projectId.startsWith('demo-')) return null;
  final parts = configured.split(':');
  final port = parts.length == 2 ? int.tryParse(parts[1]) : null;
  if (port == null ||
      port < 1 ||
      port > 65535 ||
      !_loopback.contains(parts[0])) {
    return null;
  }
  return (host: parts[0], port: port);
}
