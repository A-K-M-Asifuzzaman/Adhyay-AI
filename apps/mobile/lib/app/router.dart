import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/account/presentation/profile_screen.dart';
import '../features/curriculum/presentation/learn_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/practice/presentation/practice_screen.dart';
import '../features/reader/presentation/reader_screen.dart';
import '../features/reader/presentation/source_page_screen.dart';
import '../features/tutor/presentation/teacher_screen.dart';
import 'shell.dart';

abstract final class Routes {
  static const home = '/home';
  static const learn = '/learn';
  static const teacher = '/teacher';
  static const practice = '/practice';
  static const profile = '/profile';

  static String section(String chapterId, String sectionId) =>
      '$learn/chapter/${Uri.encodeComponent(chapterId)}/section/${Uri.encodeComponent(sectionId)}';

  /// An original page opened from the library or reader (no cited span).
  static String page(String pageId) =>
      '$learn/page/${Uri.encodeComponent(pageId)}';

  /// The original page behind one citation, opened over the teacher's answer.
  static String citation(String citationId) =>
      '$teacher/source/${Uri.encodeComponent(citationId)}';
}

/// Four primary destinations keep their own stacks (indexed stack). The reader and source
/// pages are pushed inside their tab, so switching tabs and coming back restores them.
/// Profile is a pushed route reached from the profile button; `/profile` still deep-links.
final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: Routes.home,
    routes: [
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
                    path: 'chapter/:chapterId/section/:sectionId',
                    builder: (_, state) => ReaderScreen(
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
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.practice,
                builder: (_, _) => const PracticeScreen(),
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
  ref.onDispose(router.dispose);
  return router;
});
