import 'package:flutter/material.dart';

/// Fondo morado oscuro de las ventanas de la tienda.
const shopPanelColor = Color(0xFF1C1033);

/// Borde morado de las ventanas de la tienda.
const shopBorderColor = Color(0xFF8E44D6);

/// Botón grande naranja de la tienda.
final ButtonStyle shopOrangeButton = FilledButton.styleFrom(
  backgroundColor: const Color(0xFFFFA726),
  foregroundColor: Colors.black87,
  minimumSize: const Size(double.infinity, 56),
  textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
);

/// Marco común de las ventanas modales de la tienda: fondo morado oscuro,
/// borde morado, un [icon] a la izquierda del [title] y una X para cerrar.
class ShopDialogFrame extends StatelessWidget {
  /// Crea el marco con su contenido.
  const ShopDialogFrame({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.child,
    this.maxWidth = 560,
  });

  /// Ícono a la izquierda del título.
  final IconData icon;

  /// Color del [icon].
  final Color iconColor;

  /// Título de la ventana.
  final String title;

  /// Contenido bajo el título.
  final Widget child;

  /// Ancho máximo de la ventana.
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          decoration: BoxDecoration(
            color: shopPanelColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: shopBorderColor, width: 2),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(icon, color: iconColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const Divider(color: shopBorderColor),
                const SizedBox(height: 8),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
