import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth_providers.dart';
import 'teacher_login_screen.dart';

/// Login del estudiante: solo con un nombre de usuario, sin datos
/// personales, recordado en la tablet (RF-01, RNF-05).
class StudentLoginScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla.
  const StudentLoginScreen({super.key});

  @override
  ConsumerState<StudentLoginScreen> createState() =>
      _StudentLoginScreenState();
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
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Clash of Words',
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text('Enter the username your teacher gave you.'),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _usernameController,
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      labelText: 'Username',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _submitting ? null : _submit,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    child: const Text('Enter'),
                  ),
                  const SizedBox(height: 24),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const TeacherLoginScreen(),
                      ),
                    ),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    child: const Text("I'm a teacher"),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
