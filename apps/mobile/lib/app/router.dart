import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/auth.dart';
import '../core/navigation/routes.dart';
import '../design/aurora/aurora_motion.dart';
import '../design/aurora/aurora_v3_motion.dart';
import '../features/account/presentation/onboarding_screen.dart';
import '../features/account/presentation/profile_screen.dart';
import '../features/account/presentation/sign_in_screen.dart';
import '../features/curriculum/presentation/choose_book_screen.dart';
import '../features/curriculum/presentation/learn_screen.dart';
import '../features/curriculum/presentation/official_books_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/practice/presentation/attempt_screen.dart';
import '../features/practice/presentation/connect_screen.dart';
import '../features/practice/presentation/practice_screen.dart';
import '../features/practice/presentation/progress_screen.dart';
import '../features/practice/presentation/result_screen.dart';
import '../features/practice/presentation/study_screens.dart';
import '../features/reader/presentation/reader_screen.dart';
import '../features/reader/presentation/source_page_screen.dart';
import '../features/tutor/presentation/math_solver_screen.dart';
import '../features/tutor/presentation/photo_question_screen.dart';
import '../features/tutor/presentation/teacher_screen.dart';
import 'shell.dart';

export '../core/navigation/routes.dart';

/// Smooth Aurora 3.0 fade + subtle vertical settle for pushed routes.
/// Collapses instantaneously to a plain frame under reduced motion or lightweight mode.
Page<void> _auroraPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: AuroraV3Motion.standard,
    reverseTransitionDuration: AuroraV3Motion.fast,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (!auroraMotionActive(context)) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: AuroraV3Motion.easeOut,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.025),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Five primary destinations keep their own independent navigation stacks inside an
/// Aurora 3.0 stateful shell: Home, Learn, AI Teacher (central featured), Practice, Profile.
/// Switching tabs preserves scroll positions, open lessons, and drafts. With the backend,
/// nothing but sign-in is reachable until a learner is signed in; leaving the shell on
/// sign-out disposes every tab's screens cleanly.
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
      StatefulShellRoute(
        // This root page can contain any authenticated branch during sign-out.
        pageBuilder: (_, state, shell) => NoTransitionPage<void>(
          key: state.pageKey,
          child: AppShell(shell: shell),
        ),
        navigatorContainerBuilder: (context, navigationShell, children) =>
            AuroraBranchDeck(
              currentIndex: navigationShell.currentIndex,
              children: children,
            ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.home,
                pageBuilder: (_, state) => NoTransitionPage<void>(
                  key: state.pageKey,
                  child: const HomeScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.learn,
                pageBuilder: (_, state) => NoTransitionPage<void>(
                  key: state.pageKey,
                  child: const LearnScreen(),
                ),
                routes: [
                  GoRoute(
                    path: 'choose',
                    pageBuilder: (_, state) =>
                        _auroraPage(state, const ChooseBookScreen()),
                  ),
                  GoRoute(
                    path: 'official',
                    pageBuilder: (_, state) =>
                        _auroraPage(state, const OfficialBooksScreen()),
                  ),
                  GoRoute(
                    path: 'chapter/:chapterId/section/:sectionId',
                    // Keyed by section: a new section is a new reader with its own scroll
                    // position, not the previous one's state reused. Instant transition
                    // preserves rights/revocation immediacy.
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
                pageBuilder: (_, state) => NoTransitionPage<void>(
                  key: state.pageKey,
                  child: const TeacherScreen(),
                ),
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
                    pageBuilder: (_, state) =>
                        _auroraPage(state, const PhotoQuestionScreen()),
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
                  GoRoute(
                    path: 'books',
                    pageBuilder: (_, state) =>
                        _auroraPage(state, const ChooseBookScreen()),
                  ),
                  GoRoute(
                    path: 'math',
                    pageBuilder: (_, state) => _auroraPage(
                      state,
                      MathSolverScreen(initial: state.extra as String?),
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
                pageBuilder: (_, state) => NoTransitionPage<void>(
                  key: state.pageKey,
                  child: const PracticeScreen(),
                ),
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
                    pageBuilder: (_, state) =>
                        _auroraPage(state, const ProgressScreen()),
                  ),
                  GoRoute(
                    path: 'insights',
                    pageBuilder: (_, state) =>
                        _auroraPage(state, const InsightsScreen()),
                  ),
                  GoRoute(
                    path: 'plan',
                    pageBuilder: (_, state) =>
                        _auroraPage(state, const PlanScreen()),
                  ),
                  GoRoute(
                    path: 'cards',
                    pageBuilder: (_, state) =>
                        _auroraPage(state, const CardsScreen()),
                  ),
                  GoRoute(
                    path: 'connect',
                    pageBuilder: (_, state) =>
                        _auroraPage(state, const ConnectScreen()),
                  ),
                  GoRoute(
                    path: 'notes',
                    pageBuilder: (_, state) =>
                        _auroraPage(state, const NotesScreen()),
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
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.profile,
                pageBuilder: (_, state) => NoTransitionPage<void>(
                  key: state.pageKey,
                  child: const ProfileScreen(),
                ),
                routes: [
                  GoRoute(
                    path: 'onboarding',
                    pageBuilder: (_, state) =>
                        _auroraPage(state, const StudentOnboardingScreen()),
                  ),
                ],
              ),
            ],
          ),
        ],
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
