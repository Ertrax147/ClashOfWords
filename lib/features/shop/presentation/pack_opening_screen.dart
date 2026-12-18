import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/layout/screen_size.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/widgets/game_ui.dart';
import '../../catalog/catalog_providers.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../match/presentation/widgets/card_view.dart';
import '../../../core/theme/rarity_colors.dart';
import 'pack_effects.dart';
import 'reveal_widgets.dart';

export 'reveal_widgets.dart' show rarityGlow;

/// Apertura de un sobre a pantalla completa, al estilo de los TCG móviles
/// (CU-11): el sobre grande se corta deslizando el dedo por la tira de
/// arriba, las cartas salen y se muestran.
///
/// Con pocas cartas (un sobre de la tienda) la de arriba se ve de frente y se
/// pasa deslizándola, con el mazo asomando detrás. Con muchas (el mazo
/// inicial) las cartas salen en cascada boca abajo a una grilla, las comunes
/// se dan vuelta juntas y solo las raras, una por una, se muestran con foco
/// de luz. Al final, el resumen con todas las cartas.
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

  /// Si no es `null`, un botón pequeño con este texto abre el sobre sin
  /// deslizar, como alternativa.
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

/// Desde cuántas cartas se usa la cascada en vez de pasarlas una a una.
const _bulkFrom = 7;

enum _BulkStage { sealed, dealing, wave, spotlight }

