import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/auth.dart';
import '../core/navigation/routes.dart';
import '../features/account/presentation/profile_screen.dart';
import '../features/account/presentation/sign_in_screen.dart';
import '../features/curriculum/presentation/choose_book_screen.dart';
import '../features/curriculum/presentation/learn_screen.dart';
import '../features/curriculum/presentation/official_books_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/practice/presentation/attempt_screen.dart';
import '../features/practice/presentation/practice_screen.dart';
import '../features/practice/presentation/progress_screen.dart';
import '../features/practice/presentation/result_screen.dart';
import '../features/reader/presentation/reader_screen.dart';
import '../features/practice/presentation/connect_screen.dart';
import '../features/practice/presentation/study_screens.dart';
import '../features/reader/presentation/source_page_screen.dart';
import '../features/tutor/presentation/math_solver_screen.dart';
import '../features/tutor/presentation/photo_question_screen.dart';
import '../features/tutor/presentation/teacher_screen.dart';
import 'shell.dart';

export '../core/navigation/routes.dart';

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
      GoRoute(
        path: Routes.signIn,
        pageBuilder: (_, state) => NoTransitionPage<void>(
          key: state.pageKey,
          child: const SignInScreen(),
        ),
      ),
      StatefulShellRoute.indexedStack(
        // This root page can contain any authenticated branch during sign-out.
        pageBuilder: (_, state, shell) => NoTransitionPage<void>(
          key: state.pageKey,
          child: AppShell(shell: shell),
        ),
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
                    path: 'official',
                    builder: (_, _) => const OfficialBooksScreen(),
                  ),
                  GoRoute(
                    path: 'chapter/:chapterId/section/:sectionId',
                    // Keyed by section: a new section is a new reader with its own scroll
                    // position, not the previous one's state reused.
                    pageBuilder: (_, state) => NoTransitionPage<void>(
                      key: state.pageKey,
                      child: ReaderScreen(
                        key: ValueKey(state.matchedLocation),
                        chapterId: state.pathParameters['chapterId']!,
                        sectionId: state.pathParameters['sectionId']!,
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'page/:pageId',
                    pageBuilder: (_, state) => NoTransitionPage<void>(
                      key: state.pageKey,
                      child: SourcePageScreen.page(
                        state.pathParameters['pageId']!,
                      ),
                    ),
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
                    pageBuilder: (_, state) => NoTransitionPage<void>(
                      key: state.pageKey,
                      child: SourcePageScreen.citation(
                        state.pathParameters['citationId']!,
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'photo',
                    pageBuilder: (_, state) => NoTransitionPage<void>(
                      key: state.pageKey,
                      child: const PhotoQuestionScreen(),
                    ),
                  ),
                  GoRoute(
                    path: 'math',
                    pageBuilder: (_, state) => NoTransitionPage<void>(
                      key: state.pageKey,
                      child: MathSolverScreen(initial: state.extra as String?),
                    ),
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
                    pageBuilder: (_, state) => NoTransitionPage<void>(
                      key: state.pageKey,
                      child: AttemptScreen(
                        assessmentId: state.pathParameters['assessmentId']!,
                        attemptId: state.pathParameters['attemptId']!,
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'set/:assessmentId/result/:attemptId',
                    pageBuilder: (_, state) => NoTransitionPage<void>(
                      key: state.pageKey,
                      child: ResultScreen(
                        assessmentId: state.pathParameters['assessmentId']!,
                        attemptId: state.pathParameters['attemptId']!,
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'progress',
                    pageBuilder: (_, state) => NoTransitionPage<void>(
                      key: state.pageKey,
                      child: const ProgressScreen(),
                    ),
                  ),
                  GoRoute(
                    path: 'insights',
                    pageBuilder: (_, state) => NoTransitionPage<void>(
                      key: state.pageKey,
                      child: const InsightsScreen(),
                    ),
                  ),
                  GoRoute(
                    path: 'plan',
                    pageBuilder: (_, state) => NoTransitionPage<void>(
                      key: state.pageKey,
                      child: const PlanScreen(),
                    ),
                  ),
                  GoRoute(
                    path: 'cards',
                    pageBuilder: (_, state) => NoTransitionPage<void>(
                      key: state.pageKey,
                      child: const CardsScreen(),
                    ),
                  ),
                  GoRoute(
                    path: 'connect',
                    pageBuilder: (_, state) => NoTransitionPage<void>(
                      key: state.pageKey,
                      child: const ConnectScreen(),
                    ),
                  ),
                  GoRoute(
                    path: 'notes',
                    pageBuilder: (_, state) => NoTransitionPage<void>(
                      key: state.pageKey,
                      child: const NotesScreen(),
                    ),
                  ),
                  GoRoute(
                    path: 'source/:citationId',
                    pageBuilder: (_, state) => NoTransitionPage<void>(
                      key: state.pageKey,
                      child: SourcePageScreen.citation(
                        state.pathParameters['citationId']!,
                        practice: true,
                        practiceAttemptId: state.uri.queryParameters['attempt'],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: Routes.profile,
        pageBuilder: (_, state) => NoTransitionPage<void>(
          key: state.pageKey,
          child: const ProfileScreen(),
        ),
      ),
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
