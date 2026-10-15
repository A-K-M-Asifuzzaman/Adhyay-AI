import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/account/presentation/profile_screen.dart';
import '../features/curriculum/presentation/learn_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/practice/presentation/practice_screen.dart';
import '../features/tutor/presentation/teacher_screen.dart';
import 'shell.dart';

abstract final class Routes {
  static const home = '/home';
  static const learn = '/learn';
  static const teacher = '/teacher';
  static const practice = '/practice';
  static const profile = '/profile';
}

/// Each tab keeps its own navigation stack and scroll position (indexed stack).
/// Deep links (`adhyay://app/learn`, …) resolve through the same routes.
final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: Routes.home,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          for (final (path, screen) in [
            (Routes.home, const HomeScreen()),
            (Routes.learn, const LearnScreen()),
            (Routes.teacher, const TeacherScreen()),
            (Routes.practice, const PracticeScreen()),
            (Routes.profile, const ProfileScreen()),
          ])
            StatefulShellBranch(
              routes: [
                GoRoute(path: path, builder: (context, state) => screen),
              ],
            ),
        ],
      ),
    ],
    // Unknown deep links land on Home rather than an error page.
    onException: (context, state, router) => router.go(Routes.home),
  );
  ref.onDispose(router.dispose);
  return router;
});
