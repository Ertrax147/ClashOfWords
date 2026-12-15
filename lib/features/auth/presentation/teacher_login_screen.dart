import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth_providers.dart';
import '../domain/auth_repository.dart';

/// Login del profesor: credenciales y, después, un código de seguridad
/// (RF-01).
class TeacherLoginScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla.
  const TeacherLoginScreen({super.key});

  @override
  ConsumerState<TeacherLoginScreen> createState() =>
      _TeacherLoginScreenState();
}

class _TeacherLoginScreenState extends ConsumerState<TeacherLoginScreen> {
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
      // SessionGate reemplaza esta pantalla cuando la sesión queda abierta;
      // solo cerramos este paso intermedio, que seguiría encima.
      await ref
          .read(sessionProvider.notifier)
          .verifyTeacherCode(challenge, _codeController.text);
      if (mounted) Navigator.of(context).pop();
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = explainAuthError(e.code));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Teacher Login')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: _challenge == null
                    ? _credentialsForm()
                    : _codeForm(_challenge!),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _credentialsForm() => [
    TextField(
      controller: _emailController,
      autofocus: true,
      keyboardType: TextInputType.emailAddress,
      decoration: const InputDecoration(
        labelText: 'Email',
        border: OutlineInputBorder(),
      ),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: _passwordController,
      obscureText: true,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submitCredentials(),
      decoration: const InputDecoration(
        labelText: 'Password',
        border: OutlineInputBorder(),
      ),
    ),
    const SizedBox(height: 16),
    ..._errorText(),
    FilledButton(
      onPressed: _submitting ? null : _submitCredentials,
      style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
      child: const Text('Sign in'),
    ),
  ];

  List<Widget> _codeForm(TeacherChallenge challenge) => [
    Text('Welcome, ${challenge.displayName}. Enter your security code.'),
    const SizedBox(height: 12),
    TextField(
      controller: _codeController,
      autofocus: true,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submitCode(),
      decoration: const InputDecoration(
        labelText: 'Security code',
        border: OutlineInputBorder(),
      ),
    ),
    const SizedBox(height: 16),
    ..._errorText(),
    FilledButton(
      onPressed: _submitting ? null : _submitCode,
      style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
      child: const Text('Verify'),
    ),
  ];

  List<Widget> _errorText() {
    final error = _error;
    if (error == null) return const [];
    return [
      Text(error, style: const TextStyle(color: Colors.redAccent)),
      const SizedBox(height: 12),
    ];
  }
}
