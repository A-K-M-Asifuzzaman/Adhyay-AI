import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../config/build_profile.dart';
import '../content/content_repository.dart';
import '../content/offline_library.dart';
import '../photo/photo_questions.dart';
import '../settings/settings.dart';

/// `--dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9099` signs in against the local Firebase
/// Auth Emulator. Normal release builds ignore it, so an emulator identity can never reach
/// production. No production Firebase project is provisioned yet: without the emulator,
/// sign-in reports that it is not configured.
const _emulator = String.fromEnvironment('ADHYAY_AUTH_EMULATOR');
const _projectId = String.fromEnvironment(
  'ADHYAY_FIREBASE_PROJECT_ID',
  defaultValue: 'demo-adhyay-local',
);

/// The emulator address in use, or null. Only loopback hosts and `demo-` projects qualify,
/// matching the backend's own emulator rules. Release builds ignore it unless they are the
/// explicitly separate academic-demo build (see core/config/build_profile.dart).
final ({String host, int port})? authEmulator = resolveAuthEmulator(
  _emulator,
  _projectId,
  release: kReleaseMode,
  academicDemo: academicDemoBuild,
);

/// Not a credential. Firebase Installations aborts the app unless the key has the shape of
/// a Google API key (`A` + 38 word characters); the emulator ignores its value.
const emulatorApiKey = 'Aemulator-only-not-a-real-key-000000000';

@immutable
class AuthUser {
  const AuthUser({required this.uid, this.email});

  final String uid;
  final String? email;
}

/// Failure codes the sign-in screen explains. Firebase's own messages are never shown.
enum SignInError {
  credentials,
  emailInUse,
  weakPassword,
  invalidEmail,
  network,
  tooManyAttempts,
  other,
}

class SignInException implements Exception {
  const SignInException(this.error);
  final SignInError error;
}

/// An ID token together with the account it was issued for.
typedef IdToken = ({String uid, String token});

/// The signed-in learner and their ID tokens. Firebase is the only implementation; tests
/// substitute a fake.
abstract interface class AuthGateway {
  Stream<AuthUser?> userChanges();

  /// The account signed in right now (synchronous, so callers can re-check after awaits).
  String? get currentUid;

  /// A current ID token for the signed-in account, refreshed by the SDK when it is about
  /// to expire. The UID says whose token it is.
  Future<IdToken> idToken({bool forceRefresh = false});

  Future<void> signIn(String email, String password);
  Future<void> createAccount(String email, String password);

  /// Sends a password-reset link. Completes normally whether or not the account exists,
  /// so the screen never reveals which emails are registered.
  Future<void> sendPasswordReset(String email);

  Future<void> signOut();
}

class FirebaseAuthGateway implements AuthGateway {
  FirebaseAuthGateway(this._auth);

  final FirebaseAuth _auth;

  /// Starts Firebase for the emulator, or returns null when this build has no sign-in.
  /// Firebase keeps the session in the platform's own credential storage.
  static Future<FirebaseAuthGateway?> start() async {
    final emulator = authEmulator;
    if (emulator == null) return null;
    // The emulator needs no real project, key or app: these are placeholders it accepts.
    final app = await Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: emulatorApiKey,
        appId: defaultTargetPlatform == TargetPlatform.android
            ? '1:000000000000:android:0000000000000000'
            : '1:000000000000:ios:0000000000000000',
        messagingSenderId: '000000000000',
        projectId: _projectId,
      ),
    );
    final auth = FirebaseAuth.instanceFor(app: app);
    // FlutterFire maps loopback to 10.0.2.2 on Android. The academic-demo build keeps the
    // literal loopback host: it reaches the emulator through `adb reverse`, which is all its
    // network policy permits (cleartext to 127.0.0.1/localhost only), on emulators and phones.
    await auth.useAuthEmulator(
      emulator.host,
      emulator.port,
      automaticHostMapping: !academicDemoBuild,
    );
    return FirebaseAuthGateway(auth);
  }

  @override
  Stream<AuthUser?> userChanges() => _auth.authStateChanges().map(
    (u) => u == null ? null : AuthUser(uid: u.uid, email: u.email),
  );

  @override
  String? get currentUid => _auth.currentUser?.uid;

  @override
  Future<IdToken> idToken({bool forceRefresh = false}) async {
    final user = _auth.currentUser;
    if (user == null) throw const ApiException(ApiErrorCode.unauthenticated);
    try {
      // The token comes from this user object, so it belongs to this UID.
      final token = await user.getIdToken(forceRefresh);
      if (token == null) throw const ApiException(ApiErrorCode.unauthenticated);
      return (uid: user.uid, token: token);
    } on FirebaseAuthException catch (e) {
      throw e.code == 'network-request-failed'
          ? const ApiException(ApiErrorCode.network, retryable: true)
          : const ApiException(ApiErrorCode.unauthenticated);
    }
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on FirebaseAuthException catch (e) {
      throw SignInException(switch (e.code) {
        'invalid-credential' ||
        'wrong-password' ||
        'user-not-found' ||
        'user-disabled' => SignInError.credentials,
        'email-already-in-use' => SignInError.emailInUse,
        'weak-password' => SignInError.weakPassword,
        'invalid-email' => SignInError.invalidEmail,
        'network-request-failed' => SignInError.network,
        'too-many-requests' => SignInError.tooManyAttempts,
        _ => SignInError.other,
      });
    }
  }

  @override
  Future<void> signIn(String email, String password) => _guard(
    () => _auth.signInWithEmailAndPassword(email: email, password: password),
  );

  @override
  Future<void> createAccount(String email, String password) => _guard(
    () =>
        _auth.createUserWithEmailAndPassword(email: email, password: password),
  );

  @override
  Future<void> sendPasswordReset(String email) => _guard(() async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      // Same outcome as success: never confirm whether an account exists.
      if (e.code != 'user-not-found') rethrow;
    }
  });

  @override
  Future<void> signOut() => _auth.signOut();
}

/// Null when this build has no sign-in configured. Overridden in `main`.
final authGatewayProvider = Provider<AuthGateway?>((ref) => null);

final authUserProvider = StreamProvider<AuthUser?>((ref) {
  final gateway = ref.watch(authGatewayProvider);
  return gateway == null ? Stream.value(null) : gateway.userChanges();
});

/// Whose private state is in memory: the signed-in UID in API mode, `demo` for the bundled
/// offline demonstration, null when nobody is signed in. Every provider that holds a
/// learner's questions, sessions or reading place watches this, so changing account
/// discards the previous learner's state instead of showing it to the next one.
final sessionOwnerProvider = Provider<String?>((ref) {
  if (!ref.watch(usesApiProvider)) return 'demo';
  return ref.watch(authUserProvider).value?.uid;
});

/// Signs out and deletes everything saved for that learner on this device. In-memory state
/// (drafts, answers, sessions) is discarded by [sessionOwnerProvider] changing.
Future<void> signOutAndForget(WidgetRef ref) async {
  final uid = ref.read(authUserProvider).value?.uid;
  final prefs = ref.read(sharedPreferencesProvider);
  await forgetDownloads(ref.read(offlineLibraryProvider));
  await forgetPhotos(ref.read(photoStoreProvider));
  if (uid != null) {
    for (final key in prefs.getKeys().toList()) {
      if (key.startsWith('private.$uid.')) await prefs.remove(key);
    }
  }
  await ref.read(authGatewayProvider)?.signOut();
}
