import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/widgets/gradient_button.dart';
import '../auth_providers.dart';
import '../domain/auth_repository.dart';

/// Formulario de login del profesor: credenciales y, después, un código de
/// seguridad (RF-01). Va dentro de la tarjeta del login, bajo la pestaña
/// "Teacher".
class TeacherLoginForm extends ConsumerStatefulWidget {
  /// Crea el formulario.
  const TeacherLoginForm({super.key, this.emailFocusNode});

  /// Foco del campo de email, para que la pantalla lo pida al abrir la
  /// pestaña (el formulario queda montado aunque no se vea).
  final FocusNode? emailFocusNode;

  @override
  ConsumerState<TeacherLoginForm> createState() => _TeacherLoginFormState();
}

class _TeacherLoginFormState extends ConsumerState<TeacherLoginForm> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _codeController = TextEditingController();

  /// Desafío pendiente una vez que las credenciales calzan; `null` mientras
  /// se pide el primer paso.
  TeacherChallenge? _challenge;
  String? _error;
  bool _submitting = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submitCredentials() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final challenge = await ref
          .read(sessionProvider.notifier)
          .signInTeacher(_emailController.text, _passwordController.text);
      if (mounted) setState(() => _challenge = challenge);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = explainAuthError(e.code));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _submitCode() async {
    final challenge = _challenge;
    if (challenge == null) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      // SessionGate reemplaza esta pantalla cuando la sesión queda abierta.
      await ref
          .read(sessionProvider.notifier)
          .verifyTeacherCode(challenge, _codeController.text);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = explainAuthError(e.code));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _challenge == null
          ? _credentialsForm()
          : _codeForm(_challenge!),
    );
  }

  List<Widget> _credentialsForm() => [
    TextField(
      controller: _emailController,
      focusNode: widget.emailFocusNode,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.username],
      decoration: const InputDecoration(
        labelText: 'Email',
        prefixIcon: Icon(Icons.mail_outline),
      ),
    ),
    const SizedBox(height: AppSpacing.md),
    TextField(
      controller: _passwordController,
      obscureText: true,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submitCredentials(),
      autofillHints: const [AutofillHints.password],
      decoration: const InputDecoration(
        labelText: 'Password',
        prefixIcon: Icon(Icons.lock_outline),
      ),
    ),
    const SizedBox(height: AppSpacing.lg),
    ..._errorText(),
    GradientButton(
      onPressed: _submitting ? null : _submitCredentials,
      child: const Text('Sign In'),
    ),
  ];

  List<Widget> _codeForm(TeacherChallenge challenge) => [
    Text(
      'Welcome, ${challenge.displayName}. Enter your security code.',
      style: Theme.of(
        context,
      ).textTheme.bodyMedium?.copyWith(color: AppColors.lavender),
    ),
    const SizedBox(height: AppSpacing.md),
    TextField(
      controller: _codeController,
      autofocus: true,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submitCode(),
      decoration: const InputDecoration(
        labelText: 'Security code',
        prefixIcon: Icon(Icons.pin_outlined),
      ),
    ),
    const SizedBox(height: AppSpacing.lg),
    ..._errorText(),
    GradientButton(
      onPressed: _submitting ? null : _submitCode,
      child: const Text('Verify'),
    ),
  ];

  List<Widget> _errorText() {
    final error = _error;
    if (error == null) return const [];
    return [
      Semantics(
        liveRegion: true,
        child: Text(
          error,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppColors.error),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
    ];
  }
}