class _PackOpeningViewState extends ConsumerState<PackOpeningView>
    with TickerProviderStateMixin {
  bool _torn = false;

  /// Si se pidió abrir el sobre con el botón en vez de deslizar.
  bool _tearNow = false;

  /// Posición de la carta de arriba en el mazo (según el orden de reparto).
  int _current = 0;

  /// Desde cuándo se puede mandar al costado la carta de arriba.
  DateTime _readyAt = DateTime.now();

  /// Si ya se mostraron todas y toca el resumen.
  bool _summary = false;

  // Cascada (muchas cartas).
  _BulkStage _stage = _BulkStage.sealed;
  int _spot = 0;
  final Set<int> _spotDone = {};
  List<int> _rares = const [];
  List<int> _commons = const [];

  bool get _bulk => widget.cardIds.length >= _bulkFrom;

  /// Después de cortar el sobre: las cartas salen y el sobre se va.
  late final AnimationController _flight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );

  /// Cascada de cartas hacia la grilla.
  late final AnimationController _deal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  /// Ola que da vuelta las comunes.
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  static const _dealStagger = 50;
  static const _dealCard = 650;
  static const _waveStagger = 32;
  static const _waveCard = 650;

  @override
  void initState() {
    super.initState();
    _deal.addStatusListener((status) {
      if (status == AnimationStatus.completed &&
          mounted &&
          !_summary &&
          _stage == _BulkStage.dealing) {
        _startWave();
      }
    });
    _wave.addStatusListener((status) {
      if (status == AnimationStatus.completed &&
          mounted &&
          !_summary &&
          _stage == _BulkStage.wave) {
        _startSpotlight();
      }
    });
  }

  @override
  void dispose() {
    _flight.dispose();
    _deal.dispose();
    _wave.dispose();
    super.dispose();
  }

  void _onTorn() {
    if (_torn) return;
    HapticFeedback.lightImpact();
    final reduced = AppMotion.reduced(context);
    setState(() {
      _torn = true;
      _readyAt = DateTime.now().add(const Duration(milliseconds: 1900));
      if (_bulk) _stage = _BulkStage.dealing;
    });
    if (reduced) {
      _flight.value = 1;
      if (_bulk) {
        _deal.value = 1;
        _wave.value = 1;
        _startSpotlight();
      }
      return;
    }
    _flight.forward();
    if (_bulk) {
      final n = widget.cardIds.length;
      _deal.duration = Duration(
        milliseconds: _dealStagger * (n - 1) + _dealCard,
      );
      _deal.forward();
    }
  }

  void _startWave() {
    final commons = max(1, _commons.length);
    _wave.duration = Duration(
      milliseconds: _waveStagger * (commons - 1) + _waveCard,
    );
    setState(() => _stage = _BulkStage.wave);
    _wave.forward(from: 0);
  }

  void _startSpotlight() {
    if (_rares.isEmpty) {
      setState(() => _summary = true);
      return;
    }
    setState(() {
      _stage = _BulkStage.spotlight;
      _spot = 0;
      _readyAt = DateTime.now().add(const Duration(milliseconds: 1200));
    });
  }

  /// Rango de una carta: 0 a 4 por Rarity, 99 para un Initial Effect.
  int _rank(CardCatalog catalog, String id) {
    final card = catalog.byId(id)?.card;
    if (card == null) return -1;
    return rarityOfCard(card)?.index ?? 99;
  }

  /// Orden de reparto: de la carta más común a la más rara, así la mejor
  /// queda para el final.
  List<int> _order(CardCatalog catalog) {
    final order = [for (var i = 0; i < widget.cardIds.length; i++) i];
    order.sort((a, b) {
      final byRank = _rank(
        catalog,
        widget.cardIds[a],
      ).compareTo(_rank(catalog, widget.cardIds[b]));
      return byRank != 0 ? byRank : a.compareTo(b);
    });
    return order;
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
        final rare = _rank(catalog, ids[_current]) >= 2;
        _readyAt = DateTime.now().add(Duration(milliseconds: rare ? 700 : 250));
      }
    });
    return true;
  }

  /// Pasa a la siguiente carta rara de la cascada.
  bool _advanceSpot() {
    if (_stage != _BulkStage.spotlight || _summary) return false;
    if (DateTime.now().isBefore(_readyAt)) return false;
    HapticFeedback.lightImpact();
    setState(() {
      _spotDone.add(_rares[_spot]);
      _spot++;
      if (_spot >= _rares.length) {
        _summary = true;
      } else {
        _readyAt = DateTime.now().add(const Duration(milliseconds: 1200));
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

  String _title() {
    if (_summary) return '\u{1F389} PACK OPENED SUCCESSFULLY!';
    if (!_torn) return 'Drag across the top of the pack to tear it open';
    // En la tienda la pista va abajo, bajo el mazo.
    if (!_bulk) return '';
    return switch (_stage) {
      _BulkStage.sealed || _BulkStage.dealing => 'Here come your cards!',
      _BulkStage.wave => 'Flipping the common cards…',
      _BulkStage.spotlight => '',
    };
  }

  Widget _content(CardCatalog catalog) {
    final order = _order(catalog);
    final ids = [for (final i in order) widget.cardIds[i]];
    final count = ids.length;
    _rares = [
      for (var i = 0; i < count; i++)
        if (_rank(catalog, ids[i]) >= 2) i,
    ];
    _commons = [
      for (var i = 0; i < count; i++)
        if (_rank(catalog, ids[i]) < 2) i,
    ];
    final glow = _bestColor(catalog);
    final theme = Theme.of(context);
    final inSpotlight = _bulk && _stage == _BulkStage.spotlight && !_summary;
    // En un celular el alto es poco: los títulos se achican para dejarle
    // espacio a las cartas.
    final phone = context.isPhone;

    Widget stage;
    if (_bulk) {
      stage = Stack(
        fit: StackFit.expand,
        children: [
          if (_torn)
            _BulkGrid(
              ids: ids,
              catalog: catalog,
              deal: _deal,
              wave: _wave,
              commons: _commons,
              revealed: _spotDone,
              allRevealed: _summary,
              waveCard: _waveCard,
              waveStagger: _waveStagger,
              dealCard: _dealCard,
              dealStagger: _dealStagger,
              waveStarted: _stage.index >= _BulkStage.wave.index,
              dealDuration: _deal.duration!,
              waveDuration: _wave.duration!,
            ),
          if (!_summary)
            _PackStage(
              ids: ids,
              catalog: catalog,
              flight: _flight,
              torn: _torn,
              glow: glow,
              current: 0,
              showStack: false,
              tearNow: _tearNow,
              onTorn: _onTorn,
              onAdvance: () => false,
            ),
        ],
      );
    } else if (_summary) {
      stage = _SummaryGrid(
        key: const ValueKey('summary'),
        ids: ids,
        catalog: catalog,
      );
    } else {
      stage = _PackStage(
        key: const ValueKey('stage'),
        ids: ids,
        catalog: catalog,
        flight: _flight,
        torn: _torn,
        glow: glow,
        current: _current,
        showStack: true,
        tearNow: _tearNow,
        onTorn: _onTorn,
        onAdvance: () => _advance(catalog, ids),
      );
    }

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
          child: Stack(
            fit: StackFit.expand,
            children: [
              Column(
                children: [
                  if (widget.heading != null && !_summary)
                    // Se oculta (sin mover nada) mientras el foco de luz
                    // tiene su propio título.
                    Opacity(
                      opacity: inSpotlight ? 0 : 1,
                      child: Padding(
                        padding: EdgeInsets.only(top: phone ? 2 : 8),
                        child: Text(
                          widget.heading!,
                          style: phone
                              ? theme.textTheme.titleLarge
                              : theme.textTheme.headlineSmall,
                        ),
                      ),
                    ),
                  SizedBox(
                    height: phone ? 44 : 64,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (_title().isNotEmpty)
                          Text(
                            _title(),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: phone ? 15 : 18,
                              fontWeight: FontWeight.bold,
                              color: _summary
                                  ? AppColors.success
                                  : AppColors.lavender,
                            ),
                          ),
                        if (_torn && !_summary && !_bulk)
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
                  ),
                  Expanded(
                    child: _bulk
                        ? stage
                        : AnimatedSwitcher(
                            duration: const Duration(milliseconds: 350),
                            child: stage,
                          ),
                  ),
                  if (!_torn && widget.openButtonLabel != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextButton(
                        onPressed: _tearNow
                            ? null
                            : () => setState(() => _tearNow = true),
                        child: Text(
                          widget.openButtonLabel!,
                          style: const TextStyle(
                            color: AppColors.lavender,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                  if (_summary)
                    Padding(
                      padding: phone
                          ? const EdgeInsets.fromLTRB(16, 2, 16, 8)
                          : const EdgeInsets.fromLTRB(24, 4, 24, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          RaritySummary(
                            cards: [
                              for (final id in ids) catalog.byId(id)!.card,
                            ],
                          ),
                          SizedBox(height: phone ? 6 : 12),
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
                            runSpacing: 10,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (widget.onBuyAnother != null)
                                _GameButton(
                                  onPressed: widget.onBuyAnother,
                                  icon: Icons.add_shopping_cart_rounded,
                                  label: 'Buy Another Pack',
                                ),
                              _GameButton(
                                onPressed: widget.onDone,
                                icon: widget.onBuyAnother == null
                                    ? Icons.check_rounded
                                    : Icons.style_rounded,
                                label: widget.doneLabel,
                                primary: widget.onBuyAnother == null,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              // Foco de luz sobre cada carta rara de la cascada.
              Positioned.fill(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: inSpotlight
                      ? _Spotlight(
                          key: ValueKey('spot-$_spot'),
                          card: catalog.byId(ids[_rares[_spot]])!.card,
                          catalog: catalog,
                          position: _spot + 1,
                          total: _rares.length,
                          onAdvance: _advanceSpot,
                        )
                      : const SizedBox.shrink(key: ValueKey('no-spot')),
                ),
              ),
              // Saltar: una píldora clara abajo a la derecha, lejos del texto.
              if (_torn && !_summary)
                Positioned(
                  right: 20,
                  bottom: 16,
                  child: _SkipPill(
                    label: widget.skipLabel,
                    onPressed: () => setState(() {
                      _summary = true;
                    }),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Botón de los resultados, al estilo del juego: forma biselada con
/// degradado, brillo interior arriba, resplandor y un hundido al presionarlo.
/// El principal es el degradado amarillo-naranjo; el secundario, un contorno
/// lavanda sobre fondo translúcido.
class _GameButton extends StatefulWidget {
  const _GameButton({
    required this.onPressed,
    required this.icon,
    required this.label,
    this.primary = true,
  });

  final VoidCallback? onPressed;
  final IconData icon;
  final String label;
  final bool primary;

  @override
  State<_GameButton> createState() => _GameButtonState();
}

class _GameButtonState extends State<_GameButton> {
  bool _pressed = false;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final primary = widget.primary;
    final foreground = primary ? AppColors.onPrimary : Colors.white;
    final glow = primary ? AppColors.primaryEnd : AppColors.accent;
    final shape = bevelShape(
      cut: 12,
      line: primary ? const Color(0xFFFFE9A8) : const Color(0xCCA59BC8),
      width: 1.6,
    );
    return Semantics(
      button: true,
      enabled: enabled,
      child: AnimatedScale(
        scale: _pressed ? 0.95 : (_hover ? 1.03 : 1),
        duration: const Duration(milliseconds: 120),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: ShapeDecoration(
            shape: shape,
            shadows: [
              BoxShadow(
                color: glow.withValues(
                  alpha: enabled ? (_pressed ? 0.25 : (_hover ? 0.7 : 0.5)) : 0,
                ),
                blurRadius: _pressed ? 8 : 22,
                offset: Offset(0, _pressed ? 2 : 6),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: ShapeDecoration(
                shape: shape,
                gradient: primary
                    ? LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: _pressed
                            ? const [AppColors.primaryEnd, Color(0xFFD96A00)]
                            : const [
                                AppColors.primaryStart,
                                AppColors.primaryEnd,
                              ],
                      )
                    : const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x552A2054), Color(0x990F0A26)],
                      ),
              ),
              child: InkWell(
                onTap: widget.onPressed,
                onHover: (value) => setState(() => _hover = value),
                onHighlightChanged: (value) => setState(() => _pressed = value),
                customBorder: shape,
                child: Stack(
                  children: [
                    // Brillo interior en la mitad de arriba.
                    Positioned(
                      left: 6,
                      right: 6,
                      top: 3,
                      height: 16,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white.withValues(
                                  alpha: primary ? 0.5 : 0.16,
                                ),
                                Colors.white.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 13,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(widget.icon, size: 20, color: foreground),
                          const SizedBox(width: 10),
                          Text(
                            widget.label,
                            style: TextStyle(
                              color: foreground,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón de saltar: una píldora oscura con borde claro, siempre legible.
class _SkipPill extends StatelessWidget {
  const _SkipPill({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xE61B1236),
      shape: const StadiumBorder(
        side: BorderSide(color: Color(0x99FFFFFF), width: 1.2),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.fast_forward_rounded,
                size: 18,
                color: Colors.white,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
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
      overlayChildBuilder: (context) {
        // La apertura cubre toda la pantalla, pero hereda las medidas de la
        // ventana, que ya quitó la zona segura. Se le devuelve la de la
        // pantalla para que su SafeArea aparte el texto de la cámara.
        final view = View.of(context);
        final padding = EdgeInsets.fromViewPadding(
          view.padding,
          view.devicePixelRatio,
        );
        final viewPadding = EdgeInsets.fromViewPadding(
          view.viewPadding,
          view.devicePixelRatio,
        );
        return Positioned.fill(
          child: MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(padding: padding, viewPadding: viewPadding),
            child: Material(
              type: MaterialType.transparency,
              child: widget.takeover,
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// El escenario: el sobre grande y, una vez cortado, el mazo de cartas que
/// sube desde adentro por detrás del frente del sobre; luego el sobre cae y
/// el mazo crece hasta su tamaño. Con [showStack] en falso solo muestra el
/// sobre (las cartas las dibuja la cascada).
class _PackStage extends StatelessWidget {
  const _PackStage({
    super.key,
    required this.ids,
    required this.catalog,
    required this.flight,
    required this.torn,
    required this.glow,
    required this.current,
    required this.showStack,
    required this.tearNow,
    required this.onTorn,
    required this.onAdvance,
  });

  final List<String> ids;
  final CardCatalog catalog;
  final Animation<double> flight;
  final bool torn;
  final Color glow;
  final int current;
  final bool showStack;
  final bool tearNow;
  final VoidCallback onTorn;
  final bool Function() onAdvance;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        // En un celular el mínimo es menor: si no, las cartas de abajo del
        // mazo quedan bajo la pista "Swipe or tap to continue".
        final cardHeight = max(
          context.isPhone ? 80.0 : 120.0,
          min((h - 112) * 0.94, (w * 0.8) / cardAspectRatio),
        );
        final cardWidth = cardHeight * cardAspectRatio;
        final packHeight = max(160.0, min(h * 0.68, (w * 0.8) / packAspect));
        final packWidth = packHeight * packAspect;
        // Escala con la que el mazo cabe dentro del sobre.
        final startScale = ((packWidth * 0.78) / cardWidth).clamp(0.2, 1.0);
        final topCard = catalog.byId(ids[current])?.card;
        final topRare =
            showStack &&
            topCard != null &&
            (rarityOfCard(topCard)?.index ?? 99) >= 2;

        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // Viñeta de color detrás del mazo, para que no flote sobre
            // oscuro liso.
            if (torn && showStack)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        radius: 0.62,
                        colors: [
                          glow.withValues(alpha: 0.26),
                          glow.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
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
            if (torn && showStack)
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
                child: _CardStack(
                  ids: ids,
                  catalog: catalog,
                  cardHeight: cardHeight,
                  current: current,
                  onAdvance: onAdvance,
                ),
              ),
            // Pista bajo el mazo, igual que en el foco de las raras.
            if (torn && showStack)
              Positioned(
                bottom: 6,
                child: AnimatedBuilder(
                  animation: flight,
                  builder: (context, child) => Opacity(
                    opacity: ((flight.value - 0.85) / 0.15).clamp(0.0, 1.0),
                    child: child,
                  ),
                  child: const _SwipeHint(),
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

/// El mazo de cartas: la de arriba se ve de frente, con una sombra que la
/// separa del resto, y sigue al dedo; al soltarla lejos o con impulso sale
/// volando al costado y la siguiente sube de su lugar. Las de abajo asoman
/// escalonadas, más chicas, giradas y oscurecidas, cada una con su sombra.
class _CardStack extends StatefulWidget {
  const _CardStack({
    required this.ids,
    required this.catalog,
    required this.cardHeight,
    required this.current,
    required this.onAdvance,
  });

  final List<String> ids;
  final CardCatalog catalog;
  final double cardHeight;
  final int current;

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
    final visible = min(4, remaining);
    final radius = BorderRadius.circular(cardHeight * 0.04);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _tryAdvance(dir: 1, dx: 0),
      onHorizontalDragStart: (_) => setState(() => _dragging = true),
      onHorizontalDragUpdate: (details) =>
          setState(() => _dx += details.delta.dx),
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (_dx.abs() > width * 0.25 || velocity.abs() > 500) {
          final dir = (_dx.abs() > 8 ? _dx : velocity) < 0 ? -1.0 : 1.0;
          _tryAdvance(dir: dir, dx: _dx);
        } else {
          setState(() {
            _dx = 0;
            _dragging = false;
          });
        }
      },
      child: SizedBox(
        width: width * 1.3,
        height: cardHeight + 60,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // Sombra en el piso bajo todo el mazo.
            Positioned(
              bottom: 6,
              child: Container(
                width: width * 0.85,
                height: 16,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(40),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.55),
                      blurRadius: 22,
                      spreadRadius: 3,
                    ),
                  ],
                ),
              ),
            ),
            for (var d = visible - 1; d >= 0; d--)
              _StackCard(
                key: ValueKey('stack-${widget.current + d}'),
                index: widget.current + d,
                depth: d,
                dragging: _dragging,
                radius: radius,
                width: width,
                height: cardHeight,
                dx: d == 0 ? _dx : 0,
                card: widget.catalog.byId(widget.ids[widget.current + d])!.card,
                catalog: widget.catalog,
                tapKey: d == 0 ? ValueKey('pack-card-${widget.current}') : null,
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
                  showLabel: false,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Una carta del mazo a la profundidad [depth] (0 es la de arriba). Al
/// cambiar de profundidad se anima: la siguiente carta sube a su lugar,
/// crece y se ilumina.
class _StackCard extends StatelessWidget {
  const _StackCard({
    super.key,
    required this.index,
    required this.depth,
    required this.dragging,
    required this.radius,
    required this.width,
    required this.height,
    required this.dx,
    required this.card,
    required this.catalog,
    required this.tapKey,
  });

  final int index;
  final int depth;
  final bool dragging;
  final BorderRadius radius;
  final double width;
  final double height;
  final double dx;
  final GameCard card;
  final CardCatalog catalog;
  final Key? tapKey;

  @override
  Widget build(BuildContext context) {
    final sign = index.isEven ? 1.0 : -1.0;
    final lifted = depth == 0 && dragging;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: depth.toDouble()),
      duration: const Duration(milliseconds: 460),
      curve: Curves.easeOutCubic,
      builder: (context, d, _) {
        // La que entra por el fondo aparece de a poco.
        final opacity = d > 2 ? (3 - d).clamp(0.0, 1.0) : 1.0;
        final face = depth == 0
            ? FlipRevealCard(
                animation: const AlwaysStoppedAnimation<double>(1),
                card: card,
                catalog: catalog,
                height: height,
                showLabel: false,
              )
            : CardView(card: card, catalog: catalog, height: height);
        return Opacity(
          opacity: opacity,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..translateByDouble(sign * 7 * d, 16 * d, -22 * d, 1)
              ..rotateZ(sign * 0.035 * d)
              ..scaleByDouble(1 - 0.06 * d, 1 - 0.06 * d, 1, 1),
            child: _FollowFinger(
              dx: dx,
              width: width,
              animate: !dragging,
              child: DecoratedBox(
                key: tapKey,
                decoration: BoxDecoration(
                  borderRadius: radius,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: lifted ? 0.6 : 0.45,
                      ),
                      blurRadius: lifted ? 34 : 16 + 4 * d,
                      offset: Offset(0, lifted ? 20 : 8),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    face,
                    // Las de abajo, oscurecidas.
                    if (d > 0)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: radius,
                              color: Colors.black.withValues(
                                alpha: (0.3 * d).clamp(0.0, 0.7),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Hace que la carta siga el dedo girando un poco, y la devuelve con un
/// rebote al soltarla.
class _FollowFinger extends StatelessWidget {
  const _FollowFinger({
    required this.dx,
    required this.width,
    required this.animate,
    required this.child,
  });

  final double dx;
  final double width;
  final bool animate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: dx),
      duration: animate ? const Duration(milliseconds: 240) : Duration.zero,
      curve: Curves.easeOutBack,
      builder: (context, value, child) => Transform.translate(
        offset: Offset(value, -value.abs() * 0.05),
        child: Transform.rotate(angle: value / width * 0.4, child: child),
      ),
      child: child,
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

/// Cuántas cartas caben en [w] x [h] con su etiqueta, lo más grandes que se
/// pueda, y su alto.
double _fitCardHeight(double w, double h, int count, {double label = 34}) {
  const gap = 14.0;
  for (var ch = min(h - label, 420.0); ch >= 36; ch -= 4) {
    final cw = ch * cardAspectRatio;
    final perRow = max(1, ((w + gap) / (cw + gap)).floor());
    final rows = (count / perRow).ceil();
    if (rows * (ch + label) + (rows - 1) * gap <= h) return ch;
  }
  return 36;
}

/// Resumen a pantalla completa: todas las cartas, lo más grandes que quepan.
class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({super.key, required this.ids, required this.catalog});

  final List<String> ids;
  final CardCatalog catalog;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Un poco más chicas que lo que cabe, para que se vean enteras.
        var cardHeight =
            _fitCardHeight(
              constraints.maxWidth - 48,
              constraints.maxHeight - 32,
              ids.length,
            ) *
            0.9;
        // Si son muy chicas (un mazo entero en un celular), van sin el
        // nombre de la Rarity debajo: no cabría y los chips de abajo ya
        // cuentan cuántas hay de cada una.
        final showLabel = cardHeight >= 80;
        if (!showLabel) {
          cardHeight =
              _fitCardHeight(
                constraints.maxWidth - 48,
                constraints.maxHeight - 32,
                ids.length,
                label: 0,
              ) *
              0.9;
        }
        // Si aun así no caben, hacen scroll en vez de quedar bajo los chips.
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: max(0.0, constraints.maxHeight - 16),
            ),
            child: Center(
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 14,
                runSpacing: 14,
                children: [
                  for (var i = 0; i < ids.length; i++)
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: Duration(milliseconds: 380 + 90 * i),
                      curve: Curves.easeOutBack,
                      builder: (context, v, child) => Opacity(
                        opacity: v.clamp(0.0, 1.0),
                        child: Transform.scale(
                          scale: 0.6 + 0.4 * v,
                          child: child,
                        ),
                      ),
                      child: SizedBox(
                        key: ValueKey('pack-card-$i'),
                        child: FlipRevealCard(
                          animation: const AlwaysStoppedAnimation<double>(1),
                          card: catalog.byId(ids[i])!.card,
                          catalog: catalog,
                          height: cardHeight,
                          showLabel: showLabel,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// La grilla de la cascada: las cartas salen del sobre una tras otra
/// (boca abajo) hasta su lugar, las comunes se dan vuelta en una ola y las
/// raras esperan boca abajo, latiendo, hasta su turno.
class _BulkGrid extends StatelessWidget {
  const _BulkGrid({
    required this.ids,
    required this.catalog,
    required this.deal,
    required this.wave,
    required this.commons,
    required this.revealed,
    required this.allRevealed,
    required this.waveCard,
    required this.waveStagger,
    required this.dealCard,
    required this.dealStagger,
    required this.waveStarted,
    required this.dealDuration,
    required this.waveDuration,
  });

  final List<String> ids;
  final CardCatalog catalog;
  final Animation<double> deal;
  final Animation<double> wave;
  final List<int> commons;
  final Set<int> revealed;
  final bool allRevealed;
  final int waveCard;
  final int waveStagger;
  final int dealCard;
  final int dealStagger;
  final bool waveStarted;
  final Duration dealDuration;
  final Duration waveDuration;

  static const _label = 34.0;
  static const _gap = 14.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth - 32;
        final h = constraints.maxHeight - 8;
        final n = ids.length;
        final ch = _fitCardHeight(w, h, n);
        final cw = ch * cardAspectRatio;
        final perRow = max(1, ((w + _gap) / (cw + _gap)).floor());
        final rows = (n / perRow).ceil();
        final gridHeight = rows * (ch + _label) + (rows - 1) * _gap;
        final top = (constraints.maxHeight - gridHeight) / 2;
        final center = Offset(
          constraints.maxWidth / 2,
          constraints.maxHeight / 2,
        );
        final dealMs = dealDuration.inMilliseconds.clamp(1, 100000);
        final waveMs = waveDuration.inMilliseconds.clamp(1, 100000);

        Offset slot(int i) {
          final row = i ~/ perRow;
          final inRow = row == rows - 1 ? n - row * perRow : perRow;
          final left =
              (constraints.maxWidth - (inRow * cw + (inRow - 1) * _gap)) / 2 +
              (i - row * perRow) * (cw + _gap);
          return Offset(left, top + row * (ch + _label + _gap));
        }

        return Stack(
          clipBehavior: Clip.none,
          children: [
            for (var i = 0; i < n; i++)
              Positioned(
                left: slot(i).dx,
                top: slot(i).dy,
                width: cw,
                height: ch + _label,
                child: AnimatedBuilder(
                  animation: deal,
                  builder: (context, child) {
                    final start = i * dealStagger / dealMs;
                    final end = start + dealCard / dealMs;
                    final t = Interval(
                      start,
                      end.clamp(0.0, 1.0),
                    ).transform(deal.value);
                    final e = Curves.easeOutCubic.transform(t);
                    final from =
                        center - (slot(i) + Offset(cw / 2, (ch + _label) / 2));
                    final arc = 40 * sin(pi * e);
                    return Opacity(
                      opacity: (t * 6).clamp(0.0, 1.0),
                      child: Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0012)
                          ..translateByDouble(
                            from.dx * (1 - e),
                            from.dy * (1 - e) - arc,
                            0,
                            1,
                          )
                          ..rotateZ((i.isEven ? 1 : -1) * 0.5 * (1 - e))
                          ..scaleByDouble(
                            0.45 + 0.55 * e,
                            0.45 + 0.55 * e,
                            1,
                            1,
                          ),
                        child: child,
                      ),
                    );
                  },
                  child: FlipRevealCard(
                    key: ValueKey('pack-card-$i'),
                    animation: _flipFor(i, waveMs),
                    card: catalog.byId(ids[i])!.card,
                    catalog: catalog,
                    height: ch,
                    aura: true,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// Avance del giro de la carta [i]: ya revelada, de espaldas o dándose
  /// vuelta con la ola (las comunes).
  Animation<double> _flipFor(int i, int waveMs) {
    if (allRevealed || revealed.contains(i)) {
      return const AlwaysStoppedAnimation<double>(1);
    }
    final k = commons.indexOf(i);
    if (k < 0 || !waveStarted) return const AlwaysStoppedAnimation<double>(0);
    final start = k * waveStagger / waveMs;
    final end = (start + waveCard / waveMs).clamp(0.0, 1.0);
    return wave.drive(CurveTween(curve: Interval(start, end)));
  }
}

/// Pista "Swipe or tap to continue": una píldora oscura con un ícono que se
/// desliza de un lado a otro. La usan la tienda y el foco de las raras.
class _SwipeHint extends StatefulWidget {
  const _SwipeHint();

  @override
  State<_SwipeHint> createState() => _SwipeHintState();
}

class _SwipeHintState extends State<_SwipeHint>
    with SingleTickerProviderStateMixin {
  // Se mueve unas veces y se queda quieta, para no mantener la pantalla
  // ocupada para siempre.
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AppMotion.reduced(context) && !_controller.isAnimating) {
      _controller.repeat(count: 20);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // En un celular es más chica, para no taparle la carta.
    final phone = context.isPhone;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xCC140B2E),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: const Color(0x66FFFFFF)),
      ),
      child: Padding(
        padding: phone
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 5)
            : const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _controller,
              builder: (context, child) => Transform.translate(
                offset: Offset(sin(_controller.value * pi * 2) * 7, 0),
                child: child,
              ),
              child: Icon(
                Icons.swipe_rounded,
                size: phone ? 18 : 22,
                color: AppColors.primaryStart,
              ),
            ),
            SizedBox(width: phone ? 6 : 10),
            Text(
              'Swipe or tap to continue',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: phone ? 12 : 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Foco de luz sobre una carta rara: el resto se oscurece, la carta se
/// acerca y se da vuelta con perspectiva, y estalla su brillo. Se pasa
/// deslizando o tocando, después de una pausa.
class _Spotlight extends StatefulWidget {
  const _Spotlight({
    super.key,
    required this.card,
    required this.catalog,
    required this.position,
    required this.total,
    required this.onAdvance,
  });

  final GameCard card;
  final CardCatalog catalog;
  final int position;
  final int total;
  final bool Function() onAdvance;

  @override
  State<_Spotlight> createState() => _SpotlightState();
}

class _SpotlightState extends State<_Spotlight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  double _dx = 0;

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) _controller.value = 1;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = accentOfCard(widget.card);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onAdvance,
      onHorizontalDragUpdate: (d) => setState(() => _dx += d.delta.dx),
      onHorizontalDragEnd: (d) {
        final fast = (d.primaryVelocity ?? 0).abs() > 500 || _dx.abs() > 90;
        setState(() => _dx = 0);
        if (fast) widget.onAdvance();
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Título arriba, tarjeta en el medio y pista abajo: cada uno con su
          // propio espacio, sin encimarse.
          const topSpace = 44.0;
          const bottomSpace = 76.0;
          const labelSpace = 34.0;
          final cardHeight = max(
            context.isPhone ? 90.0 : 140.0,
            min(
              constraints.maxHeight - topSpace - bottomSpace - labelSpace,
              520.0,
            ),
          );
          return AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = _controller.value;
              final enter = Curves.easeOutCubic.transform(
                (t / 0.22).clamp(0.0, 1.0),
              );
              // Gira entre el 18 % y el 55 % del tiempo y luego brilla.
              final flip = Curves.easeInOutCubic.transform(
                ((t - 0.18) / 0.37).clamp(0.0, 1.0),
              );
              final pulse = 0.5 + 0.5 * sin(t * pi * 6);
              return Stack(
                alignment: Alignment.center,
                children: [
                  // Oscurece todo menos la carta.
                  Positioned.fill(
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: 0.78 * enter),
                    ),
                  ),
                  // Estallido de luz con el color de la carta.
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          radius: 0.55 + 0.25 * flip,
                          colors: [
                            accent.withValues(
                              alpha: 0.55 * flip * (0.7 + 0.3 * pulse),
                            ),
                            accent.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Column(
                    children: [
                      SizedBox(
                        height: topSpace,
                        child: Center(
                          child: Opacity(
                            opacity: enter,
                            child: Text(
                              'Rare find ${widget.position}/${widget.total}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: Transform.translate(
                            offset: Offset(_dx, 0),
                            child: Transform.rotate(
                              angle: _dx / 700,
                              child: Transform.scale(
                                scale: 0.55 + 0.45 * enter,
                                child: Opacity(
                                  opacity: enter,
                                  child: FlipRevealCard(
                                    animation: AlwaysStoppedAnimation<double>(
                                      (0.6 * flip +
                                              0.4 *
                                                  ((t - 0.55) / 0.45).clamp(
                                                    0.0,
                                                    1.0,
                                                  ))
                                          .clamp(0.0, 1.0),
                                    ),
                                    card: widget.card,
                                    catalog: widget.catalog,
                                    height: cardHeight,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: bottomSpace,
                        child: Center(
                          child: Opacity(
                            opacity: ((t - 0.6) / 0.2).clamp(0.0, 1.0),
                            child: const _SwipeHint(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
