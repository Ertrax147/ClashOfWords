import 'dart:math';

import 'package:flutter/material.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/rarity_colors.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../match/presentation/widgets/card_view.dart';

/// Contador "n / 25 cards" con barra de progreso. Es naranjo mientras el mazo
/// no llega al mínimo y pasa a verde al llegar (el color y la barra se
/// animan, 250 ms). Una marca en la barra señala el mínimo.
class DeckProgress extends StatelessWidget {
  /// Crea el contador con [count] cartas.
  const DeckProgress({super.key, required this.count});

  /// Cartas que lleva el mazo.
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ready = count >= DeckRules.minCards;
    final color = ready ? AppColors.success : AppColors.orange;
    final duration = AppMotion.of(context, AppMotion.standard);
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: color),
      duration: duration,
      builder: (context, animated, _) {
        final tint = animated ?? color;
        return Semantics(
          label: '$count of ${DeckRules.maxCards} cards',
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '$count / ${DeckRules.maxCards} cards',
                style: theme.textTheme.titleLarge?.copyWith(color: tint),
              ),
              const SizedBox(height: AppSpacing.xs + 2),
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  return SizedBox(
                    height: 10,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.input,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: const SizedBox.expand(),
                        ),
                        AnimatedContainer(
                          duration: duration,
                          curve: AppMotion.curve,
                          width:
                              width * (count / DeckRules.maxCards).clamp(0, 1),
                          decoration: BoxDecoration(
                            color: tint,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                        ),
                        // Marca del mínimo.
                        Positioned(
                          left: width * DeckRules.minCards / DeckRules.maxCards,
                          top: -2,
                          bottom: -2,
                          child: Container(
                            width: 2,
                            color: AppColors.textPrimary.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Cuántas Creatures, Items y Effects lleva el mazo.
class DeckTypeSummary extends StatelessWidget {
  /// Crea el resumen.
  const DeckTypeSummary({
    super.key,
    required this.creatures,
    required this.items,
    required this.effects,
  });

  /// Copias de Creatures.
  final int creatures;

  /// Copias de Items.
  final int items;

  /// Copias de Effects.
  final int effects;

  @override
  Widget build(BuildContext context) {
    Widget pill(IconData icon, String label, int value) {
      return Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: AppColors.input,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: AppColors.lavender),
            const SizedBox(width: AppSpacing.xs + 2),
            Text(
              '$value $label',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
      );
    }

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        pill(Icons.pets, creatures == 1 ? 'Creature' : 'Creatures', creatures),
        pill(Icons.shield_outlined, items == 1 ? 'Item' : 'Items', items),
        pill(Icons.bolt, effects == 1 ? 'Effect' : 'Effects', effects),
      ],
    );
  }
}

/// Avisos naranjos cortos de lo que falta para poder guardar el mazo, o un
/// "listo" en verde. Aparecen y desaparecen con un cambio de alto suave.
class DeckHints extends StatelessWidget {
  /// Crea los avisos con los [hints] pendientes.
  const DeckHints({super.key, required this.hints});

  /// Textos de lo que falta; vacío si el mazo ya es válido.
  final List<String> hints;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget line(IconData icon, String text, Color color) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
    return Semantics(
      liveRegion: true,
      child: AnimatedSize(
        duration: AppMotion.of(context, AppMotion.quick),
        curve: AppMotion.curve,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: hints.isEmpty
              ? [
                  line(
                    Icons.check_circle_outline,
                    'Ready to save',
                    AppColors.success,
                  ),
                ]
              : [
                  for (final hint in hints)
                    line(Icons.info_outline, hint, AppColors.orange),
                ],
        ),
      ),
    );
  }
}

/// Hueco con forma de carta para el Initial Effect.
///
/// Vacío, lleva un borde punteado que brilla unos segundos para llamar la
/// atención y se puede tocar para ver los Initial Effects; con uno elegido,
/// muestra la carta en miniatura.
class InitialEffectSlot extends StatefulWidget {
  /// Crea el hueco de altura [height].
  const InitialEffectSlot({
    super.key,
    required this.height,
    required this.catalog,
    required this.effect,
    required this.onPick,
  });

  /// Altura de la carta.
  final double height;

  /// Catálogo con las imágenes.
  final CardCatalog catalog;

