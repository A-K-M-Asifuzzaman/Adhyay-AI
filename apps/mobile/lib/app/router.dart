import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/auth.dart';
import '../features/account/presentation/profile_screen.dart';
import '../features/account/presentation/sign_in_screen.dart';
import '../features/curriculum/presentation/choose_book_screen.dart';
import '../features/curriculum/presentation/learn_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/practice/presentation/attempt_screen.dart';
import '../features/practice/presentation/practice_screen.dart';
import '../features/practice/presentation/progress_screen.dart';
import '../features/practice/presentation/result_screen.dart';
import '../features/reader/presentation/reader_screen.dart';
import '../features/reader/presentation/source_page_screen.dart';
import '../features/tutor/presentation/photo_question_screen.dart';
import '../features/tutor/presentation/teacher_screen.dart';
import 'shell.dart';

abstract final class Routes {
  static const home = '/home';
  static const learn = '/learn';
  static const teacher = '/teacher';
  static const practice = '/practice';
  static const profile = '/profile';
  static const signIn = '/sign-in';

  /// Choose class, medium and subject (API mode).
  static const choose = '/learn/choose';

  static String section(String chapterId, String sectionId) =>
      '$learn/chapter/${Uri.encodeComponent(chapterId)}/section/${Uri.encodeComponent(sectionId)}';

  /// An original page opened from the library or reader (no cited span).
  static String page(String pageId) =>
      '$learn/page/${Uri.encodeComponent(pageId)}';

  /// The original page behind one citation, opened over the teacher's answer.
  static String citation(String citationId) =>
      '$teacher/source/${Uri.encodeComponent(citationId)}';

  static String attempt(String assessmentId, String attemptId) =>
      '$practice/set/${Uri.encodeComponent(assessmentId)}/attempt/${Uri.encodeComponent(attemptId)}';

  static String practiceResult(String assessmentId, String attemptId) =>
      '$practice/set/${Uri.encodeComponent(assessmentId)}/result/${Uri.encodeComponent(attemptId)}';

  static const progress = '$practice/progress';

  /// Photograph a question; kept on the device only.
  static const photo = '$teacher/photo';

  /// The page a practice question's explanation cites.
  static String practiceSource(String citationId) =>
      '$practice/source/${Uri.encodeComponent(citationId)}';
}

/// Four primary destinations keep their own stacks (indexed stack). The reader and source
/// pages are pushed inside their tab, so switching tabs and coming back restores them.
/// Profile is a pushed route reached from the profile button; `/profile` still deep-links.
/// With the backend, nothing but sign-in is reachable until a learner is signed in; leaving
/// the shell on sign-out also disposes every tab's screens.
final routerProvider = Provider<GoRouter>((ref) {
  final signedIn = ValueNotifier<bool>(ref.read(sessionOwnerProvider) != null);
  ref.listen(
    sessionOwnerProvider,
    (_, owner) => signedIn.value = owner != null,
  );
  final router = GoRouter(
    initialLocation: Routes.home,
    refreshListenable: signedIn,
    redirect: (context, state) {
      final atSignIn = state.matchedLocation == Routes.signIn;
      if (!signedIn.value) return atSignIn ? null : Routes.signIn;
      return atSignIn ? Routes.home : null;
    },
    routes: [
      GoRoute(path: Routes.signIn, builder: (_, _) => const SignInScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: Routes.home, builder: (_, _) => const HomeScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.learn,
                builder: (_, _) => const LearnScreen(),
                routes: [
                  GoRoute(
                    path: 'choose',
                    builder: (_, _) => const ChooseBookScreen(),
                  ),
                  GoRoute(
                    path: 'chapter/:chapterId/section/:sectionId',
                    // Keyed by section: a new section is a new reader with its own scroll
                    // position, not the previous one's state reused.
                    builder: (_, state) => ReaderScreen(
                      key: ValueKey(state.matchedLocation),
                      chapterId: state.pathParameters['chapterId']!,
                      sectionId: state.pathParameters['sectionId']!,
                    ),
                  ),
                  GoRoute(
                    path: 'page/:pageId',
                    builder: (_, state) =>
                        SourcePageScreen.page(state.pathParameters['pageId']!),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.teacher,
                builder: (_, _) => const TeacherScreen(),
                routes: [
                  GoRoute(
                    path: 'source/:citationId',
                    builder: (_, state) => SourcePageScreen.citation(
                      state.pathParameters['citationId']!,
                    ),
                  ),
                  GoRoute(
                    path: 'photo',
                    builder: (_, _) => const PhotoQuestionScreen(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.practice,
                builder: (_, _) => const PracticeScreen(),
                routes: [
                  GoRoute(
                    path: 'set/:assessmentId/attempt/:attemptId',
                    builder: (_, state) => AttemptScreen(
                      assessmentId: state.pathParameters['assessmentId']!,
                      attemptId: state.pathParameters['attemptId']!,
                    ),
                  ),
                  GoRoute(
                    path: 'set/:assessmentId/result/:attemptId',
                    builder: (_, state) => ResultScreen(
                      assessmentId: state.pathParameters['assessmentId']!,
                      attemptId: state.pathParameters['attemptId']!,
                    ),
                  ),
                  GoRoute(
                    path: 'progress',
                    builder: (_, _) => const ProgressScreen(),
                  ),
                  GoRoute(
                    path: 'source/:citationId',
                    builder: (_, state) => SourcePageScreen.citation(
                      state.pathParameters['citationId']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      GoRoute(path: Routes.profile, builder: (_, _) => const ProfileScreen()),
    ],
    // Unknown deep links land on Home rather than an error page.
    onException: (context, state, router) => router.go(Routes.home),
  );
  ref.onDispose(() {
    router.dispose();
    signedIn.dispose();
  });
  return router;
});
