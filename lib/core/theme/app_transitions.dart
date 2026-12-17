import 'package:flutter/material.dart';

import 'app_motion.dart';

/// Transición simple entre pantallas: aparece con un fundido y un leve
/// deslizamiento desde abajo. Dura 250 ms, para no cansar en una tablet.
class FadeSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  /// Crea la transición.
  const FadeSlidePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: AppMotion.enterCurve,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}
