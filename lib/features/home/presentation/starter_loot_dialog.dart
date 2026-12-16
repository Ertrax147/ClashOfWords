import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/widgets/app_panel.dart';
import '../../../core/widgets/card_back.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../catalog/catalog_providers.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../deck_builder/domain/saved_deck.dart';
import '../../shop/presentation/pack_effects.dart';
import '../../shop/presentation/reveal_widgets.dart';
import '../../shop/presentation/shop_dialog_frame.dart';

/// Abre "Starter Loot" con las cartas del [deck] recién entregado (RF-11).
Future<void> showStarterLootDialog(BuildContext context, SavedDeck deck) =>
    showAppDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => StarterLootDialog(deck: deck),
    );

enum _Phase { chest, opening, reveal }

/// Primer login: un cofre ("Open Chest") que tiembla y se abre con un
/// destello, y después las cartas del mazo inicial, que salen boca abajo y se
/// voltean una tras otra con el brillo de su Rarity. Al final, un resumen por
/// Rarity y el botón "Understood"; durante el revelado, "Skip" salta la
/// animación.
class StarterLootDialog extends ConsumerStatefulWidget {
  /// Crea la ventana para el mazo [deck].
  const StarterLootDialog({super.key, required this.deck});

  /// Mazo inicial entregado.
  final SavedDeck deck;

  @override
  ConsumerState<StarterLootDialog> createState() => _StarterLootDialogState();
}

