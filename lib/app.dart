import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'features/auth/presentation/session_gate.dart';

/// Raíz de la app: tema y pantalla inicial.
class ClashOfWordsApp extends StatelessWidget {
  /// Crea la app.
  const ClashOfWordsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Clash of Words',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const SessionGate(),
    );
  }
}
