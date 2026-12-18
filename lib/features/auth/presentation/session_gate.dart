import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../home/presentation/student_home_screen.dart';
import '../../teacher/presentation/teacher_home_screen.dart';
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
        Student() => const StudentHomeScreen(),
        Teacher() => const TeacherHomeScreen(),
      },
    );
  }
}