class _StarterLootDialogState extends ConsumerState<StarterLootDialog>
    with TickerProviderStateMixin {
  _Phase _phase = _Phase.chest;

  /// Flota y brilla suave mientras el cofre espera (8 vaivenes y se detiene).
  late final AnimationController _idle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  /// Temblor y destello al abrir el cofre (900 ms).
  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  /// Cartas del mazo inicial: las copias más el Initial Effect.
  int get _cardCount =>
      widget.deck.copies.values.fold(0, (a, b) => a + b) +
      (widget.deck.initialEffectId == null ? 0 : 1);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AppMotion.reduced(context) &&
        _phase == _Phase.chest &&
        !_idle.isAnimating &&
        _idle.value == 0) {
      _idle.repeat(reverse: true, count: 8);
    }
  }

  @override
  void dispose() {
    _idle.dispose();
    _open.dispose();
    super.dispose();
  }

  void _openChest() {
    if (_phase != _Phase.chest) return;
    if (AppMotion.reduced(context)) {
      setState(() => _phase = _Phase.reveal);
      return;
    }
    setState(() => _phase = _Phase.opening);
    _idle.stop();
    _open.forward().whenComplete(() {
      if (mounted) setState(() => _phase = _Phase.reveal);
    });
  }

  /// Cartas del mazo inicial, de la más común a la más rara y con el Initial
  /// Effect al final, para que lo mejor salga al último.
  List<GameCard> _cardsFor(CardCatalog catalog) {
    final cards = <GameCard>[];
    for (final entry in widget.deck.copies.entries) {
      final card = catalog.byId(entry.key)?.card;
      if (card == null) continue;
      for (var i = 0; i < entry.value; i++) {
        cards.add(card);
      }
    }
    final initial = widget.deck.initialEffectIn(catalog);
    if (initial != null) cards.add(initial);
    int order(GameCard card) => rarityOfCard(card)?.index ?? 99;
    // `sort` de Dart no es estable: se desempata por nombre.
    cards.sort((a, b) {
      final byRarity = order(a).compareTo(order(b));
      return byRarity != 0 ? byRarity : a.name.compareTo(b.name);
    });
    return cards;
  }

  @override
  Widget build(BuildContext context) {
    // Al abrir el cofre, la tarjeta angosta se funde en la ventana ancha.
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.standard),
      switchInCurve: AppMotion.enterCurve,
      switchOutCurve: AppMotion.exitCurve,
      child: _phase == _Phase.reveal
          ? ShopDialogFrame(
              key: const ValueKey('loot-cards'),
              icon: Icons.card_giftcard,
              iconColor: AppColors.gift,
              title: 'Starter Loot',
              maxWidth: 720,
              child: _reveal(context),
            )
          : _chest(context),
    );
  }

  Widget _reveal(BuildContext context) {
    final catalog = ref.watch(catalogProvider).value;
    if (catalog == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return _LootReveal(
      cards: _cardsFor(catalog),
      catalog: catalog,
      onDone: () => Navigator.of(context).pop(),
    );
  }

  /// Primer paso: una tarjeta angosta con el cofre.
  Widget _chest(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      key: const ValueKey('loot-chest'),
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(AppSpacing.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: AppPanel(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ChestHero(idle: _idle, open: _open),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Starter Loot',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Open the chest to get your first cards.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.lavender,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                _LootPack(count: _cardCount),
                const SizedBox(height: AppSpacing.xl),
                GradientButton(
                  onPressed: _phase == _Phase.chest ? _openChest : null,
                  child: const Text('Open Chest'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// El mazo-cofre con su halo. Espera flotando; al abrirse tiembla cada vez
/// más fuerte, crece y estalla en un destello dorado con un anillo que se
/// expande. Solo se redibuja este widget en cada cuadro.
class _ChestHero extends StatelessWidget {
  const _ChestHero({required this.idle, required this.open});

  final Animation<double> idle;
  final Animation<double> open;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 190,
      child: AnimatedBuilder(
        animation: Listenable.merge([idle, open]),
        builder: (context, _) {
          final t = open.value;
          // Temblor: crece hasta el 75 % y se frena justo antes del destello.
          final ramp = (t / 0.75).clamp(0.0, 1.0);
          final shake = t < 0.75 ? sin(t * 70) * 0.14 * ramp : 0.0;
          final scale = 1 + 0.2 * Curves.easeIn.transform(ramp);
          final bob = sin(idle.value * pi) * 5;
          final flash = ((t - 0.65) / 0.35).clamp(0.0, 1.0);
          final pulse = 0.25 + 0.2 * idle.value + 0.5 * ramp;
          return Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              // Halo dorado detrás del mazo.
              Container(
                width: 170,
                height: 170,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.gift.withValues(alpha: 0.45 * pulse),
                      AppColors.gift.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(0, -bob),
                child: Transform.rotate(
                  angle: shake,
                  child: Transform.scale(
                    scale: scale,
                    child: SealedPack(
                      width: 96,
                      height: 138,
                      shine: (idle.value + t * 3) % 1,
                    ),
                  ),
                ),
              ),
              // Anillo que se expande con el destello.
              if (flash > 0)
                Container(
                  width: 90 + 220 * flash,
                  height: 90 + 220 * flash,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.gift.withValues(alpha: 1 - flash),
                      width: 4,
                    ),
                  ),
                ),
              // Chispas que salen del cofre al abrirse.
              if (t > 0.65)
                IgnorePointer(
                  child: SizedBox(
                    width: 380,
                    height: 380,
                    child: CustomPaint(
                      painter: BurstPainter(
                        progress: ((t - 0.65) / 0.35).clamp(0.0, 0.999),
                        color: AppColors.gift,
                        radius: 180,
                      ),
                    ),
                  ),
                ),
              // Destello.
              if (flash > 0)
                IgnorePointer(
                  child: Container(
                    width: 260,
                    height: 260,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          Colors.white.withValues(alpha: flash),
                          AppColors.gift.withValues(alpha: 0.7 * flash),
                          AppColors.gift.withValues(alpha: 0),
                        ],
                        stops: const [0, 0.45, 1],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Las cartas del mazo inicial saliendo una tras otra.
///
/// Cada una empieza boca abajo y se voltea 130 ms después de la anterior,
/// con el brillo de su Rarity. La lista se desplaza sola para seguir el
/// revelado, a menos que el estudiante la mueva. "Skip" termina de golpe.
class _LootReveal extends StatefulWidget {
  const _LootReveal({
    required this.cards,
    required this.catalog,
    required this.onDone,
  });

  final List<GameCard> cards;
  final CardCatalog catalog;
  final VoidCallback onDone;

  @override
  State<_LootReveal> createState() => _LootRevealState();
}

class _LootRevealState extends State<_LootReveal>
    with SingleTickerProviderStateMixin {
  static const _stepMs = 130;
  static const _eachMs = 700;

  late final AnimationController _controller;
  late final List<CurvedAnimation> _curves;
  final _scroll = ScrollController();
  bool _userScrolled = false;
  bool _done = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final count = widget.cards.length;
    final total = _stepMs * count + _eachMs;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: total),
    );
    _curves = [
      for (var i = 0; i < count; i++)
        CurvedAnimation(
          parent: _controller,
          curve: Interval(
            i * _stepMs / total,
            (i * _stepMs + _eachMs) / total,
          ),
        ),
    ];
    _controller
      ..addListener(_followScroll)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted && !_done) {
          setState(() => _done = true);
        }
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (AppMotion.reduced(context)) {
      _controller.value = 1;
      _done = true;
    } else {
      _controller.forward();
    }
  }

  void _followScroll() {
    if (_userScrolled || !_scroll.hasClients) return;
    final max = _scroll.position.maxScrollExtent;
    if (max > 0) _scroll.jumpTo(max * _controller.value);
  }

  @override
  void dispose() {
    for (final curve in _curves) {
      curve.dispose();
    }
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _skip() => _controller.value = 1;

  /// Cuántas cartas ya están boca arriba, para el contador.
  int _revealedCount() {
    var count = 0;
    for (final curve in _curves) {
      if (curve.value >= 0.6) count++;
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).height < 600;
    final cardHeight = compact ? 84.0 : 104.0;
    final total = widget.cards.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Text(
            _done
                ? 'You got $total cards!'
                : 'Opening your cards… ${_revealedCount()} / $total',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              color: _done ? AppColors.success : AppColors.lavender,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * (compact ? 0.45 : 0.5),
          ),
          child: NotificationListener<ScrollStartNotification>(
            onNotification: (notification) {
              if (notification.dragDetails != null) _userScrolled = true;
              return false;
            },
            child: SingleChildScrollView(
              controller: _scroll,
              // Los destellos se salen un poco de cada carta.
              clipBehavior: Clip.none,
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.sm + 2,
                runSpacing: AppSpacing.xs,
                children: [
                  for (var i = 0; i < total; i++)
                    FlipRevealCard(
                      key: ValueKey('loot-card-$i'),
                      animation: _curves[i],
                      card: widget.cards[i],
                      catalog: widget.catalog,
                      height: cardHeight,
                    ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.standard),
          curve: AppMotion.curve,
          alignment: Alignment.topCenter,
          child: _done
              ? Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md),
                  child: RaritySummary(cards: widget.cards),
                )
              : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: AppSpacing.lg),
        AnimatedSwitcher(
          duration: AppMotion.of(context, AppMotion.quick),
          child: _done
              ? GradientButton(
                  key: const ValueKey('understood'),
                  onPressed: widget.onDone,
                  child: const Text('Understood'),
                )
              : GradientButton(
                  key: const ValueKey('skip'),
                  onPressed: _skip,
                  style: GradientButtonStyle.secondary,
                  child: const Text('Skip'),
                ),
        ),
      ],
    );
  }
}

/// Mini panel con el mazo inicial y cuántas cartas trae.
class _LootPack extends StatelessWidget {
  const _LootPack({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.input,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: AppColors.panelBorder),
      ),
      child: Row(
        children: [
          const CardBackStack(height: 72),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Starter pack',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  '$count Cards',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(color: AppColors.orange),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
