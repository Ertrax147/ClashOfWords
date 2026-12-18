import 'package:flutter/material.dart';

/// Pantalla de relleno para los accesos del menú que todavía no están
/// implementados.
class ComingSoonScreen extends StatelessWidget {
  /// Crea la pantalla para la tarjeta [title].
  const ComingSoonScreen({super.key, required this.title});

  /// Nombre de la tarjeta que abrió esta pantalla.
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: const SafeArea(
        child: Center(
          child: Text('Coming soon', style: TextStyle(fontSize: 20)),
        ),
      ),
    );
  }
}
