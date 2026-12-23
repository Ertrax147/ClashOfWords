import 'package:flutter/material.dart';
import 'package:game_engine/game_engine.dart';

import '../match_controller.dart';
import 'player_colors.dart';

/// Resultado del último Clash, grande y al centro de la mesa, entre las dos
/// Creatures que pelearon.
///
/// Aparece con una animación corta (crece y se aclara) cada vez que se
/// resuelve un Clash nuevo; para que se repita, quien lo usa le da una
/// llave distinta por Clash. El borde va con el color del ganador, o ámbar
/// si hubo Tie. Si el sistema pide no animar, aparece de una vez.
class ClashResultBanner extends StatefulWidget {
  /// Crea el aviso del [result].
  const ClashResultBanner({
    super.key,
    required this.result,
    this.local = humanPlayer,
    this.delay = Duration.zero,
  });

  /// Jugador de esta tablet, para decir "You win" o "You lose".
  final Player local;

  /// Cuánto espera antes de aparecer, para no contar el resultado antes del
  /// golpe. Solo cuenta el valor con que se creó el aviso.
  final Duration delay;

  /// Lo que dura la animación de entrada.
  static const entrance = Duration(milliseconds: 450);

  /// Resultado a mostrar.
  final ClashResult result;

  @override
  State<ClashResultBanner> createState() => _ClashResultBannerState();
}

class _ClashResultBannerState extends State<ClashResultBanner>
    with SingleTickerProviderStateMixin {
  late final Duration _delay = widget.delay;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _delay + ClashResultBanner.entrance,
  );

  /// Parte de la animación que es pura espera.
  double get _wait =>
      _delay.inMilliseconds / _controller.duration!.inMilliseconds;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (_controller.status == AnimationStatus.dismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = resultColor(widget.result, local: widget.local);
    final scale = Tween(
      begin: 0.6,
      end: 1.0,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Interval(_wait, 1, curve: Curves.easeOutBack),
      ),
    );
    final opacity = CurvedAnimation(
      parent: _controller,
      curve: Interval(
        _wait,
        _wait + 0.6 * (1 - _wait),
        curve: Curves.easeOut,
      ),
    );
    return FadeTransition(
      opacity: opacity,
      child: ScaleTransition(
        scale: scale,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.black87,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: color, width: 3),
            boxShadow: [
              BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 16),
            ],
          ),
          child: Text(
            describe(widget.result, local: widget.local),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: color,
              fontSize: 26,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}

/// Color de [result]: el del ganador, o ámbar si hubo Tie. [local] es el
/// jugador de esta tablet.
Color resultColor(ClashResult result, {Player local = humanPlayer}) =>
    switch (result) {
  ClashWin(:final winner) =>
    winner == sideOf(local) ? humanColor : systemColor,
  ClashTie() => Colors.amberAccent,
};
