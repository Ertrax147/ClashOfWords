import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../core/widgets/app_panel.dart';
import '../../../core/widgets/gradient_button.dart';
import '../auth_providers.dart';
import 'teacher_login_screen.dart';

/// Login del estudiante: solo con un nombre de usuario, sin datos
/// personales, recordado en la tablet (RF-01, RNF-05).
///
/// El selector "Student / Teacher" lleva al login del profesor, que sigue
/// siendo la misma pantalla de antes.
class StudentLoginScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla.
  const StudentLoginScreen({super.key});

  @override
  ConsumerState<StudentLoginScreen> createState() => _StudentLoginScreenState();
}

class _StudentLoginScreenState extends ConsumerState<StudentLoginScreen> {
  final _usernameController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_usernameController.text.trim().isEmpty) return;
    setState(() => _submitting = true);
    // SessionGate reemplaza esta pantalla cuando la sesión queda abierta,
    // así que no hace falta navegar ni comprobar `mounted` después.
    await ref
        .read(sessionProvider.notifier)
        .signInStudent(_usernameController.text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final card = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: AppPanel(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Welcome back',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Choose your role to continue',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.lavender,
              ),
            ),
            const SizedBox(height: 16),
            RoleSelector(
              teacherSelected: false,
              onTeacher: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const TeacherLoginScreen(),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Enter the username your teacher gave you.',
              style: TextStyle(color: AppColors.lavender),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _usernameController,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Username',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 20),
            GradientButton(
              onPressed: _submitting ? null : _submit,
              child: const Text('Sign In'),
            ),
          ],
        ),
      ),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AppBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 720;
              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: wide
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const SizedBox(
                              width: 260,
                              child: AppLogo(size: 120),
                            ),
                            const SizedBox(width: 32),
                            Flexible(child: card),
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const AppLogo(size: 72),
                            const SizedBox(height: 24),
                            card,
                          ],
                        ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Selector en píldora "Student / Teacher" del login.
///
/// "Student" es la pantalla actual; "Teacher" lleva a [onTeacher] (o, desde
/// el login del profesor, "Student" lleva a [onStudent]).
class RoleSelector extends StatelessWidget {
  /// Crea el selector.
  const RoleSelector({
    super.key,
    required this.teacherSelected,
    this.onTeacher,
    this.onStudent,
  });

  /// Si "Teacher" es la opción marcada.
  final bool teacherSelected;

  /// Se toca "Teacher".
  final VoidCallback? onTeacher;

  /// Se toca "Student".
  final VoidCallback? onStudent;

  @override
  Widget build(BuildContext context) {
    Widget segment(
      String label,
      IconData icon,
      bool selected,
      VoidCallback? tap,
    ) {
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: selected ? null : tap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: selected
                    ? const LinearGradient(
                        colors: [AppColors.accent, AppColors.magenta],
                      )
                    : null,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 20, color: AppColors.textPrimary),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: const TextStyle(
                      fontFamily: 'Fredoka',
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.input,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          segment(
            'Student',
            Icons.school_outlined,
            !teacherSelected,
            onStudent,
          ),
          segment('Teacher', Icons.badge_outlined, teacherSelected, onTeacher),
        ],
      ),
    );
  }
}