  /// Initial Effect elegido, o `null`.
  final InitialEffect? effect;

  /// Se tocó el hueco vacío.
  final VoidCallback onPick;

  @override
  State<InitialEffectSlot> createState() => _InitialEffectSlotState();
}

class _InitialEffectSlotState extends State<InitialEffectSlot>
    with SingleTickerProviderStateMixin {
  // El brillo late 4 veces (unos 6 s) y se queda quieto: llama la atención
  // sin quedar en movimiento para siempre.
  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(InitialEffectSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.effect == null) != (widget.effect == null)) _sync();
  }

  void _sync() {
    if (widget.effect != null || AppMotion.reduced(context)) {
      _glow.stop();
      _glow.value = 0.5;
    } else if (!_glow.isAnimating) {
      _glow.repeat(reverse: true, count: 8);
    }
  }

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final effect = widget.effect;
    final width = widget.height * cardAspectRatio;
    final radius = widget.height * 0.06;
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.standard),
      switchInCurve: AppMotion.enterCurve,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.85, end: 1).animate(animation),
          child: child,
        ),
      ),
      child: effect != null
          ? CardView(
              key: ValueKey(effect.id),
              card: effect,
              catalog: widget.catalog,
              height: widget.height,
            )
          : Semantics(
              key: const ValueKey('initial-effect-empty'),
              button: true,
              label: 'Choose an Initial Effect',
              excludeSemantics: true,
              child: InkWell(
                onTap: widget.onPick,
                borderRadius: BorderRadius.circular(radius),
                splashFactory: InkRipple.splashFactory,
                child: AnimatedBuilder(
                  animation: _glow,
                  builder: (context, child) => CustomPaint(
                    painter: _DashedGlowBorder(
                      progress: _glow.value,
                      radius: radius,
                    ),
                    child: child,
                  ),
                  child: SizedBox(
                    width: width,
                    height: widget.height,
                    child: Center(
                      child: Icon(
                        Icons.auto_awesome,
                        size: widget.height * 0.3,
                        color: AppColors.lavender,
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _DashedGlowBorder extends CustomPainter {
  const _DashedGlowBorder({required this.progress, required this.radius});

  /// 0 a 1: cuánto brilla el borde.
  final double progress;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(1.5);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    final color = Color.lerp(AppColors.lavender, AppColors.gift, progress)!;

    // Resplandor suave debajo de los trazos.
    final glow = Paint()
      ..color = color.withValues(alpha: 0.15 + 0.35 * progress)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2 + 4 * progress);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;

    const dash = 7.0;
    const gap = 5.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final segment = metric.extractPath(distance, distance + dash);
        canvas.drawPath(segment, glow);
        canvas.drawPath(segment, stroke);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedGlowBorder old) =>
      old.progress != progress || old.radius != radius;
}

/// Encabezado de un grupo de la lista del mazo: "Creatures · 12".
class DeckSectionHeader extends StatelessWidget {
  /// Crea el encabezado con el [label] y las [copies] del grupo.
  const DeckSectionHeader({
    super.key,
    required this.label,
    required this.copies,
  });

  /// Nombre del grupo.
  final String label;

  /// Copias que lleva el grupo.
  final int copies;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.xs),
      child: Text(
        '$label · $copies',
        style: Theme.of(
          context,
        ).textTheme.labelMedium?.copyWith(color: AppColors.lavender),
      ),
    );
  }
}

/// Tira fina del mazo, como en Hearthstone o Marvel Snap: círculo con el Power
/// (o el color de la Rarity si no es una Creature), nombre sobre un recorte del
/// arte de la carta, copias y botones para quitar o sumar una.
class DeckRow extends StatelessWidget {
  /// Crea la tira de [card] con [copies] copias.
  const DeckRow({
    super.key,
    required this.card,
    required this.copies,
    required this.catalog,
    required this.onAdd,
    required this.onRemove,
  });

  /// Carta de la tira.
  final GameCard card;

  /// Copias en el mazo.
  final int copies;

  /// Catálogo, para el arte de la carta.
  final CardCatalog catalog;

  /// Suma una copia.
  final VoidCallback onAdd;

  /// Quita una copia.
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tooMany = copies > DeckRules.maxCopies;
    final rarity = switch (card) {
      Creature(:final rarity) => rarity,
      Item(:final rarity) => rarity,
      Effect(:final rarity) => rarity,
      InitialEffect() => null,
    };
    final accent = rarity == null ? AppColors.accent : rarityAccent(rarity);
    final number = switch (card) {
      Creature(:final power) => '$power',
      Item(:final powerBonus) => '+$powerBonus',
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Container(
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.input,
            border: Border(left: BorderSide(color: accent, width: 3)),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Recorte del arte, oscurecido para que se lea el nombre.
              Opacity(
                opacity: 0.55,
                child: Image.asset(
                  catalog.imageOf(card),
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.5),
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xE60F0A1E), Color(0x330F0A1E)],
                  ),
                ),
              ),
              Row(
                children: [
                  const SizedBox(width: AppSpacing.xs),
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: number == null
                        ? const Icon(Icons.bolt, size: 14, color: Colors.white)
                        : Text(
                            number,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      card.name,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: tooMany
                            ? AppColors.error
                            : AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: AppMotion.of(context, AppMotion.quick),
                    transitionBuilder: (child, animation) =>
                        ScaleTransition(scale: animation, child: child),
                    child: Text(
                      'x$copies',
                      key: ValueKey(copies),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: tooMany ? AppColors.error : AppColors.orange,
                      ),
                    ),
                  ),
                  _StripButton(
                    tooltip: 'Remove one ${card.name}',
                    icon: Icons.remove,
                    onPressed: onRemove,
                  ),
                  _StripButton(
                    tooltip: 'Add one ${card.name}',
                    icon: Icons.add,
                    onPressed: onAdd,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StripButton extends StatelessWidget {
  const _StripButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      icon: Icon(icon, size: 18),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
      onPressed: onPressed,
    );
  }
}

