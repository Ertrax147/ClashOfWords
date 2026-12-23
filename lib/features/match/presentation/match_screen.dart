import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/layout/screen_size.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../catalog/domain/card_catalog.dart';
import 'ability_text.dart';
import 'match_controller.dart';
import 'match_zones.dart';
import 'widgets/ability_dialogs.dart';
import 'widgets/card_piles.dart';
import 'widgets/card_view.dart';
import 'widgets/clash_result_banner.dart';
import 'widgets/commitment_overlay.dart';
import 'widgets/event_overlay.dart';
import 'widgets/hand_fan.dart';
import 'widgets/match_finale.dart';
import 'widgets/match_log_panel.dart';
import 'widgets/move_layer.dart';
import 'widgets/overlap_row.dart';
import 'widgets/player_colors.dart';
import 'widgets/wood_background.dart';
import 'widgets/zone_keys.dart';

/// Pantalla de una partida contra el sistema (RF-04, RF-15).
///
/// Reproduce la disposición del manual sobre una mesa de madera: el rival
/// arriba y el estudiante abajo, en espejo, con las Creatures frente a
/// frente. Cada lado tiene la fila Discard Stack, Deck y Creature, y más
/// afuera la fila Initial Effect y Effects. Los Trophy Stacks van a la
/// izquierda y, a la derecha, las Hands, los botones y el registro.
class MatchScreen extends ConsumerWidget {
  /// Crea la pantalla. La partida ya debe estar empezada en
  /// [matchControllerProvider].
  ///
  /// En 1 vs 1, [onContinue] lleva al intercambio cuando la partida termina
  /// y [overlay] se dibuja encima de todo (el aviso de desconexión, RF-18).
  const MatchScreen({super.key, this.onContinue, this.overlay});

  /// Qué hacer al terminar una partida 1 vs 1, o `null` contra el sistema.
  final VoidCallback? onContinue;

