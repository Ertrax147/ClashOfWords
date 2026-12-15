import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../core/widgets/app_panel.dart';
import '../../../core/widgets/gradient_button.dart';
import '../auth_providers.dart';
import 'role_selector.dart';
import 'teacher_login_form.dart';

/// Login del estudiante: solo con un nombre de usuario, sin datos
/// personales, recordado en la tablet (RF-01, RNF-05).
///
/// Las pestañas "Student / Teacher" cambian el formulario dentro de la misma
/// tarjeta, sin cambiar de pantalla.
class StudentLoginScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla.
  const StudentLoginScreen({super.key});

  @override
  ConsumerState<StudentLoginScreen> createState() => _StudentLoginScreenState();
}

class _StudentLoginScreenState extends ConsumerState<StudentLoginScreen> {
  final _usernameController = TextEditingController();
  bool _submitting = false;
  LoginRole _role = LoginRole.student;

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

  Widget _studentForm() {
    return Column(
      key: const ValueKey('student-form'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
    );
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
              role: _role,
              onChanged: (role) => setState(() => _role = role),
            ),
            const SizedBox(height: 16),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeInOut,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topCenter,
                  children: [...previous, ?current],
                ),
                child: _role == LoginRole.student
                    ? _studentForm()
                    : const TeacherLoginForm(key: ValueKey('teacher-form')),
              ),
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
