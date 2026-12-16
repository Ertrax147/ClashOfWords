import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../catalog/catalog_providers.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../match/presentation/widgets/card_view.dart';
import '../../../core/theme/rarity_colors.dart';
import 'pack_effects.dart';
import 'reveal_widgets.dart';

export 'reveal_widgets.dart' show rarityGlow;

/// Apertura de un sobre dentro de la ventana de la tienda: las cartas
/// empiezan boca abajo y se dan vuelta al tocarlas, con un brillo que
/// depende de su Rarity (CU-11). Cuando se dieron vuelta todas, muestra el
/// resultado y los botones.
///
/// Las cartas ya están en la colección cuando se muestra esta vista.
class PackOpeningView extends ConsumerStatefulWidget {
  /// Crea la vista para las cartas [cardIds] del sobre. Sin [onBuyAnother]
  /// no muestra el botón de comprar otro sobre.
  const PackOpeningView({
    super.key,
    required this.cardIds,
    required this.onDone,
    this.onBuyAnother,
    this.error,
  });

  /// Ids de las cartas del sobre, en el orden en que salieron.
  final List<String> cardIds;

  /// Acción de "Done & Return to Deck".
  final VoidCallback onDone;

  /// Acción de "Buy Another Pack", o `null` si no se puede.
  final VoidCallback? onBuyAnother;

  /// Mensaje de error de la última compra, si falló.
  final String? error;

  @override
  ConsumerState<PackOpeningView> createState() => _PackOpeningViewState();
}

class _PackOpeningViewState extends ConsumerState<PackOpeningView>
    with SingleTickerProviderStateMixin {
  final Set<int> _revealed = {};

  /// Intro: el sobre se sacude, se rompe y las cartas caen boca abajo.
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2900),
  );
  bool _introStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_introStarted) return;
    _introStarted = true;
    if (AppMotion.reduced(context)) {
      _intro.value = 1;
    } else {
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  bool get _allRevealed => _revealed.length == widget.cardIds.length;

  /// Color del brillo del sobre: el de la mejor carta que trae.
  Color _bestColor(CardCatalog catalog) {
    var best = -1;
    var color = AppColors.primaryStart;
    for (final id in widget.cardIds) {
      final card = catalog.byId(id)?.card;
      if (card == null) continue;
      final rarity = rarityOfCard(card);
      // Un Initial Effect cuenta como lo más raro.
      final rank = rarity == null ? 99 : rarity.index;
      if (rank > best) {
        best = rank;
        color = accentOfCard(card);
      }
    }
    return best <= Rarity.uncommon.index ? AppColors.primaryStart : color;
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final height = min(220.0, MediaQuery.sizeOf(context).height * 0.4);

    return catalog.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Text('Could not load cards: $error'),
      data: (catalog) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _allRevealed
                ? '\u{1F389} PACK OPENED SUCCESSFULLY!'
                : 'Tap a card to flip it',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: _allRevealed ? AppColors.success : AppColors.lavender,
            ),
          ),
          const SizedBox(height: 16),
          Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: height * 1.25),
                child: Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (var i = 0; i < widget.cardIds.length; i++)
                        _FlyOut(
                          animation: _intro,
                          index: i,
                          count: widget.cardIds.length,
                          cardWidth: height * cardAspectRatio,
                          child: _FlipCard(
                            key: ValueKey('pack-card-$i'),
                            card: catalog.byId(widget.cardIds[i])!.card,
                            catalog: catalog,
                            height: height,
                            revealed: _revealed.contains(i),
                            onTap: () => setState(() => _revealed.add(i)),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: _PackBreak(
                    animation: _intro,
                    height: height,
                    color: _bestColor(catalog),
                  ),
                ),
              ),
            ],
          ),
          if (!_allRevealed)
            Align(
              child: TextButton(
                onPressed: () => setState(
                  () => _revealed.addAll([
                    for (var i = 0; i < widget.cardIds.length; i++) i,
                  ]),
                ),
                child: const Text('Reveal all'),
              ),
            ),
          if (_allRevealed) ...[
            const SizedBox(height: 16),
            RaritySummary(
              cards: [for (final id in widget.cardIds) catalog.byId(id)!.card],
            ),
            const SizedBox(height: 16),
            if (widget.error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  widget.error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.error),
                ),
              ),
            if (widget.onBuyAnother != null)
              GradientButton(
                onPressed: widget.onBuyAnother,
                style: GradientButtonStyle.secondary,
                child: const Text('Buy Another Pack'),
              ),
            TextButton(
              onPressed: widget.onDone,
              child: const Text('Done & Return to Deck'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Una carta del sobre: boca abajo hasta que se toca; entonces gira y
/// destella con el color de su Rarity (560 ms).
class _FlipCard extends StatefulWidget {
  const _FlipCard({
    super.key,
    required this.card,
    required this.catalog,
    required this.height,
    required this.revealed,
    required this.onTap,
  });

  final GameCard card;
  final CardCatalog catalog;
  final double height;
  final bool revealed;
  final VoidCallback onTap;

  @override
  State<_FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<_FlipCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_FlipCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revealed != widget.revealed) _sync();
  }

  void _sync() {
    if (!widget.revealed) return;
    if (AppMotion.reduced(context)) {
      _controller.value = 1;
    } else if (_controller.value == 0) {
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
    return Semantics(
      button: !widget.revealed,
      label: widget.revealed
          ? '${widget.card.name}, ${rarityLabel(widget.card)}'
          : 'Face-down card, tap to flip',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: widget.revealed ? null : widget.onTap,
        child: FlipRevealCard(
          aura: true,
          animation: _controller,
          card: widget.card,
          catalog: widget.catalog,
          height: widget.height,
        ),
      ),
    );
  }
}

