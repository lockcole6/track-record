import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/local_storage.dart';
import 'screens/welcome/welcome_screen.dart';
import 'screens/auth/auth_screen.dart';
import 'screens/home/home_screen.dart';
import 'screens/record/record_list_screen.dart';
import 'screens/record/record_form_screen.dart';
import 'screens/profile/profile_screen.dart';
import 'screens/import/import_screen.dart';
import 'screens/csv_import/csv_import_screen.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();
final _shellNavigatorKey = GlobalKey<NavigatorState>();

bool _isSupabaseLoggedIn() {
  try {
    return Supabase.instance.client.auth.currentSession != null;
  } catch (_) {
    return false;
  }
}

final appRouter = GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: '/welcome',
  redirect: (context, state) {
    final mode = AppStorage.mode;
    final loc = state.matchedLocation;

    // モード未選択 → ウェルカム画面へ
    if (mode == null) {
      return loc == '/welcome' ? null : '/welcome';
    }

    // ローカルモード → 認証不要
    if (mode == 'local') {
      if (loc == '/welcome' || loc == '/auth') return '/home';
      return null;
    }

    // Supabaseモード
    final isLoggedIn = _isSupabaseLoggedIn();
    if (loc == '/welcome') return isLoggedIn ? '/home' : '/auth';
    if (!isLoggedIn && loc != '/auth') return '/auth';
    if (isLoggedIn && loc == '/auth') return '/home';
    return null;
  },
  routes: [
    GoRoute(
      path: '/welcome',
      builder: (_, __) => const WelcomeScreen(),
    ),
    GoRoute(
      path: '/auth',
      builder: (_, __) => const AuthScreen(),
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/migrate',
      builder: (_, __) => const AuthScreen(migrate: true),
    ),
    ShellRoute(
      navigatorKey: _shellNavigatorKey,
      builder: (context, state, child) => MainShell(child: child),
      routes: [
        GoRoute(path: '/home', builder: (_, __) => const HomeScreen()),
        GoRoute(path: '/records', builder: (_, __) => const RecordListScreen()),
        GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
      ],
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/import',
      builder: (_, __) => const ImportScreen(),
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/csv-import',
      builder: (_, __) => const CsvImportScreen(),
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/record/new',
      builder: (_, __) => const RecordFormScreen(),
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/record/edit/:id',
      builder: (_, state) =>
          RecordFormScreen(recordId: state.pathParameters['id']),
    ),
  ],
);

class MainShell extends StatelessWidget {
  final Widget child;
  const MainShell({super.key, required this.child});

  int _currentIndex(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    if (location.startsWith('/records')) return 1;
    if (location.startsWith('/profile')) return 2;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: child,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex(context),
        onTap: (index) {
          switch (index) {
            case 0:
              context.go('/home');
            case 1:
              context.go('/records');
            case 2:
              context.go('/profile');
          }
        },
        items: const [
          BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home),
              label: 'ホーム'),
          BottomNavigationBarItem(
              icon: Icon(Icons.timer_outlined),
              activeIcon: Icon(Icons.timer),
              label: '記録'),
          BottomNavigationBarItem(
              icon: Icon(Icons.settings_outlined),
              activeIcon: Icon(Icons.settings),
              label: '設定'),
        ],
      ),
    );
  }
}
