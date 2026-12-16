import 'dart:math';
import 'dart:ui';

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

/// Apertura de un sobre a pantalla completa, al estilo de los TCG móviles
/// (CU-11): el sobre grande se corta con un deslizamiento, las cartas suben
/// desde adentro, la de arriba aparece de frente y se manda al costado
/// deslizándola para ver la siguiente. Al final, el resumen con todas las
/// cartas.
///
/// Las cartas ya están en la colección cuando se muestra esta vista. Hay que
/// darle toda la pantalla (por ejemplo con [PackTakeover]).
class PackOpeningView extends ConsumerStatefulWidget {
  /// Crea la vista para las cartas [cardIds] del sobre. Sin [onBuyAnother]
  /// no muestra el botón de comprar otro sobre.
  const PackOpeningView({
    super.key,
    required this.cardIds,
    required this.onDone,
    this.onBuyAnother,
    this.error,
    this.heading,
    this.doneLabel = 'Done & Return to Deck',
    this.skipLabel = 'Reveal all',
    this.openButtonLabel,
  });

  /// Título opcional sobre el sobre, por ejemplo "Starter Loot".
  final String? heading;

  /// Texto del botón que cierra la apertura.
  final String doneLabel;

  /// Texto del botón que muestra todas las cartas de una vez.
  final String skipLabel;

  /// Si no es `null`, un botón con este texto abre el sobre sin arrastrar.
  final String? openButtonLabel;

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

  /// Si se pidió abrir el sobre con el botón en vez de arrastrar.
  bool _tearNow = false;

  /// Posición de la carta de arriba en el mazo (según el orden de reparto).
  int _current = 0;

  /// Desde cuándo se puede mandar al costado la carta de arriba.
  DateTime _readyAt = DateTime.now();

  /// Si ya se mostraron todas y toca el resumen.
  bool _summary = false;

