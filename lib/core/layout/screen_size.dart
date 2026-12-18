import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Tamaño de pantalla en el que corre la app. La app va siempre en
/// horizontal, así que lo que la limita en un celular es el alto.
enum ScreenSize {
  /// Celular en horizontal: el lado corto mide menos de 480 dp (por ejemplo
  /// 800 × 360).
  phone,

  /// Tablet de 7 a 11 pulgadas, el objetivo principal de la app.
  tablet,

  /// PC o pantalla grande: más de 1200 dp de ancho.
  desktop;

  /// Tamaño que corresponde a un espacio de [size].
  static ScreenSize of(Size size) {
    if (size.shortestSide < phoneShortestSide) return ScreenSize.phone;
    if (size.width >= desktopWidth) return ScreenSize.desktop;
    return ScreenSize.tablet;
  }

  /// Bajo este lado corto la pantalla es de celular.
  static const double phoneShortestSide = 480;

  /// Desde este ancho la pantalla es de PC.
  static const double desktopWidth = 1200;

  /// Bajo este alto las pantallas usan su versión compacta. Es el límite que
  /// ya usaban el catálogo, la colección, el Deck Builder y la partida: así
  /// las tablets chicas se siguen viendo igual que antes.
  static const double compactHeight = 600;
}

/// Medidas de la pantalla actual, para que cada vista se acomode al espacio
/// que tiene en vez de usar medidas fijas.
extension ScreenSizeContext on BuildContext {
  /// Tamaño de la pantalla actual.
  ScreenSize get screenSize => ScreenSize.of(MediaQuery.sizeOf(this));

  /// Si es un celular.
  bool get isPhone => screenSize == ScreenSize.phone;

  /// Si la pantalla es baja (celular o tablet chica): las vistas usan su
  /// versión compacta.
  bool get isCompactHeight =>
      MediaQuery.sizeOf(this).height < ScreenSize.compactHeight;

  /// Escala de 0,7 a 1 según el alto: 1 desde 600 dp (tablet), menos en un
  /// celular. Sirve para achicar cartas, imágenes y espacios grandes.
  double get heightScale =>
      (MediaQuery.sizeOf(this).height / ScreenSize.compactHeight).clamp(
        0.7,
        1.0,
      );

  /// Alto máximo para una ventana modal: lo que deja la pantalla menos los
  /// márgenes y la zona de la cámara.
  double get maxDialogHeight {
    final media = MediaQuery.of(this);
    final margin = isPhone ? 8.0 : 32.0;
    return math.max(
      200.0,
      media.size.height - media.padding.vertical - 2 * margin,
    );
  }

  /// Margen alrededor de una ventana modal: menor en un celular, para que
  /// quepa más.
  EdgeInsets get dialogInsetPadding => isPhone
      ? const EdgeInsets.symmetric(horizontal: 16, vertical: 8)
      : const EdgeInsets.symmetric(horizontal: 40, vertical: 24);
}

/// Limita el alto de una ventana modal a lo que cabe en la pantalla y hace
/// scroll si el contenido no cabe, en vez de cortarse. Úsalo en el
/// `content` de un `AlertDialog`.
class DialogScrollBody extends StatelessWidget {
  /// Crea el cuerpo con scroll alrededor de [child].
  const DialogScrollBody({super.key, required this.child, this.reserve = 160});

  /// Contenido de la ventana.
  final Widget child;

  /// Alto que ocupan el título y los botones de la ventana, que no hacen
  /// scroll.
  final double reserve;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: math.max(120.0, context.maxDialogHeight - reserve),
    ),
    child: SingleChildScrollView(child: child),
  );
}
