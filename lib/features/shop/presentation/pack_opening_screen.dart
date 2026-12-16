import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  bool _torn = false;

  /// Posición de la carta de arriba en el mazo (según el orden de reparto).
  int _current = 0;

  /// Si la carta de arriba ya se dio vuelta.
  bool _topRevealed = false;
  DateTime _revealedAt = DateTime.now();

  /// Si ya se mostraron todas y toca el resumen.
  bool _summary = false;

  /// Después de abrir el sobre: sale la luz y las cartas vuelan a su lugar.
  late final AnimationController _flight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void dispose() {
    _flight.dispose();
    super.dispose();
  }

  void _onTorn() {
    if (_torn) return;
    HapticFeedback.lightImpact();
    setState(() => _torn = true);
    if (AppMotion.reduced(context)) {
      _flight.value = 1;
    } else {
      _flight.forward();
    }
  }

  /// Orden de reparto: de la carta más común a la más rara, así la mejor
  /// queda para el final.
  List<int> _order(CardCatalog catalog) {
    int rank(int i) {
      final card = catalog.byId(widget.cardIds[i])?.card;
      if (card == null) return -1;
      return rarityOfCard(card)?.index ?? 99;
    }

    final order = [for (var i = 0; i < widget.cardIds.length; i++) i];
    order.sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      return byRank != 0 ? byRank : a.compareTo(b);
    });
    return order;
  }

  /// Toque o deslizamiento sobre la carta de arriba: primero la da vuelta y,
  /// ya revelada, la manda al costado para mostrar la siguiente. Las raras
  /// hacen una pausa para lucir su brillo.
  void _advance(CardCatalog catalog, List<String> ids) {
    if (!_torn || _summary) return;
    if (!_topRevealed) {
      HapticFeedback.lightImpact();
      setState(() {
        _topRevealed = true;
        _revealedAt = DateTime.now();
      });
      return;
    }
    final card = catalog.byId(ids[_current])?.card;
    final rare = card != null && (rarityOfCard(card)?.index ?? 99) >= 2;
    final pause = Duration(milliseconds: rare ? 900 : 350);
    if (DateTime.now().difference(_revealedAt) < pause) return;
    HapticFeedback.lightImpact();
    setState(() {
      if (_current + 1 >= ids.length) {
        _summary = true;
      } else {
        _current++;
        _topRevealed = false;
      }
    });
  }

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
    final cardHeight = min(230.0, MediaQuery.sizeOf(context).height * 0.36);

    return catalog.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Text('Could not load cards: $error'),
      data: (catalog) => _content(catalog, cardHeight),
    );
  }

  Widget _content(CardCatalog catalog, double cardHeight) {
    final order = _order(catalog);
    final ids = [for (final i in order) widget.cardIds[i]];
    final count = ids.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _summary
              ? '\u{1F389} PACK OPENED SUCCESSFULLY!'
              : _torn
              ? 'Tap the card to flip it, then swipe it away'
              : 'Drag across the top of the pack to tear it open',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: _summary ? AppColors.success : AppColors.lavender,
          ),
        ),
        const SizedBox(height: 4),
        // Contador de cartas, como 3/5.
        SizedBox(
          height: 22,
          child: _torn && !_summary
              ? Text(
                  '${_current + 1}/$count',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.lavender,
                  ),
                )
              : null,
        ),
        const SizedBox(height: 8),
        if (_summary)
          _Stage(
            cardIds: ids,
            catalog: catalog,
            cardHeight: cardHeight,
            flight: const AlwaysStoppedAnimation<double>(1),
            torn: true,
            glow: _bestColor(catalog),
            revealed: {for (var i = 0; i < count; i++) i},
            onTorn: () {},
            onFlip: (_) {},
          )
        else
          _StackStage(
            cardIds: ids,
            catalog: catalog,
            cardHeight: cardHeight,
            flight: _flight,
            torn: _torn,
            glow: _bestColor(catalog),
            current: _current,
            topRevealed: _topRevealed,
            onTorn: _onTorn,
            onAdvance: () => _advance(catalog, ids),
          ),
        if (_torn && !_summary)
          Align(
            child: TextButton(
              onPressed: () => setState(() {
                _summary = true;
                _topRevealed = true;
              }),
              child: const Text('Reveal all'),
            ),
          ),
        if (_summary) ...[
          const SizedBox(height: 16),
          RaritySummary(cards: [for (final id in ids) catalog.byId(id)!.card]),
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
    );
  }
}