  /// Después de cortar el sobre: las cartas suben y el sobre se va.
  late final AnimationController _flight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );

  @override
  void dispose() {
    _flight.dispose();
    super.dispose();
  }

  void _onTorn() {
    if (_torn) return;
    HapticFeedback.lightImpact();
    setState(() {
      _torn = true;
      _readyAt = DateTime.now().add(const Duration(milliseconds: 2200));
    });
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

  bool _isRare(CardCatalog catalog, String id) {
    final card = catalog.byId(id)?.card;
    return card != null && (rarityOfCard(card)?.index ?? 99) >= 2;
  }

  /// Manda al costado la carta de arriba. Las raras hacen una pausa para
  /// lucir su brillo antes de poder pasarlas. Devuelve si se pudo.
  bool _advance(CardCatalog catalog, List<String> ids) {
    if (!_torn || _summary) return false;
    if (DateTime.now().isBefore(_readyAt)) return false;
    HapticFeedback.lightImpact();
    setState(() {
      if (_current + 1 >= ids.length) {
        _summary = true;
      } else {
        _current++;
        final rare = _isRare(catalog, ids[_current]);
        _readyAt = DateTime.now().add(
          Duration(milliseconds: rare ? 1700 : 900),
        );
      }
    });
    return true;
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
    return catalog.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('Could not load cards: $error')),
      data: _content,
    );
  }

  Widget _content(CardCatalog catalog) {
    final order = _order(catalog);
    final ids = [for (final i in order) widget.cardIds[i]];
    final count = ids.length;
    final glow = _bestColor(catalog);
    final theme = Theme.of(context);

    final title = _summary
        ? '\u{1F389} PACK OPENED SUCCESSFULLY!'
        : _torn
        ? 'Swipe the card away to see the next one'
        : 'Drag across the top of the pack to tear it open';

    return Stack(
      fit: StackFit.expand,
      children: [
        // Fondo oscuro que desenfoca lo que hay detrás.
        ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, 0.1),
                  radius: 1.1,
                  colors: [
                    Color.alphaBlend(
                      glow.withValues(alpha: 0.16),
                      const Color(0xF2140B2E),
                    ),
                    const Color(0xF5070312),
                  ],
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Column(
            children: [
              if (widget.heading != null && !_summary)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    widget.heading!,
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
              SizedBox(
                height: 64,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: _summary
                                ? AppColors.success
                                : AppColors.lavender,
                          ),
                        ),
                        if (_torn && !_summary)
                          Text(
                            '${_current + 1}/$count',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                      ],
                    ),
                    if (_torn && !_summary)
                      Positioned(
                        right: 16,
                        child: TextButton(
                          onPressed: () => setState(() => _summary = true),
                          child: Text(widget.skipLabel),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: _summary
                    ? _SummaryGrid(ids: ids, catalog: catalog)
                    : _PackStage(
                        ids: ids,
                        catalog: catalog,
                        flight: _flight,
                        torn: _torn,
                        glow: glow,
                        current: _current,
                        tearNow: _tearNow,
                        onTorn: _onTorn,
                        onAdvance: () => _advance(catalog, ids),
                      ),
              ),
              if (!_torn && widget.openButtonLabel != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: GradientButton(
                    onPressed: _tearNow
                        ? null
                        : () => setState(() => _tearNow = true),
                    child: Text(widget.openButtonLabel!),
                  ),
                ),
              if (_summary)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RaritySummary(
                        cards: [for (final id in ids) catalog.byId(id)!.card],
                      ),
                      const SizedBox(height: 12),
                      if (widget.error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            widget.error!,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.error,
                            ),
                          ),
                        ),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 16,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (widget.onBuyAnother != null)
                            GradientButton(
                              onPressed: widget.onBuyAnother,
                              style: GradientButtonStyle.secondary,
                              child: const Text('Buy Another Pack'),
                            ),
                          TextButton(
                            onPressed: widget.onDone,
                            child: Text(widget.doneLabel),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Muestra [takeover] (la apertura del sobre) sobre toda la pantalla, por
/// encima de la ventana que la contiene, mientras [open] sea verdadero.
class PackTakeover extends StatefulWidget {
  /// Crea el contenedor: [child] es lo que se ve normalmente.
  const PackTakeover({
    super.key,
    required this.open,
    required this.takeover,
    required this.child,
  });

  /// Si se muestra la apertura.
  final bool open;

  /// La apertura a pantalla completa.
  final Widget takeover;

  /// Contenido normal.
  final Widget child;

  @override
  State<PackTakeover> createState() => _PackTakeoverState();
}

class _PackTakeoverState extends State<PackTakeover> {
  final _controller = OverlayPortalController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void didUpdateWidget(PackTakeover oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  void _sync() {
    if (!mounted) return;
    if (widget.open && !_controller.isShowing) {
      _controller.show();
    } else if (!widget.open && _controller.isShowing) {
      _controller.hide();
    }
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      overlayLocation: OverlayChildLocation.rootOverlay,
      controller: _controller,
      overlayChildBuilder: (context) => Positioned.fill(
        child: Material(
          type: MaterialType.transparency,
          child: widget.takeover,
        ),
      ),
      child: widget.child,
    );
  }
}

/// El escenario: el sobre grande y, una vez cortado, el mazo de cartas que
/// sube desde adentro por detrás del frente del sobre; luego el sobre cae y
/// el mazo crece hasta su tamaño.
class _PackStage extends StatelessWidget {
  const _PackStage({
    required this.ids,
    required this.catalog,
    required this.flight,
    required this.torn,
    required this.glow,
    required this.current,
    required this.tearNow,
    required this.onTorn,
    required this.onAdvance,
  });

  final bool tearNow;
  final List<String> ids;
  final CardCatalog catalog;
  final Animation<double> flight;
  final bool torn;
  final Color glow;
  final int current;
  final VoidCallback onTorn;
  final bool Function() onAdvance;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final cardHeight = max(
          120.0,
          min((h - 56) * 0.96, (w * 0.8) / cardAspectRatio),
        );
        final cardWidth = cardHeight * cardAspectRatio;
        final packHeight = max(
          160.0,
          min(h * 0.94 - 24, (w * 0.8) / packAspect),
        );
        final packWidth = packHeight * packAspect;
        // Escala con la que el mazo cabe dentro del sobre.
        final startScale = ((packWidth * 0.78) / cardWidth).clamp(0.2, 1.0);
        final topCard = catalog.byId(ids[current])?.card;
        final topRare =
            topCard != null && (rarityOfCard(topCard)?.index ?? 99) >= 2;

        return Stack(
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
                          radius: 0.7,
                          colors: [
                            glow.withValues(alpha: 0.55 * k),
                            glow.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            // Estallido de luz cuando sale una carta rara.
            if (torn && topRare)
              Positioned.fill(
                child: IgnorePointer(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey('burst-$current'),
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 1500),
                    builder: (context, v, _) {
                      final k = sin(pi * v) * 0.7 + 0.3 * (1 - v);
                      return DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            radius: 0.45 + 0.35 * v,
                            colors: [
                              accentOfCard(topCard).withValues(alpha: 0.6 * k),
                              accentOfCard(topCard).withValues(alpha: 0),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            // Las cartas: salen por arriba del sobre (que va por delante) y
            // después bajan al centro y crecen.
            if (torn)
              AnimatedBuilder(
                animation: flight,
                builder: (context, child) {
                  final t = flight.value;
                  final rise = Curves.easeOutCubic.transform(
                    (t / 0.32).clamp(0.0, 1.0),
                  );
                  final settle = Curves.easeInOutCubic.transform(
                    ((t - 0.4) / 0.5).clamp(0.0, 1.0),
                  );
                  final scale = startScale + (1 - startScale) * settle;
                  final dy = -packHeight * 0.4 * rise * (1 - settle);
                  return Transform.translate(
                    offset: Offset(0, dy),
                    child: Transform.scale(scale: scale, child: child),
                  );
                },
                child: AnimatedBuilder(
                  animation: flight,
                  builder: (context, _) => _CardStack(
                    ids: ids,
                    catalog: catalog,
                    cardHeight: cardHeight,
                    current: current,
                    faceUp: flight.value >= 0.8,
                    onAdvance: onAdvance,
                  ),
                ),
              ),
            // El sobre: se corta y, cuando las cartas ya salieron, cae.
            AnimatedBuilder(
              animation: flight,
              builder: (context, child) {
                final t = flight.value;
                final drop = Curves.easeIn.transform(
                  ((t - 0.3) / 0.4).clamp(0.0, 1.0),
                );
                if (drop >= 1) return const SizedBox.shrink();
                return Opacity(
                  opacity: (1 - drop * 0.8).clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, packHeight * 1.1 * drop),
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
                  tearNow: tearNow,
                  onTorn: onTorn,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// El mazo de cartas: la de arriba se ve de frente y sigue al dedo; al
/// soltarla lejos o con impulso sale volando al costado. Las de abajo asoman
/// un poco, boca abajo.
class _CardStack extends StatefulWidget {
  const _CardStack({
    required this.ids,
    required this.catalog,
    required this.cardHeight,
    required this.current,
    required this.faceUp,
    required this.onAdvance,
  });

  final List<String> ids;
  final CardCatalog catalog;
  final double cardHeight;
  final int current;

  /// Si la carta de arriba ya se muestra de frente.
  final bool faceUp;

  /// Pide pasar a la siguiente carta; devuelve si se pudo.
  final bool Function() onAdvance;

  @override
  State<_CardStack> createState() => _CardStackState();
}

class _CardStackState extends State<_CardStack> {
  final List<({int id, int index, double dir, double startDx})> _leaving = [];
  int _nextId = 0;
  double _dx = 0;
  bool _dragging = false;
  double _pendingDir = 1;
  double _pendingDx = 0;

  @override
  void didUpdateWidget(_CardStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.current > oldWidget.current) {
      _leaving.add((
        id: _nextId++,
        index: oldWidget.current,
        dir: _pendingDir,
        startDx: _pendingDx,
      ));
      _pendingDir = _nextId.isEven ? 1 : -1;
      _pendingDx = 0;
      _dx = 0;
      _dragging = false;
    }
  }

  void _tryAdvance({required double dir, required double dx}) {
    _pendingDir = dir;
    _pendingDx = dx;
    if (!widget.onAdvance()) {
      setState(() {
        _dx = 0;
        _dragging = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cardHeight = widget.cardHeight;
    final width = cardHeight * cardAspectRatio;
    final remaining = widget.ids.length - widget.current;
    final behind = min(2, remaining - 1);
    return SizedBox(
      width: width * 1.2,
      height: cardHeight + 40,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          for (var d = behind; d >= 1; d--)
            Transform.translate(
              offset: Offset(0, -d * 14.0),
              child: Transform.scale(
                scale: 1 - d * 0.06,
                child: FlipRevealCard(
                  animation: const AlwaysStoppedAnimation<double>(0),
                  card: widget.catalog
                      .byId(widget.ids[widget.current + d])!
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
              startDx: leaving.startDx,
              distance: width * 2.2,
              onDone: () => setState(() => _leaving.remove(leaving)),
              child: FlipRevealCard(
                animation: const AlwaysStoppedAnimation<double>(1),
                card: widget.catalog.byId(widget.ids[leaving.index])!.card,
                catalog: widget.catalog,
                height: cardHeight,
              ),
            ),
          if (remaining > 0)
            TweenAnimationBuilder<double>(
              key: ValueKey('drag-${widget.current}'),
              tween: Tween<double>(end: _dx),
              duration: _dragging
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              builder: (context, dx, child) => Transform.translate(
                offset: Offset(dx, -dx.abs() * 0.04),
                child: Transform.rotate(angle: dx / width * 0.4, child: child),
              ),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _tryAdvance(dir: 1, dx: 0),
                onHorizontalDragStart: (_) => setState(() => _dragging = true),
                onHorizontalDragUpdate: (details) =>
                    setState(() => _dx += details.delta.dx),
                onHorizontalDragEnd: (details) {
                  final velocity = details.primaryVelocity ?? 0;
                  if (_dx.abs() > width * 0.25 || velocity.abs() > 500) {
                    final dir = (_dx.abs() > 8 ? _dx : velocity) < 0
                        ? -1.0
                        : 1.0;
                    _tryAdvance(dir: dir, dx: _dx);
                  } else {
                    setState(() {
                      _dx = 0;
                      _dragging = false;
                    });
                  }
                },
                child: _FlipCard(
                  key: ValueKey('pack-card-${widget.current}'),
                  card: widget.catalog.byId(widget.ids[widget.current])!.card,
                  catalog: widget.catalog,
                  height: cardHeight,
                  revealed: widget.faceUp,
                  onTap: () {},
                ),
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
    required this.startDx,
    required this.distance,
    required this.onDone,
    required this.child,
  });

  final double dir;
  final double startDx;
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
    duration: const Duration(milliseconds: 420),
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
        final dx = widget.startDx + widget.dir * widget.distance * t;
        return IgnorePointer(
          child: Opacity(
            opacity: 1 - t * t,
            child: Transform.translate(
              offset: Offset(dx, -40 * t),
              child: Transform.rotate(
                angle: widget.dir * 0.6 * t + widget.startDx / 600,
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Resumen a pantalla completa: todas las cartas, lo más grandes que quepan.
class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({required this.ids, required this.catalog});

  final List<String> ids;
  final CardCatalog catalog;

  static const _label = 34.0;
  static const _gap = 16.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth - 32;
        final h = constraints.maxHeight - 8;
        var cardHeight = 70.0;
        for (var ch = min(h - _label, 420.0); ch >= 70; ch -= 6) {
          final cw = ch * cardAspectRatio;
          final perRow = max(1, ((w + _gap) / (cw + _gap)).floor());
          final rows = (ids.length / perRow).ceil();
          if (rows * (ch + _label) + (rows - 1) * _gap <= h) {
            cardHeight = ch;
            break;
          }
        }
        return Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: _gap,
            runSpacing: _gap,
            children: [
              for (var i = 0; i < ids.length; i++)
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: Duration(milliseconds: 380 + 90 * i),
                  curve: Curves.easeOutBack,
                  builder: (context, v, child) => Opacity(
                    opacity: v.clamp(0.0, 1.0),
                    child: Transform.scale(scale: 0.6 + 0.4 * v, child: child),
                  ),
                  child: SizedBox(
                    key: ValueKey('pack-card-$i'),
                    height: cardHeight + _label,
                    child: FlipRevealCard(
                      animation: const AlwaysStoppedAnimation<double>(1),
                      card: catalog.byId(ids[i])!.card,
                      catalog: catalog,
                      height: cardHeight,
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
