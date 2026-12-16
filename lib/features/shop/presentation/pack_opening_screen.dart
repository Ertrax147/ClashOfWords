import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../catalog/catalog_providers.dart';
import '../../catalog/domain/card_catalog.dart';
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
    duration: const Duration(milliseconds: 1600),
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
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (var i = 0; i < widget.cardIds.length; i++)
                    _FallIn(
                      animation: _intro,
                      index: i,
                      count: widget.cardIds.length,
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
              Positioned.fill(
                child: IgnorePointer(
                  child: _PackBreak(animation: _intro, height: height),
                ),
              ),
            ],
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
          animation: _controller,
          card: widget.card,
          catalog: widget.catalog,
          height: widget.height,
        ),
      ),
    );
  }
}

/// Hace caer una carta del sobre desde arriba, girando un poco, con un rebote
/// al llegar. Cada carta entra un instante después de la anterior, cuando el
/// sobre ya se rompió (del 45 % de la [animation] en adelante).
class _FallIn extends StatelessWidget {
  const _FallIn({
    required this.animation,
    required this.index,
    required this.count,
    required this.child,
  });

  final Animation<double> animation;
  final int index;
  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final start = 0.45 + 0.1 * index;
    final end = (start + 0.3).clamp(0.0, 1.0);
    final curve = CurvedAnimation(
      parent: animation,
      curve: Interval(start.clamp(0.0, 1.0), end, curve: Curves.bounceOut),
    );
    final fade = CurvedAnimation(
      parent: animation,
      curve: Interval(start.clamp(0.0, 1.0), end, curve: Curves.easeOut),
    );
    final tilt = (index.isEven ? -1 : 1) * 0.18;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) => Opacity(
        opacity: fade.value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, -140 * (1 - curve.value)),
          child: Transform.rotate(
            angle: tilt * (1 - curve.value),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// El sobre que se sacude, se parte en dos y se desvanece con un destello
/// (primeros 70 % de la [animation]). No recibe toques.
class _PackBreak extends StatelessWidget {
  const _PackBreak({required this.animation, required this.height});

  final Animation<double> animation;
  final double height;

  @override
  Widget build(BuildContext context) {
    final packHeight = height * 0.95;
    final packWidth = packHeight * 0.72;
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value;
        if (t >= 0.75) return const SizedBox.shrink();
        // 0 - 0.4: se sacude; 0.4 - 0.7: se parte y se aleja.
        final shake = t < 0.4 ? sin(t * 90) * (0.02 + 0.08 * (t / 0.4)) : 0.0;
        final split = ((t - 0.4) / 0.3).clamp(0.0, 1.0);
        final flash = t < 0.4
            ? 0.0
            : (1 - ((t - 0.4) / 0.25).clamp(0.0, 1.0)).toDouble();
        final fade = (1 - split).clamp(0.0, 1.0);
        Widget half({required bool top}) => Transform.translate(
          offset: Offset(
            (top ? -1 : 1) * 40 * split,
            (top ? -1 : 1) * 90 * split,
          ),
          child: Transform.rotate(
            angle: (top ? -1 : 1) * 0.5 * split,
            child: Opacity(
              opacity: fade,
              child: ClipRect(
                child: Align(
                  alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
                  heightFactor: 0.5,
                  child: _PackShape(width: packWidth, height: packHeight),
                ),
              ),
            ),
          ),
        );
        return Center(
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (flash > 0)
                Container(
                  width: packWidth * 2.4,
                  height: packWidth * 2.4,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        Colors.white.withValues(alpha: 0.9 * flash),
                        AppColors.primaryStart.withValues(alpha: 0.5 * flash),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              Transform.rotate(
                angle: shake,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [half(top: true), half(top: false)],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// El sobre cerrado, hecho con degradados (no usa el reverso de las cartas).
class _PackShape extends StatelessWidget {
  const _PackShape({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(10),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppColors.accent, AppColors.magenta, AppColors.primaryEnd],
      ),
      border: Border.all(color: AppColors.primaryStart, width: 3),
      boxShadow: [
        BoxShadow(
          color: AppColors.primaryStart.withValues(alpha: 0.5),
          blurRadius: 24,
        ),
      ],
    ),
    child: const Center(
      child: Icon(Icons.auto_awesome, color: Colors.white, size: 44),
    ),
  );
}
