import 'dart:math';

import 'package:flutter/material.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/widgets/card_back.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../match/presentation/widgets/card_view.dart';
import 'pack_effects.dart';

/// Rarity de una carta; `null` para un Initial Effect, que no tiene.
Rarity? rarityOfCard(GameCard card) => switch (card) {
  Creature(:final rarity) => rarity,
  Item(:final rarity) => rarity,
  Effect(:final rarity) => rarity,
  InitialEffect() => null,
};

/// Color del brillo de una carta según su [Rarity]; `null` si no tiene.
Color? rarityGlow(Rarity? rarity) => switch (rarity) {
  Rarity.common || null => null,
  Rarity.uncommon => Colors.lightGreenAccent,
  Rarity.rare => Colors.lightBlueAccent,
  Rarity.epic => Colors.purpleAccent,
  Rarity.legendary => Colors.amberAccent,
};

/// Qué tan fuerte brilla una carta al revelarse, de 0 a 1: más para Rare,
/// Epic y Legendary. Un Initial Effect cuenta como Legendary, por ser único.
double glowStrength(Rarity? rarity) => switch (rarity) {
  Rarity.common => 0,
  Rarity.uncommon => 0.35,
  Rarity.rare => 0.65,
  Rarity.epic => 0.85,
  Rarity.legendary || null => 1,
};

/// Color del brillo de [card], incluido el dorado del Initial Effect.
Color? cardGlowColor(GameCard card) =>
    card is InitialEffect ? Colors.amberAccent : rarityGlow(rarityOfCard(card));

/// Nombre de la Rarity de [card] para mostrar, o "Initial Effect".
String rarityLabel(GameCard card) {
  final rarity = rarityOfCard(card);
  if (rarity == null) return 'Initial Effect';
  return rarity.name[0].toUpperCase() + rarity.name.substring(1);
}

/// Carta que se da vuelta y, al quedar boca arriba, destella con el color de
/// su Rarity.
///
/// [animation] va de 0 a 1: hasta el 60 % la carta gira; del 50 % en
/// adelante se encienden el destello y, para las que valen la pena, un brillo
/// que se queda. Solo se reconstruye esta carta en cada cuadro: la cara y el
/// reverso se arman una vez.
class FlipRevealCard extends StatelessWidget {
  /// Crea la carta [card] con la altura [height].
  const FlipRevealCard({
    super.key,
    required this.animation,
    required this.card,
    required this.catalog,
    required this.height,
    this.showLabel = true,
    this.aura = false,
  });

  /// Avance del giro y del destello, de 0 (boca abajo) a 1 (revelada).
  final Animation<double> animation;

  /// Carta que se revela.
  final GameCard card;

  /// Catálogo con las imágenes.
  final CardCatalog catalog;

  /// Altura de la carta.
  final double height;

  /// Si muestra el nombre de la Rarity debajo al revelarse.
  final bool showLabel;

  /// Si, boca abajo, la carta late con el color de su Rarity (Rare o mejor)
  /// para anunciar lo que hay dentro antes de darla vuelta.
  final bool aura;

