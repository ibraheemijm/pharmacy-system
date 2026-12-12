import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../home/home_shell.dart';
import 'login_screen.dart';
import 'setup_screen.dart';

/// Decides what to show: home (signed in), owner setup (first run) or login.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(sessionProvider) != null) return const HomeShell();
    return ref.watch(needsSetupProvider).when(
          loading: () =>
              const Scaffold(body: Center(child: Text('جارٍ التحميل...'))),
          error: (e, _) => Scaffold(body: Center(child: Text('خطأ: $e'))),
          data: (needsSetup) =>
              needsSetup ? const SetupScreen() : const LoginScreen(),
        );
  }
}
