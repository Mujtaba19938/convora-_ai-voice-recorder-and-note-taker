import 'package:convora/features/home/app_shell.dart';
import 'package:convora/features/library/recording_detail_screen.dart';
import 'package:convora/features/recording/recording_screen.dart';
import 'package:convora/theme/app_theme.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

GoRouter buildRouter() => GoRouter(
  routes: [
    GoRoute(path: '/', builder: (_, _) => const AppShell()),
    GoRoute(
      path: '/record',
      pageBuilder: (_, state) => CustomTransitionPage<void>(
        key: state.pageKey,
        child: const RecordingScreen(),
        transitionsBuilder: (context, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    ),
    GoRoute(
      path: '/recording/:id',
      builder: (_, state) =>
          RecordingDetailScreen(id: state.pathParameters['id']!),
    ),
  ],
);

class ConvoraApp extends StatefulWidget {
  const new({super.key});

  @override
  State<ConvoraApp> createState() => _ConvoraAppState();
}

class _ConvoraAppState extends State<ConvoraApp> {
  late final GoRouter _router = buildRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Convora',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      routerConfig: _router,
    );
  }
}
