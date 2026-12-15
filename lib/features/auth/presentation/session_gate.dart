import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../home/presentation/home_screen.dart';
import '../auth_providers.dart';
import '../domain/app_user.dart';
import 'student_login_screen.dart';

/// Decide qué pantalla mostrar según la sesión: login, menú del estudiante
/// o panel del profesor (RF-01).
class SessionGate extends ConsumerWidget {
  /// Crea la pantalla.
  const SessionGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    return session.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(
        body: Center(child: Text('Could not restore the session: $error')),
      ),
      data: (user) => switch (user) {
        null => const StudentLoginScreen(),
        Student() => const _StudentShell(),
        Teacher(:final displayName) => _TeacherPanelPlaceholder(
          displayName: displayName,
        ),
      },
    );
  }
}

/// Menú del estudiante (la home actual), con un acceso para cambiar de
/// usuario (RNF-05).
class _StudentShell extends ConsumerWidget {
  const _StudentShell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        actions: [
          TextButton(
            onPressed: () => ref.read(sessionProvider.notifier).signOut(),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: const Text(
              'Not you? Switch user',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: const HomeScreen(),
    );
  }
}

/// Panel del profesor: todavía no existe, solo confirma la sesión (RF-01).
class _TeacherPanelPlaceholder extends ConsumerWidget {
  const _TeacherPanelPlaceholder({required this.displayName});

  final String displayName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Teacher panel')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Welcome, $displayName.'),
            const SizedBox(height: 8),
            const Text('The teacher panel is not built yet.'),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => ref.read(sessionProvider.notifier).signOut(),
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              child: const Text('Sign out'),
            ),
          ],
        ),
      ),
    );
  }
}
