import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/card_speaker.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_motion.dart';
import 'card_back.dart';
import 'gradient_button.dart';
import 'touch_hover.dart';

/// Abre la carta de la imagen [asset] agrandada al centro, con el fondo
/// borroso, como el visor de cartas de un juego: un clic la da vuelta para ver
/// el dorso oficial. Se cierra con un clic afuera o con Esc.
///
/// [accent] es el color del borde y del brillo (el de su Rarity). Lo usan el
/// panel del profesor y el catálogo, la colección y las partidas del alumno.
Future<void> showCardViewer(
  BuildContext context, {
  required String asset,
  required Color accent,
  String? speakText,
  bool shiny = false,
}) {
  final reduced = AppMotion.reduced(context);
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close card',
    barrierColor: Colors.black.withValues(alpha: 0.35),
    transitionDuration: reduced ? Duration.zero : AppMotion.enter,
    pageBuilder: (_, _, _) => _CardInspector(
      asset: asset,
      accent: accent,
      speakText: speakText,
      shiny: shiny,
    ),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return AnimatedBuilder(
        animation: curved,
        builder: (_, _) => BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 10 * curved.value,
            sigmaY: 10 * curved.value,
          ),
          child: FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.85, end: 1).animate(curved),
              child: child,
            ),
          ),
        ),
      );
    },
  );
}

class _CardInspector extends ConsumerStatefulWidget {
  const _CardInspector({
    required this.asset,
    required this.accent,
    required this.speakText,
    required this.shiny,
  });

  final String asset;
  final Color accent;

  /// Texto que lee el botón "Listen", o `null` si no hay botón.
  final String? speakText;

  /// Si lleva reflejo holográfico (cartas épicas y legendarias).
  final bool shiny;

  @override
  ConsumerState<_CardInspector> createState() => _CardInspectorState();
}

class _CardInspectorState extends ConsumerState<_CardInspector> {
  bool _flipped = false;
  Offset _pointer = Offset.zero;

  /// Si el mouse o el dedo están sobre la carta: el reflejo los sigue rápido;
  /// al salir o soltar, vuelve más lento a reposo.
  bool _following = false;

  void _follow(Offset local, double width, double height) => setState(() {
    _following = true;
    _pointer = Offset(
      (local.dx / width * 2 - 1).clamp(-1, 1),
      (local.dy / height * 2 - 1).clamp(-1, 1),
    );
  });

  void _rest() => setState(() {
    _following = false;
    _pointer = Offset.zero;
  });

  /// Voz del dispositivo. Se guarda al abrir el visor porque en [dispose] ya
  /// no se puede leer un provider.
  late final CardSpeaker _speaker;

  @override
  void initState() {
    super.initState();
    _speaker = ref.read(cardSpeakerProvider);
  }

  @override
  void dispose() {
    // Corta la lectura al cerrar el visor.
    if (widget.speakText != null) _speaker.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = widget.accent;
    final size = MediaQuery.sizeOf(context);
    final height = math.min(size.height - 120, 580.0);
    final width = height * 500 / 707;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Focus(
        autofocus: true,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Un toque la da vuelta; arrastrar el dedo (o pasar el mouse)
              // inclina la carta y mueve el reflejo, sin darla vuelta.
              GestureDetector(
                onTap: () => setState(() => _flipped = !_flipped),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onHover: (event) =>
                      _follow(event.localPosition, width, height),
                  onExit: (_) => _rest(),
                  child: TouchHover(
                    onMove: (local) => _follow(local, width, height),
                    onActive: (down) {
                      if (!down) _rest();
                    },
                    child: TweenAnimationBuilder<Offset>(
                      tween: Tween<Offset>(end: _pointer),
                      duration: AppMotion.of(
                        context,
                        Duration(milliseconds: _following ? 90 : 320),
                      ),
                      curve: Curves.easeOutCubic,
                      builder: (context, pointer, _) =>
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: _flipped ? 1 : 0),
                            duration: AppMotion.of(
                              context,
                              const Duration(milliseconds: 520),
                            ),
                            curve: Curves.easeInOutCubic,
                            builder: (context, value, _) {
                              final angle = value * math.pi;
                              final showBack = value > 0.5;
                              return Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.identity()
                                  ..setEntry(3, 2, 0.0012)
                                  ..rotateX(-pointer.dy * 0.12 * (1 - value))
                                  ..rotateY(
                                    angle + pointer.dx * 0.12 * (1 - value),
                                  ),
                                child: SizedBox(
                                  width: width,
                                  height: height,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(18),
                                      boxShadow: [
                                        BoxShadow(
                                          color: accent.withValues(alpha: 0.55),
                                          blurRadius: 48,
                                        ),
                                      ],
                                    ),
                                    child: showBack
                                        ? Transform(
                                            alignment: Alignment.center,
                                            transform: Matrix4.rotationY(
                                              math.pi,
                                            ),
                                            child: _Front(
                                              asset: cardBackAsset,
                                              accent: accent,
                                            ),
                                          )
                                        : _Front(
                                            asset: widget.asset,
                                            accent: accent,
                                            sheen: widget.shiny
                                                ? pointer
                                                : null,
                                          ),
                                  ),
                                ),
                              );
                            },
                          ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              if (widget.speakText != null) ...[
                GradientButton(
                  expand: false,
                  onPressed: () => _speaker.speak(widget.speakText!),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.volume_up_rounded),
                      SizedBox(width: AppSpacing.sm),
                      Text('Listen'),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              Text(
                'Click the card to flip it · Esc to close',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.textPrimary,
                  shadows: const [Shadow(blurRadius: 6)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Front extends StatelessWidget {
  const _Front({required this.asset, required this.accent, this.sheen});

  /// Posición del puntero para el reflejo holográfico; `null` si no lleva.
  final Offset? sheen;

  /// Imagen de la cara: el arte de la carta o el dorso oficial.
  final String asset;
  final Color accent;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: accent, width: 4),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            asset,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const ColoredBox(
              color: AppColors.input,
              child: Center(child: Icon(Icons.style_outlined, size: 64)),
            ),
          ),
          // El reflejo solo cubre la mitad de arriba, el arte: la zona del
          // texto de la carta queda limpia.
          if (sheen != null)
            Positioned.fill(
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.4, 0.58],
                  colors: [Colors.white, Colors.transparent],
                ).createShader(rect),
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      backgroundBlendMode: BlendMode.overlay,
                      gradient: LinearGradient(
                        begin: Alignment(
                          -1 + sheen!.dx * 1.4,
                          -1 + sheen!.dy * 1.4,
                        ),
                        end: Alignment(
                          1 + sheen!.dx * 1.4,
                          1 + sheen!.dy * 1.4,
                        ),
                        tileMode: TileMode.mirror,
                        stops: const [0, 0.25, 0.5, 0.75, 1],
                        colors: [
                          for (final c in const [
                            Color(0xFFFF5EA8),
                            Color(0xFFFFD35E),
                            Color(0xFF5EFFA8),
                            Color(0xFF5ED3FF),
                            Color(0xFFA85EFF),
                          ])
                            c.withValues(alpha: 0.3),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