  @override
  Widget build(BuildContext context) {
    final glow = cardGlowColor(card);
    final strength = glowStrength(rarityOfCard(card));
    final width = height * cardAspectRatio;
    final radius = BorderRadius.circular(height * 0.04);
    final front = CardView(card: card, catalog: catalog, height: height);
    final back = CardBackImage(height: height);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: animation,
          builder: (context, _) {
            final value = animation.value;
            final flip = (value / 0.6).clamp(0.0, 1.0);
            final showFront = flip >= 0.5;
            // Gira hasta de canto y vuelve a abrirse mostrando la cara.
            final angle = showFront ? (1 - flip) * pi : flip * pi;
            // Destello: sube y baja entre el 50 % y el 100 %.
            final burst = value <= 0.5 ? 0.0 : sin(pi * (value - 0.5) / 0.5);
            // Brillo que se queda en las cartas que lo merecen.
            final settled = value >= 1 ? strength : 0.0;
            final intensity = max(
              burst * (0.4 + 0.6 * strength),
              settled * 0.7,
            );
            final shadows = <BoxShadow>[
              if (glow != null && intensity > 0)
                BoxShadow(
                  color: glow.withValues(alpha: 0.9 * intensity),
                  blurRadius: 14 + 30 * intensity * (0.5 + strength / 2),
                  spreadRadius: 1 + 6 * intensity * strength,
                ),
              // Un destello blanco para Epic y Legendary.
              if (strength >= 0.85 && burst > 0)
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.6 * burst),
                  blurRadius: 40 * burst,
                ),
            ];
            // La carta crece un poco con el destello de las más raras.
            final pop = 1 + 0.1 * burst * strength;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.001)
                ..scaleByDouble(pop, pop, pop, 1)
                ..rotateY(angle),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  boxShadow: shadows,
                ),
                child: SizedBox(
                  width: width,
                  height: height,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Aviso de rareza antes de darla vuelta.
                      if (aura &&
                          glow != null &&
                          strength >= 0.65 &&
                          value < 0.02)
                        Positioned.fill(
                          child: PulseAura(color: glow, strength: strength),
                        ),
                      // Rayos de luz de las legendarias.
                      if (glow != null && strength >= 0.85 && burst > 0)
                        Positioned.fill(
                          child: OverflowBox(
                            maxWidth: double.infinity,
                            maxHeight: double.infinity,
                            child: SizedBox(
                              width: width * 3.4,
                              height: width * 3.4,
                              child: CustomPaint(
                                painter: RaysPainter(
                                  color: glow,
                                  rotation: value * 2.2,
                                  intensity: burst,
                                ),
                              ),
                            ),
                          ),
                        ),
                      // Onda de luz que se abre detrás de las cartas que
                      // valen la pena (Rare o más).
                      if (glow != null && strength >= 0.65 && burst > 0)
                        Positioned.fill(
                          child: OverflowBox(
                            maxWidth: double.infinity,
                            maxHeight: double.infinity,
                            child: Container(
                              width: width * (0.8 + 2.2 * (1 - burst)),
                              height: width * (0.8 + 2.2 * (1 - burst)),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: glow.withValues(alpha: 0.8 * burst),
                                  width: 3 + 4 * strength,
                                ),
                              ),
                            ),
                          ),
                        ),
                      Positioned.fill(child: showFront ? front : back),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        if (showLabel) ...[
          const SizedBox(height: AppSpacing.xs),
          SizedBox(
            height: 22,
            child: AnimatedBuilder(
              animation: animation,
              builder: (context, _) => Opacity(
                opacity: ((animation.value - 0.8) / 0.2).clamp(0.0, 1.0),
                child: Text(
                  rarityLabel(card),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: glow ?? AppColors.lavender,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Resumen por Rarity de un grupo de cartas: un punto de color, la cantidad
/// y el nombre, solo de las que hay.
class RaritySummary extends StatelessWidget {
  /// Crea el resumen de [cards].
  const RaritySummary({super.key, required this.cards});

  /// Cartas a contar.
  final List<GameCard> cards;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final counts = <String, int>{};
    final colors = <String, Color>{};
    for (final rarity in Rarity.values) {
      final count = cards.where((c) => rarityOfCard(c) == rarity).length;
      if (count == 0) continue;
      final label = rarity.name[0].toUpperCase() + rarity.name.substring(1);
      counts[label] = count;
      colors[label] = rarityGlow(rarity) ?? AppColors.lavender;
    }
    final initial = cards.whereType<InitialEffect>().length;
    if (initial > 0) {
      counts['Initial Effect'] = initial;
      colors['Initial Effect'] = Colors.amberAccent;
    }
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final entry in counts.entries)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: AppColors.input,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: colors[entry.key]!.withValues(alpha: 0.6),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: colors[entry.key],
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  '${entry.value} ${entry.key}',
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
          ),
      ],
    );
  }
}