/// Escenario de la apertura: el sobre sellado y, una vez cortado, el mazo de
/// cartas que sube desde adentro. La carta de arriba se da vuelta al tocarla
/// y se manda al costado deslizándola.
class _StackStage extends StatelessWidget {
  const _StackStage({
    required this.cardIds,
    required this.catalog,
    required this.cardHeight,
    required this.flight,
    required this.torn,
    required this.glow,
    required this.current,
    required this.topRevealed,
    required this.onTorn,
    required this.onAdvance,
  });

  final List<String> cardIds;
  final CardCatalog catalog;
  final double cardHeight;
  final Animation<double> flight;
  final bool torn;
  final Color glow;
  final int current;
  final bool topRevealed;
  final VoidCallback onTorn;
  final VoidCallback onAdvance;

  @override
  Widget build(BuildContext context) {
    final stageHeight = cardHeight * 1.5 + 30;
    final packHeight = max(120.0, stageHeight - 30);
    return SizedBox(
      height: stageHeight,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          // Brillo del color de la mejor carta al abrirse.
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: flight,
                builder: (context, _) {
                  final k = sin(pi * (flight.value / 0.8).clamp(0.0, 1.0));
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        radius: 0.75,
                        colors: [
                          glow.withValues(alpha: 0.45 * k),
                          glow.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          // El sobre vacío se hunde y se desvanece cuando salen las cartas.
          AnimatedBuilder(
            animation: flight,
            builder: (context, child) {
              final t = flight.value;
              final k = ((t - 0.35) / 0.4).clamp(0.0, 1.0);
              if (k >= 1) return const SizedBox.shrink();
              return Opacity(
                opacity: 1 - k,
                child: Transform.translate(
                  offset: Offset(0, 70 * Curves.easeIn.transform(k)),
                  child: child,
                ),
              );
            },
            child: IgnorePointer(
              ignoring: torn,
              child: TearablePack(
                key: const ValueKey('pack-sealed'),
                height: packHeight,
                glow: glow,
                onTorn: onTorn,
              ),
            ),
          ),
          if (torn)
            AnimatedBuilder(
              animation: flight,
              builder: (context, child) {
                // Las cartas suben desde el sobre abierto y se acomodan.
                final t = Curves.easeOutCubic.transform(
                  (flight.value / 0.6).clamp(0.0, 1.0),
                );
                return Opacity(
                  opacity: (t * 3).clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, (1 - t) * cardHeight * 0.9),
                    child: child,
                  ),
                );
              },
              child: _CardStack(
                cardIds: cardIds,
                catalog: catalog,
                cardHeight: cardHeight,
                current: current,
                topRevealed: topRevealed,
                onAdvance: onAdvance,
              ),
            ),
        ],
      ),
    );
  }
}

/// El mazo de cartas: la de arriba se puede tocar o deslizar; las de abajo
/// asoman un poco. Al mandar una al costado, sale volando y se desvanece.
class _CardStack extends StatefulWidget {
  const _CardStack({
    required this.cardIds,
    required this.catalog,
    required this.cardHeight,
    required this.current,
    required this.topRevealed,
    required this.onAdvance,
  });

  final List<String> cardIds;
  final CardCatalog catalog;
  final double cardHeight;
  final int current;
  final bool topRevealed;
  final VoidCallback onAdvance;

  @override
  State<_CardStack> createState() => _CardStackState();
}

class _CardStackState extends State<_CardStack> {
  final List<({int id, double dir})> _leaving = [];
  int _nextId = 0;
  final Map<int, int> _leavingIndex = {};