/// Número de la curva de Power, con alto fijo: si la letra es más grande
/// (por ejemplo, con el texto agrandado en el sistema), se achica para no
/// salirse de la curva.
class _CurveLabel extends StatelessWidget {
  const _CurveLabel(this.text, {this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 14,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text, style: style),
      ),
    );
  }
}

/// Forma del mazo: la curva de Power de sus Creatures (cuántas hay de cada
/// Power) y cómo se reparten sus cartas por Rarity. Las barras crecen con una
/// animación corta al cambiar el mazo.
class DeckCurve extends StatelessWidget {
  /// Crea la curva con las copias por Power de las Creatures y las copias por
  /// Rarity de todo el mazo.
  const DeckCurve({super.key, required this.powers, required this.rarities});

  /// Copias de Creatures por cada valor de Power.
  final Map<int, int> powers;

  /// Copias del mazo por Rarity.
  final Map<Rarity, int> rarities;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keys = powers.keys.toList()..sort();
    final top = powers.values.fold(1, max);
    final total = rarities.values.fold(0, (a, b) => a + b);
    final duration = AppMotion.of(context, AppMotion.standard);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Power curve',
          style: theme.textTheme.labelMedium?.copyWith(
            color: AppColors.lavender,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        SizedBox(
          height: 58,
          child: keys.isEmpty
              ? Center(
                  child: Text(
                    'Add Creatures to see it',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.lavender,
                    ),
                  ),
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final power in keys)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              _CurveLabel(
                                '${powers[power]}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppColors.orange,
                                ),
                              ),
                              AnimatedContainer(
                                duration: duration,
                                curve: AppMotion.curve,
                                // Cabe justo entre las dos etiquetas: 58 de
                                // alto menos 2 × 14.
                                height: 6 + 24 * (powers[power]! / top),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(3),
                                  gradient: const LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      AppColors.primaryStart,
                                      AppColors.primaryEnd,
                                    ],
                                  ),
                                ),
                              ),
                              _CurveLabel(
                                '$power',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppColors.lavender,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Rarity mix',
          style: theme.textTheme.labelMedium?.copyWith(
            color: AppColors.lavender,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: SizedBox(
            height: 8,
            child: total == 0
                ? const ColoredBox(color: AppColors.input)
                : Row(
                    children: [
                      for (final rarity in Rarity.values)
                        if ((rarities[rarity] ?? 0) > 0)
                          Expanded(
                            flex: rarities[rarity]!,
                            child: ColoredBox(color: rarityAccent(rarity)),
                          ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}