  /// Capa encima de la partida, o `null`.
  final Widget? overlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(matchControllerProvider);
    if (view == null) {
      return const Scaffold(body: Center(child: Text('No match started.')));
    }
    final events = view.events;
    final moves = view.moves;
    return ZoneKeyScope(
      child: Scaffold(
        body: Stack(
          children: [
            WoodBackground(
              child: SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // En un celular el panel derecho es más angosto, para
                    // dejarle más espacio a la mesa.
                    final phone = context.isPhone;
                    final cardHeight = _cardHeightFor(constraints, phone);
                    final panelWidth = _panelWidthFor(
                      constraints,
                      cardHeight,
                      phone,
                    );
                    return Row(
                      children: [
                        Expanded(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Row(
                                children: [
                                  _TrophyColumn(
                                    view: view,
                                    cardHeight: cardHeight * 0.7,
                                  ),
                                  Expanded(
                                    // Si la ventana es angosta, la mesa se
                                    // achica en vez de salirse de la pantalla.
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: _Board(
                                        view: view,
                                        cardHeight: cardHeight,
                                        gap: _gap,
                                        middleStrip: _middleStrip,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              // El final va solo sobre la mesa: los botones
                              // del panel se pueden tocar desde el principio.
                              if (view.match.phase == MatchPhase.finished &&
                                  !view.animating)
                                Positioned.fill(child: _finale(view)),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: panelWidth,
                          child: _SidePanel(
                            view: view,
                            cardHeight: cardHeight,
                            onContinue: onContinue,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            if (events.isNotEmpty)
              Positioned.fill(
                child: EventOverlay(
                  key: ObjectKey(events.first),
                  event: events.first,
                  catalog: view.catalog,
                  onDone: ref
                      .read(matchControllerProvider.notifier)
                      .dismissEvent,
                ),
              ),
            // Las cartas viajan cuando ya no hay avisos pendientes.
            if (events.isEmpty && moves != null)
              Positioned.fill(
                child: MoveLayer(
                  key: ValueKey(moves.id),
                  batch: moves,
                  catalog: view.catalog,
                  onDone: ref
                      .read(matchControllerProvider.notifier)
                      .finishMoves,
                ),
              ),
            if (events.isEmpty && moves == null && view.awaitingCommitment)
              Positioned.fill(
                child: CommitmentOverlay(
                  match: view.match,
                  player: view.localPlayer,
                  catalog: view.catalog,
                  onUse: (choice) {
                    final error = ref
                        .read(matchControllerProvider.notifier)
                        .useInitialEffect(choice);
                    if (error != null) _showMessage(context, error);
                  },
                  onDecline: ref
                      .read(matchControllerProvider.notifier)
                      .declineCommitment,
                ),
              ),
            if (overlay case final overlay?) Positioned.fill(child: overlay),
          ],
        ),
      ),
    );
  }

  /// Celebración del final de la partida, según cómo le fue al estudiante.
  static Widget _finale(MatchViewState view) {
    final local = view.localPlayer;
    final winner = view.match.result.winner;
    final area = view.match.area(local);
    final outcome = winner == null
        ? MatchOutcome.draw
        : winner == local
        ? MatchOutcome.win
        : MatchOutcome.lose;
    // Al ganar se juntan los trofeos; al perder, las cartas propias.
    final cards = outcome == MatchOutcome.lose
        ? area.discardStack
        : area.trophyStack;
    return MatchFinale(
      outcome: outcome,
      cards: [for (final card in cards) card.card],
      catalog: view.catalog,
    );
  }

  static const _middleStrip = 56.0;
  static const _gap = 8.0;
  static const _sidePanelWidth = 340.0;

  /// El panel derecho crece hasta este ancho si a la mesa le sobra espacio
  /// a lo ancho, para que la mano se vea más grande.
  static const _maxSidePanelWidth = 480.0;

  /// Ancho mínimo y máximo del panel derecho en un celular.
  static const _phoneSidePanelWidth = 230.0;
  static const _phoneMaxSidePanelWidth = 270.0;

  /// Altura de las cartas de la mesa: la mayor que cabe a lo alto (4 filas)
  /// y a lo ancho (Trophy Stacks, 3 columnas de cartas y los valores de la
  /// Creature).
  static double _cardHeightFor(BoxConstraints constraints, bool phone) {
    final byHeight = (constraints.maxHeight - _middleStrip - 5 * _gap) / 4;
    final byWidth =
        (constraints.maxWidth -
            (phone ? _phoneSidePanelWidth : _sidePanelWidth) -
            _boardFixedWidth) /
        3.2;
    return [byHeight, byWidth].reduce((a, b) => a < b ? a : b).clamp(60, 240);
  }

  /// Ancho fijo de la mesa y los Trophy Stacks, aparte de las cartas: el
  /// ancho necesario es ≈ 3,2 alturas de carta más esto.
  static const _boardFixedWidth = 260.0;

  /// Ancho del panel derecho: el mínimo, más lo que le sobra a la mesa con
  /// cartas de altura [cardHeight], hasta [_maxSidePanelWidth].
  static double _panelWidthFor(
    BoxConstraints constraints,
    double cardHeight,
    bool phone,
  ) {
    final spare = constraints.maxWidth - 3.2 * cardHeight - _boardFixedWidth;
    return phone
        ? spare.clamp(_phoneSidePanelWidth, _phoneMaxSidePanelWidth)
        : spare.clamp(_sidePanelWidth, _maxSidePanelWidth);
  }
}

/// Las [cards] sin las que todavía no llegaron a su lugar (ver
/// [MatchViewState.hiddenCardIds]).
List<MatchCard> _shown(MatchViewState view, List<MatchCard> cards) {
  final hidden = view.hiddenCardIds;
  return hidden.isEmpty
      ? cards
      : [
          for (final card in cards)
            if (!hidden.contains(card.id)) card,
        ];
}

const _textColor = Colors.white;
const _mutedColor = Colors.white70;
const _shadow = [Shadow(blurRadius: 4, color: Colors.black)];

/// Color de los espacios vacíos de [player]: el suyo, más tenue. [local] es
/// el jugador de esta tablet.
Color _slotColor(Player player, Player local) =>
    playerColor(player, local: local).withValues(alpha: 0.6);

/// Columna izquierda: el Trophy Stack del rival arriba y el del estudiante
/// abajo.
class _TrophyColumn extends StatelessWidget {
  const _TrophyColumn({required this.view, required this.cardHeight});

  final MatchViewState view;
  final double cardHeight;

  @override
  Widget build(BuildContext context) {
    final phone = context.isPhone;
    return Padding(
      padding: phone
          ? const EdgeInsets.symmetric(horizontal: 6, vertical: 6)
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          ZoneMarker(
            zone: Zone(view.rivalPlayer, ZoneKind.trophy),
            child: TrophyFan(
              title: "Opponent's\nTrophy Stack",
              cards: _shown(
                view,
                view.match.area(view.rivalPlayer).trophyStack,
              ),
              catalog: view.catalog,
              cardHeight: cardHeight,
              color: systemColor,
            ),
          ),
          ZoneMarker(
            zone: Zone(view.localPlayer, ZoneKind.trophy),
            child: TrophyFan(
              title: 'Trophy Stack',
              cards: _shown(
                view,
                view.match.area(view.localPlayer).trophyStack,
              ),
              catalog: view.catalog,
              cardHeight: cardHeight,
              titleOnTop: true,
              color: humanColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// Mesa central con las zonas de ambos jugadores en espejo.
class _Board extends StatelessWidget {
  const _Board({
    required this.view,
    required this.cardHeight,
    required this.gap,
    required this.middleStrip,
  });

  final MatchViewState view;
  final double cardHeight;
  final double gap;
  final double middleStrip;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _outerRow(view.rivalPlayer),
        SizedBox(height: gap),
        _innerRow(view.rivalPlayer),
        SizedBox(
          height: middleStrip,
          width: _boardWidth,
          // Un texto largo se achica en vez de ensanchar la mesa.
          child: Center(
            child: FittedBox(fit: BoxFit.scaleDown, child: _middleText()),
          ),
        ),
        _innerRow(view.localPlayer),
        SizedBox(height: gap),
        _outerRow(view.localPlayer),
      ],
    );
  }

  double get _cardWidth => cardHeight * cardAspectRatio;

  /// Fila Discard Stack · Deck · Creature.
  Widget _innerRow(Player player) {
    final area = view.match.area(player);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _cell(
          ZoneMarker(
            zone: Zone(player, ZoneKind.discard),
            child: DiscardPile(
              cards: _shown(view, area.discardStack),
              catalog: view.catalog,
              height: cardHeight,
              color: playerColor(player, local: view.localPlayer),
            ),
          ),
        ),
        _cell(
          ZoneMarker(
            zone: Zone(player, ZoneKind.deck),
            child: DeckPile(
              count: area.deck.length + view.pendingFromDeck(player),
              height: cardHeight,
              color: playerColor(player, local: view.localPlayer),
            ),
          ),
        ),
        _CreatureSlot(view: view, player: player, height: cardHeight),
      ],
    );
  }

  /// Fila Initial Effect · Effects en juego (con una celda vacía bajo el
  /// Discard Stack, como en el manual).
  Widget _outerRow(Player player) {
    final area = view.match.area(player);
    final hidden = view.hiddenCardIds;
    final effects = [
      for (final effect in area.effectsInPlay)
        if (!hidden.contains(effect.effect.id)) effect,
    ];
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _cell(SizedBox(height: cardHeight)),
        _cell(
          Stack(
            clipBehavior: Clip.none,
            children: [
              CardView(
                card: area.initialEffect.card,
                catalog: view.catalog,
                height: cardHeight,
              ),
              if (view.match.hasUsedActive(player))
                const Positioned(left: 4, bottom: 4, child: _Tag('Used')),
            ],
          ),
        ),
        ZoneMarker(
          zone: Zone(player, ZoneKind.effects),
          child: SizedBox(
            width: _creatureSlotWidth,
            height: cardHeight,
            child: effects.isEmpty
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: EmptyCardSlot(
                      height: cardHeight,
                      label: 'Effects',
                      icon: Icons.auto_awesome_outlined,
                      color: _slotColor(player, view.localPlayer),
                    ),
                  )
                : _EffectsFan(
                    effects: effects,
                    catalog: view.catalog,
                    cardHeight: cardHeight,
                    width: _creatureSlotWidth,
                  ),
          ),
        ),
      ],
    );
  }

  double get _creatureSlotWidth => _cardWidth + 170;

  /// Ancho de una fila de la mesa: 2 celdas, la Creature y su separación.
  double get _boardWidth => 2 * (_cardWidth + 16) + _creatureSlotWidth;

  Widget _cell(Widget child) => Padding(
    padding: const EdgeInsets.only(right: 16),
    child: SizedBox(
      width: _cardWidth,
      child: Align(alignment: Alignment.center, child: child),
    ),
  );

  Widget _middleText() {
    final match = view.match;
    final tied = Player.values
        .map((player) => match.area(player).tiedCards.length)
        .reduce((a, b) => a + b);
    final result = view.lastResult;
    // El resultado del Clash se ve aquí una sola vez: desde que las cartas
    // empiezan a viajar a sus pilas hasta que se revela el Clash siguiente.
    // Si quedó un Tie pendiente, al llegar las cartas se explica eso.
    final showResult = view.animating
        ? match.phase == MatchPhase.reveal || match.phase == MatchPhase.finished
        : match.phase == MatchPhase.reveal && !match.hasPendingTie;
    if (result != null && showResult) {
      return ClashResultBanner(
        // Una llave por Clash, para que la animación se repita aunque el
        // resultado sea igual al anterior.
        key: ValueKey(view.log.where(isClashHeader).length),
        result: result,
        local: view.localPlayer,
        // El resultado se cuenta cuando ya pasó el golpe.
        delay: view.animating
            ? MoveLayer.clashImpactAt + const Duration(milliseconds: 300)
            : Duration.zero,
      );
    }
    // Al terminar la partida se explica por qué terminó.
    final text = view.animating
        ? ''
        : match.phase == MatchPhase.finished
        ? endReasonText(match, local: view.localPlayer)
        : match.hasPendingTie
        ? 'Tie pending: $tied cards wait for the next Clash'
        : '';
    return Text(
      text,
      style: const TextStyle(
        color: Colors.amberAccent,
        fontSize: 20,
        fontWeight: FontWeight.bold,
        shadows: _shadow,
      ),
    );
  }
}

/// Effects en juego de un jugador. Si no caben en una fila, se solapan un
/// poco en vez de cortarse o necesitar scroll, así se ven todos.
class _EffectsFan extends StatelessWidget {
  const _EffectsFan({
    required this.effects,
    required this.catalog,
    required this.cardHeight,
    required this.width,
  });

  final List<EffectInPlay> effects;
  final CardCatalog catalog;
  final double cardHeight;
  final double width;

  @override
  Widget build(BuildContext context) {
    return OverlapRow(
      width: width,
      itemWidth: cardHeight * cardAspectRatio,
      height: cardHeight,
      children: [
        for (final effect in effects)
          Stack(
            clipBehavior: Clip.none,
            children: [
              CardView(
                card: effect.effect.card,
                catalog: catalog,
                height: cardHeight,
              ),
              Positioned(
                left: 4,
                bottom: 4,
                child: _Tag(_remainingText(effect.remaining)),
              ),
            ],
          ),
      ],
    );
  }
}

/// Creature en la mesa con sus Items asomando por detrás y sus valores al
/// lado.
class _CreatureSlot extends StatelessWidget {
  const _CreatureSlot({
    required this.view,
    required this.player,
    required this.height,
  });

  final MatchViewState view;
  final Player player;
  final double height;

  @override
  Widget build(BuildContext context) {
    final match = view.match;
    final hidden = view.hiddenCardIds;
    final live = match.area(player).creatureInPlay;
    // Una Creature que todavía no llegó a la mesa no se muestra.
    final inPlay = live != null && !hidden.contains(live.creature.id)
        ? live
        : null;
    final items = [
      for (final item in inPlay?.items ?? <MatchCard<Item>>[])
        if (!hidden.contains(item.id)) item,
    ];
    final stats = inPlay == null ? null : match.statsOf(player);
    final tied = match
        .area(player)
        .tiedCards
        .whereType<MatchCard<Creature>>()
        .where((card) => !hidden.contains(card.id))
        .toList();
    const peek = 14.0;

    return SizedBox(
      width: height * cardAspectRatio + 170,
      child: Row(
        children: [
          ZoneMarker(
            zone: Zone(player, ZoneKind.creature),
            child: inPlay == null && tied.isNotEmpty
                ? _TiedPile(cards: tied, catalog: view.catalog, height: height)
                : inPlay == null
                ? EmptyCardSlot(
                    height: height,
                    label: 'Creature',
                    icon: Icons.pets_outlined,
                    color: _slotColor(player, view.localPlayer),
                  )
                : SizedBox(
                    height: height,
                    width: height * cardAspectRatio + peek * items.length,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (var i = 0; i < items.length; i++)
                          Positioned(
                            left: peek * (items.length - i),
                            top: -peek * (items.length - i),
                            child: CardView(
                              card: items[i].card,
                              catalog: view.catalog,
                              height: height,
                            ),
                          ),
                        Positioned(
                          left: 0,
                          top: 0,
                          child: CardView(
                            card: inPlay.creature.card,
                            catalog: view.catalog,
                            height: height,
                            borderColor: playerColor(
                              player,
                              local: view.localPlayer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          if (inPlay != null && stats != null)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Power ${stats.power}',
                    style: TextStyle(
                      color: playerColor(player, local: view.localPlayer),
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      shadows: _shadow,
                    ),
                  ),
                  Text(
                    _capitalize(stats.rarity.name),
                    style: const TextStyle(color: _textColor, shadows: _shadow),
                  ),
                  Text(
                    stats.classes.map((c) => c.name).join(', '),
                    style: const TextStyle(
                      color: _mutedColor,
                      shadows: _shadow,
                    ),
                  ),
                  Text(
                    _remainingText(inPlay.remaining),
                    style: const TextStyle(
                      color: _mutedColor,
                      shadows: _shadow,
                    ),
                  ),
                  if (tied.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _TiedPile(
                      cards: tied,
                      catalog: view.catalog,
                      height: height * 0.4,
                    ),
                  ],
                ],
              ),
            ),
          if (inPlay == null && tied.isNotEmpty)
            const Expanded(
              child: Text(
                'Waiting for the next Clash to break the tie',
                style: TextStyle(color: Colors.amberAccent, shadows: _shadow),
              ),
            ),
        ],
      ),
    );
  }
}

/// Creatures apartadas por un Tie, apiladas con una etiqueta "Tie". Se
/// quedan en la mesa hasta que un nuevo Clash decida a quién le
/// corresponden (CU-01).
class _TiedPile extends StatelessWidget {
  const _TiedPile({
    required this.cards,
    required this.catalog,
    required this.height,
  });

  final List<MatchCard<Creature>> cards;
  final CardCatalog catalog;
  final double height;

  @override
  Widget build(BuildContext context) {
    final offset = height * 0.12;
    return SizedBox(
      height: height + offset * (cards.length - 1),
      width: height * cardAspectRatio + offset * (cards.length - 1),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < cards.length; i++)
            Positioned(
              left: offset * i,
              top: offset * i,
              child: CardView(
                card: cards[i].card,
                catalog: catalog,
                height: height,
              ),
            ),
          Positioned(
            left: -4,
            top: -8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.amber,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                cards.length == 1 ? 'Tie' : 'Tie ×${cards.length}',
                style: const TextStyle(
                  color: Colors.black,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Panel derecho: Hand del rival, botón de la acción siguiente, botón del
/// registro y Hand del estudiante.
///
/// El espacio libre entre los botones y la Hand del estudiante se usa
/// según el registro: cerrado, se lo lleva la Hand, que crece; abierto, lo
/// ocupa el registro y la Hand vuelve a su tamaño normal.
class _SidePanel extends ConsumerStatefulWidget {
  const _SidePanel({
    required this.view,
    required this.cardHeight,
    this.onContinue,
  });

  final MatchViewState view;
  final double cardHeight;

  /// En 1 vs 1, lleva al intercambio al terminar la partida.
  final VoidCallback? onContinue;

  @override
  ConsumerState<_SidePanel> createState() => _SidePanelState();
}

class _SidePanelState extends ConsumerState<_SidePanel> {
  /// Si el registro completo está abierto.
  bool _logOpen = false;

  /// Si se ve la mano del rival. En un celular empieza plegada, para dejarle
  /// el espacio a la mano propia; en tablet y PC siempre se ve.
  bool _opponentOpen = false;

  MatchViewState get view => widget.view;

  @override
  Widget build(BuildContext context) {
    final controller = ref.read(matchControllerProvider.notifier);
    final match = view.match;
    final canPlay = match.phase == MatchPhase.play;
    final cardHeight = widget.cardHeight;
    // En un teléfono (pantalla baja) todo se achica para que la mano y el
    // registro tengan espacio.
    final compact = context.isCompactHeight;

    final rival = view.rivalName ?? 'Your opponent';
    final localReady = view.ready.contains(view.localPlayer);
    final rivalReady = view.ready.contains(view.rivalPlayer);
    final (
      String hint,
      String label,
      VoidCallback? onPressed,
    ) = switch (match.phase) {
      // En 1 vs 1 cada uno avisa que terminó de jugar cartas; el Clash se
      // resuelve cuando los dos están listos (RF-17).
      MatchPhase.play when view.isVersus && localReady => (
        'Waiting for $rival to be ready…',
        'Waiting…',
        null,
      ),
      MatchPhase.play when view.isVersus => (
        rivalReady
            ? '$rival is ready. Play cards from your hand, then press Ready.'
            : 'Play cards from your hand, then press Ready.',
        'Ready',
        controller.clash,
      ),
      MatchPhase.afterClash when view.isVersus && !view.awaitingCommitment => (
        '$rival lost the Clash and decides if they use Commitment.',
        'Waiting…',
        null,
      ),
      MatchPhase.finished when view.isVersus => (
        _finalText(match),
        'Continue',
        widget.onContinue,
      ),
      MatchPhase.reveal => (
        'Reveal the next Creatures.',
        'Reveal',
        controller.reveal,
      ),
      MatchPhase.play => (
        'Play cards from your hand, then Clash!',
        'Clash!',
        controller.clash,
      ),
      // El estudiante perdió el Clash y decide sobre Commitment en la
      // pantalla de decisión.
      MatchPhase.afterClash => (
        'Decide if you use Commitment.',
        'Clash!',
        null,
      ),
      MatchPhase.finished => (
        _finalText(match),
        'Play again',
        // Reinicia conservando el nivel con el que se empezó (RF-15).
        () => controller.startMatch(view.catalog, difficulty: view.difficulty),
      ),
    };

    // Altura normal de las cartas de la mano del estudiante; con el
    // registro cerrado crece hasta [_bigHand] veces si hay espacio.
    final handHeight = cardHeight * (compact ? 0.75 : 0.9);
    final hand = _playerHand(
      title: canPlay ? 'Your hand: tap a card to play it' : 'Your hand',
      interactive: canPlay,
    );

    // Mismo panel oscuro del menú, para que la partida tenga el estilo del
    // resto de la app y el texto se lea sobre la madera.
    return Container(
      margin: compact ? EdgeInsets.zero : const EdgeInsets.all(8),
      padding: EdgeInsets.all(compact ? 8 : 12),
      decoration: BoxDecoration(
        color: AppColors.panel.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.panelBorder, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _opponentHand(
            height: cardHeight * (compact ? 0.4 : 0.55),
            collapsible: context.isPhone,
          ),
          SizedBox(height: compact ? 4 : 8),
          // En pantallas bajas el botón ya dice qué hacer; solo se deja el texto
          // del final de la partida.
          if (!compact || match.phase == MatchPhase.finished) ...[
            Text(
              hint,
              style: TextStyle(color: _textColor, fontSize: compact ? 14 : 15),
            ),
            SizedBox(height: compact ? 4 : 6),
          ],
          FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              padding: EdgeInsets.symmetric(vertical: compact ? 4 : 14),
              minimumSize: compact ? const Size.fromHeight(32) : null,
              tapTargetSize: compact ? MaterialTapTargetSize.shrinkWrap : null,
            ),
            child: Text(label, style: TextStyle(fontSize: compact ? 15 : 18)),
          ),
          if (match.activeKindOf(view.localPlayer) != null &&
              match.phase != MatchPhase.finished) ...[
            SizedBox(height: compact ? 4 : 6),
            _AbilityButton(view: view, compact: compact),
          ],
          if (match.phase == MatchPhase.finished && !view.isVersus)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Back to menu'),
            ),
          SizedBox(height: compact ? 4 : 8),
          if (_logOpen) ...[
            Expanded(
              child: MatchLogPanel(
                messages: view.visibleLog,
                open: true,
                onToggle: _toggleLog,
                compact: compact,
              ),
            ),
            SizedBox(height: compact ? 4 : 8),
            // En un teléfono casi no hay hueco: la mano se achica para que el
            // registro abierto tenga espacio para varias líneas.
            hand(compact ? handHeight * 0.6 : handHeight),
          ] else ...[
            MatchLogPanel(
              messages: view.visibleLog,
              open: false,
              onToggle: _toggleLog,
              compact: compact,
            ),
            SizedBox(height: compact ? 4 : 8),
            // Con el registro cerrado, la mano usa el espacio libre y crece,
            // abajo del panel.
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final room =
                      (constraints.maxHeight - _handTitleHeight) /
                      HandFan.heightFor(1);
                  final height = room.clamp(
                    handHeight * 0.6,
                    handHeight * _bigHand,
                  );
                  // Si ni la mano mínima cabe, se recorta en vez de
                  // salirse del panel.
                  return Align(
                    alignment: Alignment.bottomCenter,
                    child: SingleChildScrollView(
                      physics: const NeverScrollableScrollPhysics(),
                      child: hand(height),
                    ),
                  );
                },
              ),
            ),
          ],
          if (!compact)
            const Text(
              'Long press any card to see it bigger.',
              style: TextStyle(color: _mutedColor, fontSize: 14),
            ),
        ],
      ),
    );
  }

  /// Cuánto pueden crecer las cartas de la mano con el registro cerrado.
  static const _bigHand = 1.35;

  /// Alto del título de la mano y su separación, sin las cartas.
  static const _handTitleHeight = 26.0;

  void _toggleLog() => setState(() => _logOpen = !_logOpen);

  List<MatchCard> _handOf(Player player) => [
    ..._shown(view, view.match.area(player).hand),
    ...view.pendingInHand(player),
  ];

  /// Hand del rival, chica y sin interacción. Con [collapsible], un toque en
  /// el título la pliega o la despliega.
  Widget _opponentHand({required double height, bool collapsible = false}) {
    final hand = _handOf(view.rivalPlayer);
    final open = !collapsible || _opponentOpen;
    final fan = ZoneMarker(
      zone: Zone(view.rivalPlayer, ZoneKind.hand),
      child: HandFan(cards: hand, catalog: view.catalog, cardHeight: height),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (collapsible)
          Semantics(
            button: true,
            expanded: open,
            child: InkWell(
              onTap: () => setState(() => _opponentOpen = !_opponentOpen),
              borderRadius: BorderRadius.circular(AppRadius.control),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 32),
                child: Row(
                  children: [
                    Expanded(
                      child: _handTitle(
                        "Opponent's hand",
                        view.rivalPlayer,
                        hand.length,
                      ),
                    ),
                    Icon(
                      open ? Icons.expand_less : Icons.expand_more,
                      color: playerColor(
                        view.rivalPlayer,
                        local: view.localPlayer,
                      ),
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          _handTitle("Opponent's hand", view.rivalPlayer, hand.length),
        if (open) ...[const SizedBox(height: 4), fan],
        // Plegada, la zona sigue en el árbol (sin ocupar espacio) para que
        // las cartas que viajan a la mano del rival tengan a dónde llegar.
        if (!open) Offstage(child: fan),
      ],
    );
  }

  /// Hand del estudiante en abanico, que se arma con la altura de carta
  /// que se le dé.
  Widget Function(double height) _playerHand({
    required String title,
    required bool interactive,
  }) {
    final match = view.match;
    final hand = _handOf(view.localPlayer);
    return (height) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _handTitle(title, view.localPlayer, hand.length),
        const SizedBox(height: 4),
        ZoneMarker(
          zone: Zone(view.localPlayer, ZoneKind.hand),
          child: HandFan(
            cards: hand,
            catalog: view.catalog,
            cardHeight: height,
            minCardHeight: height * 0.6,
            hoverLift: true,
            isHighlighted: interactive
                ? (card) => _isPlayable(match, card)
                : null,
            isDimmed: interactive ? (card) => !_isPlayable(match, card) : null,
            onTap: interactive ? (card) => _play(context, ref, card) : null,
          ),
        ),
      ],
    );
  }

  Widget _handTitle(String title, Player player, int count) => Text(
    '$title ($count)',
    style: TextStyle(
      color: playerColor(player, local: view.localPlayer),
      fontSize: 14,
      fontWeight: FontWeight.bold,
    ),
  );

  bool _isPlayable(GameMatch match, MatchCard card) {
    final local = view.localPlayer;
    return switch (card) {
      MatchCard<Item>() => match.checkEquipItem(local, card) == null,
      MatchCard<Effect>() => match.checkPlayEffect(local, card) == null,
      _ => false,
    };
  }

  void _play(BuildContext context, WidgetRef ref, MatchCard card) {
    final error = ref.read(matchControllerProvider.notifier).playCard(card);
    if (error != null) _showMessage(context, error);
  }

  String _finalText(GameMatch match) {
    final result = match.result;
    final local = view.localPlayer;
    final outcome = result.winner == null
        ? "It's a draw!"
        : result.winner == local
        ? 'You win!'
        : 'You lose.';
    final (mine, theirs) = local == Player.one
        ? (result.trophiesOfOne, result.trophiesOfTwo)
        : (result.trophiesOfTwo, result.trophiesOfOne);
    return '$outcome Trophies: $mine - $theirs';
  }
}

void _showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Botón para usar la habilidad activa del Initial Effect del estudiante.
///
/// Se ve apagado cuando no se puede usar ahora, y al tocarlo explica por
/// qué. Commitment no se usa desde aquí: aparece cuando el estudiante pierde
/// un Clash.
class _AbilityButton extends ConsumerWidget {
  const _AbilityButton({required this.view, this.compact = false});

  final MatchViewState view;

  /// Si se muestra más chico, para pantallas bajas.
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final match = view.match;
    final kind = match.activeKindOf(view.localPlayer)!;
    final name = initialEffectName(kind);
    final used = match.hasUsedActive(view.localPlayer);
    final isCommitment = kind == InitialEffectKind.commitment;
    final enabled =
        !isCommitment && match.checkUseInitialEffect(view.localPlayer) == null;
    final label = used
        ? '$name (used)'
        : isCommitment
        ? '$name (after losing a Clash)'
        : 'Use $name';
    return OutlinedButton(
      onPressed: () => _press(context, ref),
      style: OutlinedButton.styleFrom(
        foregroundColor: enabled ? Colors.amberAccent : Colors.white54,
        side: BorderSide(color: enabled ? Colors.amberAccent : Colors.white24),
        padding: EdgeInsets.symmetric(vertical: compact ? 4 : 12),
        minimumSize: compact ? const Size.fromHeight(30) : null,
        tapTargetSize: compact ? MaterialTapTargetSize.shrinkWrap : null,
      ),
      child: Text(label, style: TextStyle(fontSize: compact ? 14 : 16)),
    );
  }

  Future<void> _press(BuildContext context, WidgetRef ref) async {
    final match = view.match;
    final kind = match.activeKindOf(view.localPlayer)!;
    if (match.hasUsedActive(view.localPlayer)) {
      _showMessage(context, explain(InvalidPlayReason.alreadyUsed));
      return;
    }
    if (kind == InitialEffectKind.commitment) {
      _showMessage(context, 'You can use Commitment after you lose a Clash.');
      return;
    }
    final reason = match.checkUseInitialEffect(view.localPlayer);
    if (reason != null) {
      _showMessage(context, explain(reason));
      return;
    }

    final InitialEffectChoice? choice;
    switch (kind) {
      case InitialEffectKind.leadership || InitialEffectKind.kindness:
        choice = await confirmAbility(context, kind) ? const NoChoice() : null;
      case InitialEffectKind.honesty:
        choice = await reorderCards(
          context,
          cards: match.honestyCards(view.localPlayer),
          catalog: view.catalog,
        );
      default:
        final card = await pickCard(
          context,
          kind: kind,
          cards: match.activeOptions(view.localPlayer),
          catalog: view.catalog,
        );
        choice = card == null ? null : CardChoice(card);
    }
    if (choice == null || !context.mounted) return;

    final error = ref
        .read(matchControllerProvider.notifier)
        .useInitialEffect(choice);
    if (error != null && context.mounted) _showMessage(context, error);
  }
}

/// Etiqueta pequeña sobre una carta, por ejemplo los Clashes que le quedan.
class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black87,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(color: Colors.white, fontSize: 11),
      ),
    );
  }
}

String _remainingText(ClashDuration? remaining) => switch (remaining) {
  null => 'Leaving play',
  ClashDuration(isInfinite: true) => 'Stays forever',
  ClashDuration(:final clashes) when clashes == 1 => '1 clash left',
  ClashDuration(:final clashes) => '$clashes clashes left',
};

String _capitalize(String text) => text[0].toUpperCase() + text.substring(1);