  @override
  void didUpdateWidget(_CardStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.current > oldWidget.current) {
      final id = _nextId++;
      _leavingIndex[id] = oldWidget.current;
      _leaving.add((id: id, dir: id.isEven ? 1.0 : -1.0));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cardHeight = widget.cardHeight;
    final width = cardHeight * cardAspectRatio;
    final remaining = widget.cardIds.length - widget.current;
    final behind = min(2, remaining - 1);
    return SizedBox(
      width: width * 1.1,
      height: cardHeight + 20,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          for (var d = behind; d >= 1; d--)
            Transform.translate(
              offset: Offset(0, -d * 7.0),
              child: Transform.scale(
                scale: 1 - d * 0.045,
                child: FlipRevealCard(
                  animation: const AlwaysStoppedAnimation<double>(0),
                  card: widget.catalog
                      .byId(widget.cardIds[widget.current + d])!
                      .card,
                  catalog: widget.catalog,
                  height: cardHeight,
                ),
              ),
            ),
          for (final leaving in _leaving)
            _FlickOut(
              key: ValueKey('flick-${leaving.id}'),
              dir: leaving.dir,
              distance: width * 2,
              onDone: () => setState(() {
                _leaving.remove(leaving);
                _leavingIndex.remove(leaving.id);
              }),
              child: FlipRevealCard(
                animation: const AlwaysStoppedAnimation<double>(1),
                card: widget.catalog
                    .byId(widget.cardIds[_leavingIndex[leaving.id]!])!
                    .card,
                catalog: widget.catalog,
                height: cardHeight,
              ),
            ),
          if (remaining > 0)
            GestureDetector(
              key: ValueKey('stack-top-${widget.current}'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.onAdvance,
              onHorizontalDragEnd: (details) {
                if ((details.primaryVelocity ?? 0).abs() > 200) {
                  widget.onAdvance();
                }
              },
              child: _FlipCard(
                key: ValueKey('pack-card-${widget.current}'),
                card: widget.catalog.byId(widget.cardIds[widget.current])!.card,
                catalog: widget.catalog,
                height: cardHeight,
                revealed: widget.topRevealed,
                onTap: widget.onAdvance,
              ),
            ),
        ],
      ),
    );
  }
}

/// Manda una carta al costado: se desliza girando y se desvanece.
class _FlickOut extends StatefulWidget {
  const _FlickOut({
    super.key,
    required this.dir,
    required this.distance,
    required this.onDone,
    required this.child,
  });

  final double dir;
  final double distance;
  final VoidCallback onDone;
  final Widget child;

  @override
  State<_FlickOut> createState() => _FlickOutState();
}