/// Lanza una carta desde el centro del sobre hasta su lugar, girando y con un
/// pequeño rebote. Cada carta sale un instante después de la anterior, cuando
/// el sobre ya se abrió (a partir del 44 % de la [animation]).
class _FlyOut extends StatelessWidget {
  const _FlyOut({
    required this.animation,
    required this.index,
    required this.count,
    required this.cardWidth,
    required this.child,
  });

  final Animation<double> animation;
  final int index;
  final int count;
  final double cardWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final start = (0.44 + 0.07 * index).clamp(0.0, 0.9);
    final end = (start + 0.3).clamp(0.0, 1.0);
    final fly = CurvedAnimation(
      parent: animation,
      curve: Interval(start, end, curve: Curves.easeOutBack),
    );
    final fade = CurvedAnimation(
      parent: animation,
      curve: Interval(start, (start + 0.08).clamp(0.0, 1.0)),
    );
    // Desde el centro del grupo hasta su lugar.
    final fromCenter = ((count - 1) / 2 - index) * (cardWidth + 12);
    final spin = (index.isEven ? -1 : 1) * 0.5;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = fly.value;
        return Opacity(
          opacity: fade.value.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(fromCenter * (1 - t), -30 * sin(pi * t.clamp(0, 1))),
            child: Transform.rotate(
              angle: spin * (1 - t),
              child: Transform.scale(scale: 0.25 + 0.75 * t, child: child),
            ),
          ),
        );
      },
    );
  }
}

/// El sobre que flota, se carga de luz con el color de su mejor carta, se
/// rompe con un destello y estalla en chispas (primeros 62 % de la
/// [animation]). No recibe toques.
class _PackBreak extends StatelessWidget {
  const _PackBreak({
    required this.animation,
    required this.height,
    required this.color,
  });

  final Animation<double> animation;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final packHeight = height * 1.05;
    final packWidth = packHeight * 0.7;
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value;
        if (t >= 0.8) return const SizedBox.shrink();
        // 0 - 0.12: entra; 0.12 - 0.40: se carga y tiembla;
        // 0.40 - 0.50: se rompe; 0.50 - 0.62: se desvanece.
        final entrance = Curves.easeOutBack.transform(
          (t / 0.12).clamp(0.0, 1.0),
        );
        final charge = ((t - 0.12) / 0.28).clamp(0.0, 1.0);
        final shake = t < 0.4 ? sin(t * 140) * 0.015 * (1 + 7 * charge) : 0.0;
        final split = ((t - 0.4) / 0.1).clamp(0.0, 1.0);
        final fade = 1 - ((t - 0.5) / 0.12).clamp(0.0, 1.0);
        final flash = t < 0.4
            ? 0.0
            : (1 - ((t - 0.4) / 0.14).clamp(0.0, 1.0)).toDouble();
        final burst = ((t - 0.4) / 0.4).clamp(0.0, 1.0);
        final bob = t < 0.4 ? sin(t * 22) * 4 : 0.0;
        final scale = (0.6 + 0.4 * entrance) * (1 + 0.1 * charge);

        Widget half({required bool top}) => Transform.translate(
          offset: Offset(
            (top ? 1 : -1) * 34 * split,
            (top ? -1 : 1) * 70 * split,
          ),
          child: Transform.rotate(
            angle: (top ? 1 : -1) * 0.45 * split,
            child: ClipRect(
              child: Align(
                alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
                heightFactor: 0.5,
                child: SealedPack(
                  width: packWidth,
                  height: packHeight,
                  shine: (t * 2.5) % 1,
                  glow: color,
                ),
              ),
            ),
          ),
        );

        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // Rayos de luz que giran cada vez más rápido y fuertes.
            Positioned.fill(
              child: OverflowBox(
                maxWidth: double.infinity,
                maxHeight: double.infinity,
                child: SizedBox(
                  width: packHeight * 3,
                  height: packHeight * 3,
                  child: CustomPaint(
                    painter: RaysPainter(
                      color: color,
                      rotation: t * (4 + 14 * charge),
                      intensity: (charge * 0.9 + flash * 0.6) * fade,
                    ),
                  ),
                ),
              ),
            ),
            if (flash > 0)
              Container(
                width: packWidth * 2.6,
                height: packWidth * 2.6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0.95 * flash),
                      color.withValues(alpha: 0.55 * flash),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            Opacity(
              opacity: fade,
              child: Transform.translate(
                offset: Offset(0, bob),
                child: Transform.scale(
                  scale: scale,
                  child: Transform.rotate(
                    angle: shake,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [half(top: true), half(top: false)],
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: OverflowBox(
                maxWidth: double.infinity,
                maxHeight: double.infinity,
                child: SizedBox(
                  width: packHeight * 3.2,
                  height: packHeight * 3.2,
                  child: CustomPaint(
                    painter: BurstPainter(
                      progress: burst,
                      color: color,
                      radius: packHeight * 1.5,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