class _FlickOutState extends State<_FlickOut>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onDone();
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = Curves.easeIn.transform(_controller.value);
        return IgnorePointer(
          child: Opacity(
            opacity: 1 - t,
            child: Transform.translate(
              offset: Offset(widget.dir * widget.distance * t, -30 * t),
              child: Transform.rotate(
                angle: widget.dir * 0.5 * t,
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// El escenario: el sobre sellado en el centro y, debajo, el lugar de cada
/// carta. Las cartas se reparten en filas centradas que caben en el ancho
/// disponible, sin encimarse, y vuelan desde el sobre hasta su lugar.
class _Stage extends StatelessWidget {
  const _Stage({
    required this.cardIds,
    required this.catalog,
    required this.cardHeight,
    required this.flight,
    required this.torn,
    required this.glow,
    required this.revealed,
    required this.onTorn,
    required this.onFlip,
  });

  final List<String> cardIds;
  final CardCatalog catalog;
  final double cardHeight;
  final Animation<double> flight;
  final bool torn;
  final Color glow;
  final Set<int> revealed;
  final VoidCallback onTorn;
  final ValueChanged<int> onFlip;

  /// Espacio extra bajo cada carta para el nombre de su Rarity.
  static const _labelSpace = 34.0;
  static const _gap = 14.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 640.0;
        final count = cardIds.length;
        // Si no caben en el ancho, se achican en vez de encimarse.
        final cardWidth = cardHeight * cardAspectRatio;
        final perRow = max(1, ((width + _gap) / (cardWidth + _gap)).floor());
        final cols = min(count, perRow);
        final rows = (count / cols).ceil();
        final cell = cardHeight + _labelSpace;
        final gridHeight = rows * cell + (rows - 1) * _gap;
        // El sobre es grande: el escenario tiene al menos su alto.
        final stageHeight = max(gridHeight, cardHeight * 1.5 + 30);
        final gridTop = (stageHeight - gridHeight) / 2;
        final center = Offset(width / 2, stageHeight / 2);
        final packHeight = max(120.0, stageHeight - 30);

        Offset slot(int i) {
          final row = i ~/ cols;
          final inRow = row == rows - 1 ? count - row * cols : cols;
          final left =
              (width - (inRow * cardWidth + (inRow - 1) * _gap)) / 2 +
              (i - row * cols) * (cardWidth + _gap);
          return Offset(left, gridTop + row * (cell + _gap));
        }

        return SizedBox(
          width: width,
          height: stageHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Un solo brillo del color de la mejor carta, que se enciende
              // cuando se abre el sobre.
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: flight,
                    builder: (context, _) {
                      final t = flight.value;
                      final k = sin(pi * (t / 0.6).clamp(0.0, 1.0));
                      return DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            radius: 0.75,
                            colors: [
                              glow.withValues(alpha: 0.5 * k),
                              glow.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              for (var i = 0; i < count; i++)
                Positioned(
                  left: slot(i).dx,
                  top: slot(i).dy,
                  width: cardWidth,
                  height: cell,
                  child: IgnorePointer(
                    ignoring: !torn,
                    child: _FlyIn(
                      animation: flight,
                      index: i,
                      count: count,
                      cardHeight: cardHeight,
                      from:
                          center - (slot(i) + Offset(cardWidth / 2, cell / 2)),
                      child: _FlipCard(
                        key: ValueKey('pack-card-$i'),
                        card: catalog.byId(cardIds[i])!.card,
                        catalog: catalog,
                        height: cardHeight,
                        revealed: revealed.contains(i),
                        onTap: () => onFlip(i),
                      ),
                    ),
                  ),
                ),
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: flight,
                  builder: (context, child) {
                    final t = flight.value;
                    // Cuando el sobre ya se abrió, se hunde y se desvanece.
                    if (t >= 0.22) return const SizedBox.shrink();
                    final k = (t / 0.22).clamp(0.0, 1.0);
                    return Opacity(
                      opacity: 1 - k,
                      child: Transform.translate(
                        offset: Offset(0, 40 * k),
                        child: child,
                      ),
                    );
                  },
                  child: IgnorePointer(
                    ignoring: torn,
                    child: Center(
                      child: TearablePack(
                        key: const ValueKey('pack-sealed'),
                        height: packHeight,
                        glow: glow,
                        onTorn: onTorn,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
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

/// Lanza una carta desde el sobre hasta su lugar, en 3D: sale inclinada hacia
/// el que mira, describe un arco, cae con rebote y se endereza. Debajo lleva
/// su sombra en el piso, que se agranda al apoyarse. Cada carta sale un poco
/// después de la anterior, en abanico.
class _FlyIn extends StatelessWidget {
  const _FlyIn({
    required this.animation,
    required this.index,
    required this.count,
    required this.cardHeight,
    required this.from,
    required this.child,
  });

  final Animation<double> animation;
  final int index;
  final int count;
  final double cardHeight;

  /// Desplazamiento desde el lugar de la carta hasta el centro del sobre.
  final Offset from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final start = 0.1 + 0.09 * index;
    final end = min(1.0, start + 0.5);
    final window = Interval(start, end);
    // Abanico: las de los costados salen más giradas.
    final fan = (index - (count - 1) / 2) * 0.28;
    final width = cardHeight * cardAspectRatio;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = window.transform(animation.value);
        // Ya aterrizó: se muestra tal cual, sin transformaciones, para que
        // todas las cartas queden del mismo tamaño y sin encimarse.
        if (animation.value >= end) {
          return Align(
            alignment: Alignment.topCenter,
            child: SizedBox(width: width, height: cardHeight, child: child),
          );
        }
        final across = Curves.easeOutCubic.transform(t);
        final drop = Curves.bounceOut.transform(t);
        final arc = 70 * sin(pi * across) * (1 - t);
        final pop = Curves.easeOutBack.transform(t);
        final matrix = Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..translateByDouble(
            from.dx * (1 - across),
            from.dy * (1 - drop) - arc,
            0,
            1,
          )
          ..rotateX(-0.9 * (1 - across))
          ..rotateZ(fan * (1 - across))
          ..scaleByDouble(0.35 + 0.65 * pop, 0.35 + 0.65 * pop, 1, 1);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // Sombra en el piso: crece y se oscurece al apoyarse.
            Positioned(
              left: width * 0.1,
              width: width * 0.8,
              top: cardHeight - 10,
              height: 16,
              child: Opacity(
                opacity: (t * 1.4).clamp(0.0, 1.0),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(40),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.5 * drop),
                        blurRadius: 16,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Opacity(
              opacity: (t * 8).clamp(0.0, 1.0),
              child: Transform(
                alignment: Alignment.center,
                transform: matrix,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: width,
                    height: cardHeight,
                    child: child,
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
