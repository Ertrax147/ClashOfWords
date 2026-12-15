import '../entities/ability.dart';
import '../entities/game_card.dart';
import '../entities/initial_effect_kind.dart';
import '../match/game_match.dart';
import '../match/initial_effect_choice.dart';
import '../match/match_card.dart';
import '../match/player.dart';
import '../rules/clash_resolver.dart';
import '../rules/clash_stats.dart';
import 'easy_opponent.dart';
import 'system_opponent.dart';

/// Rival del sistema en nivel Normal (RF-15).
///
/// Juega parecido al nivel Fácil, pero decide cuándo le conviene usar la
/// habilidad activa de su Initial Effect y si usa Commitment al perder un
/// Clash. Nunca hace una jugada que la partida rechace: todo se consulta
/// antes con `check…`.
///
/// Criterios, por Initial Effect:
/// - Recycle: la Creature de más Power de su Discard Stack.
/// - Responsibility: el Item que calza con más Creatures que le quedan en el
///   Deck.
/// - Leadership: solo si su Creature ya tiene un Item y va ganando el Clash.
/// - Kindness: en cuanto puede, salvo que al Deck rival le quede una carta y
///   no vaya ganando en trofeos.
/// - Loyalty: la Creature propia del Trophy Stack rival que vale más trofeos.
/// - Honesty: solo en el primer Clash; la Creature más fuerte arriba en su
///   Deck y la más débil arriba en el del rival.
/// - Creativity: si va perdiendo y alguna Creature de su Deck ganaría el
///   Clash; elige la que gana por más. Se usa antes de equipar.
/// - Generosity: un Item del rival que pueda equipar o un Effect que lo
///   perjudique, y lo juega en el mismo turno.
/// - Commitment: si perder le cuesta dos trofeos o más, o si le queda poco
///   Deck; mueve la Creature de su Trophy Stack que vale más.
///
/// El orden del turno es Creatividad, Items y Effects, Generosity,
/// Leadership y el resto de las activas.
final class NormalOpponent implements SystemOpponent {
  /// Crea el rival que controla al jugador [player].
  const NormalOpponent(this.player);

  /// Jugador que controla el sistema.
  final Player player;

  /// Cartas que le quedan al Deck propio para considerar que "queda poco
  /// Deck" al decidir Commitment.
  static const int lowDeck = 2;

  /// Juega las cartas de su Hand y su habilidad activa en el Clash actual de
  /// [match], en el orden que le conviene.
  ///
  /// Debe llamarse en la fase [MatchPhase.play]. Devuelve las jugadas que
  /// hizo, en orden. Si una jugada termina la partida, deja de jugar.
  @override
  List<OpponentPlay> playTurn(GameMatch match) {
    final plays = <OpponentPlay>[];
    if (match.phase != MatchPhase.play) return plays;
    _useCreativity(match, plays);
    _playHand(match, plays);
    _useGenerosity(match, plays);
    _useLeadership(match, plays);
    // Solo se puede usar una activa por partida, así que de estas como mucho
    // una hace algo.
    _useRecycle(match, plays);
    _useResponsibility(match, plays);
    _useKindness(match, plays);
    _useLoyalty(match, plays);
    _useHonesty(match, plays);
    return plays;
  }

  /// Usa Commitment si el Clash que pierde le cuesta dos trofeos o más, o si
  /// le queda poco Deck; mueve la Creature de su Trophy Stack que vale más.
  ///
  /// Devuelve `null` si no es él quien debe decidir, si no le conviene o si
  /// la partida rechaza la jugada.
  @override
  InitialEffectChoice? commitmentChoice(GameMatch match) {
    if (match.awaitingCommitment != player) return null;
    if (match.activeKindOf(player) != InitialEffectKind.commitment) {
      return null;
    }
    final lowDeck = match.area(player).deck.length <= NormalOpponent.lowDeck;
    if (_cardsAtStake(match) < 2 && !lowDeck) return null;
    final options = match.activeOptions(player);
    final choice = options.isEmpty
        ? const NoChoice()
        : CardChoice(_mostValuable(match.area(player).trophyStack, options));
    if (match.checkUseInitialEffect(player, choice) != null) return null;
    return choice;
  }

  /// Cartas que pasan al Trophy Stack del rival si el Clash se aplica: la
  /// Creature en la mesa con sus Items y las apartadas por un Tie.
  int _cardsAtStake(GameMatch match) {
    final area = match.area(player);
    final inPlay = area.creatureInPlay;
    return (inPlay == null ? 0 : 1 + inPlay.items.length) +
        area.tiedCards.length;
  }

  /// Equipa los Items y juega los Effects que las reglas permitan.
  void _playHand(GameMatch match, List<OpponentPlay> plays) {
    for (final card in match.area(player).hand) {
      if (match.phase != MatchPhase.play) return;
      switch (card) {
        case MatchCard<Item>() when match.checkEquipItem(player, card) == null:
          match.equipItem(player, card);
          plays.add(EquippedItem(card));
        case MatchCard<Effect>()
            when match.checkPlayEffect(player, card) == null:
          match.playEffect(player, card);
          plays.add(PlayedEffect(card));
        default:
          break;
      }
    }
  }

  /// Juega [card] si sigue en su Hand y las reglas lo permiten. Se usa con
  /// la carta que roba Generosity, que no estaba en la Hand al empezar el
  /// turno.
  void _playCard(GameMatch match, MatchCard card, List<OpponentPlay> plays) {
    if (match.phase != MatchPhase.play) return;
    if (!match.area(player).hand.contains(card)) return;
    switch (card) {
      case MatchCard<Item>() when match.checkEquipItem(player, card) == null:
        match.equipItem(player, card);
        plays.add(EquippedItem(card));
      case MatchCard<Effect>() when match.checkPlayEffect(player, card) == null:
        match.playEffect(player, card);
        plays.add(PlayedEffect(card));
      default:
        break;
    }
  }

  /// Usa [choice] si la partida lo permite y anota la jugada.
  bool _use(
    GameMatch match,
    InitialEffectChoice choice,
    List<OpponentPlay> plays,
  ) {
    if (match.checkUseInitialEffect(player, choice) != null) return false;
    final kind = match.activeKindOf(player)!;
    match.useInitialEffect(player, choice);
    plays.add(UsedInitialEffect(kind: kind, choice: choice));
    return true;
  }

  /// Si [mine] ganaría el Clash contra [theirs]. Los dos son valores
  /// efectivos, con [mine] como primer lado.
  bool _wins(ClashStats mine, ClashStats theirs) {
    final result = resolveClash(mine, theirs);
    return result is ClashWin && result.winner == ClashSide.first;
  }

  /// Bonus de Power que los Effects y las pasivas agregan a la Creature en la
  /// mesa, para estimar el de una Creature del Deck que la reemplace.
  int _currentPowerBonus(GameMatch match, ClashStats effective) {
    final inPlay = match.area(player).creatureInPlay;
    if (inPlay == null) return 0;
    return effective.power - inPlay.stats.power;
  }

  /// Creativity: si va perdiendo el Clash y su Deck tiene una Creature que lo
  /// ganaría, juega la que gana por más. Se llama antes de equipar, porque
  /// reemplaza a la Creature en la mesa y su Item va al Discard Stack.
  void _useCreativity(GameMatch match, List<OpponentPlay> plays) {
    if (match.activeKindOf(player) != InitialEffectKind.creativity) return;
    final mine = match.statsOf(player);
    final theirs = match.statsOf(player.opponent);
    if (mine == null || theirs == null) return;
    // Si ya gana el Clash, no hay nada que mejorar.
    if (_wins(mine, theirs)) return;
    final bonus = _currentPowerBonus(match, mine);
    MatchCard<Creature>? best;
    var bestMargin = 0;
    for (final card
        in match.activeOptions(player).whereType<MatchCard<Creature>>()) {
      var stats = ClashStats.equipped(card.card, const []);
      if (bonus != 0) {
        stats = stats.applyModifiers([
          StatModifier(target: AbilityTarget.own, powerDelta: bonus),
        ]);
      }
      if (!_wins(stats, theirs)) continue;
      final margin = stats.power - theirs.power;
      if (best == null || margin > bestMargin) {
        best = card;
        bestMargin = margin;
      }
    }
    if (best == null) return;
    _use(match, CardChoice(best), plays);
  }

  /// Generosity: roba de la Hand rival un Item que pueda equipar, o un Effect
  /// que perjudique al rival, y lo juega en el mismo turno.
  void _useGenerosity(GameMatch match, List<OpponentPlay> plays) {
    if (match.activeKindOf(player) != InitialEffectKind.generosity) return;
    final stolen = _usefulCardOf(match, match.activeOptions(player));
    if (stolen == null) return;
    if (!_use(match, CardChoice(stolen), plays)) return;
    _playCard(match, stolen, plays);
  }

  /// Item que el rival tiene en la Hand y que el sistema puede equipar, o un
  /// Effect que perjudique al rival; `null` si no hay ninguno.
  MatchCard? _usefulCardOf(GameMatch match, List<MatchCard> options) {
    MatchCard? best;
    var bestBonus = -1;
    for (final card in options) {
      if (card is MatchCard<Item> && _canEquip(match, card)) {
        if (card.card.powerBonus > bestBonus) {
          best = card;
          bestBonus = card.card.powerBonus;
        }
      }
    }
    if (best != null) return best;
    for (final card in options) {
      if (card is MatchCard<Effect> && _harmsRival(card.card)) return card;
    }
    return null;
  }

  /// Si el Item podría equiparse a la Creature en la mesa, para decidir antes
  /// de robarlo. La partida lo vuelve a comprobar al equipar.
  bool _canEquip(GameMatch match, MatchCard<Item> item) {
    final inPlay = match.area(player).creatureInPlay;
    if (inPlay == null) return false;
    if (inPlay.items.isNotEmpty &&
        !match.hasPassive(player, InitialEffectKind.responsibility)) {
      return false;
    }
    final stats = match.statsOf(player);
    if (stats == null) return false;
    if (!item.card.isUniversal &&
        !item.card.classes.any(stats.classes.contains)) {
      return false;
    }
    return !item.card.forbiddenRarities.contains(stats.rarity);
  }

  /// Si [effect] castiga al rival: le saca Creature o le impide jugar, o le
  /// baja sus valores.
  bool _harmsRival(Effect effect) => effect.abilities.any(
    (ability) => switch (ability) {
      DiscardEnemyCreatures() || ForbidEnemyPlays() => true,
      StatModifier(target: AbilityTarget.enemy) =>
        ability.powerDelta < 0 ||
            ability.rarity != null ||
            ability.addedClass != null,
      _ => false,
    },
  );

  /// Leadership: solo si la Creature ya tiene un Item y va ganando el Clash.
  void _useLeadership(GameMatch match, List<OpponentPlay> plays) {
    if (match.activeKindOf(player) != InitialEffectKind.leadership) return;
    final inPlay = match.area(player).creatureInPlay;
    if (inPlay == null || inPlay.items.isEmpty) return;
    final mine = match.statsOf(player);
    final theirs = match.statsOf(player.opponent);
    if (mine == null || theirs == null || !_wins(mine, theirs)) return;
    _use(match, const NoChoice(), plays);
  }

  /// Recycle: la Creature de más Power de su Discard Stack.
  void _useRecycle(GameMatch match, List<OpponentPlay> plays) {
    if (match.activeKindOf(player) != InitialEffectKind.recycle) return;
    final creatures = match
        .activeOptions(player)
        .whereType<MatchCard<Creature>>()
        .toList();
    if (creatures.isEmpty) return;
    creatures.sort((a, b) => b.card.power.compareTo(a.card.power));
    _use(match, CardChoice(creatures.first), plays);
  }

  /// Responsibility: el Item de su Discard Stack que calza con más Creatures
  /// que le quedan en el Deck.
  void _useResponsibility(GameMatch match, List<OpponentPlay> plays) {
    if (match.activeKindOf(player) != InitialEffectKind.responsibility) return;
    final items = match
        .activeOptions(player)
        .whereType<MatchCard<Item>>()
        .toList();
    if (items.isEmpty) return;
    final creatures = match.area(player).deck.whereType<MatchCard<Creature>>();
    int fits(MatchCard<Item> item) => creatures
        .where((creature) => item.card.canBeEquippedTo(creature.card))
        .length;
    items.sort((a, b) {
      final byFits = fits(b).compareTo(fits(a));
      return byFits != 0
          ? byFits
          : b.card.powerBonus.compareTo(a.card.powerBonus);
    });
    _use(match, CardChoice(items.first), plays);
  }

  /// Kindness: en cuanto puede, salvo que al Deck rival le quede una carta y
  /// el sistema no vaya ganando en trofeos (ahí la partida terminaría en su
  /// contra).
  void _useKindness(GameMatch match, List<OpponentPlay> plays) {
    if (match.activeKindOf(player) != InitialEffectKind.kindness) return;
    final rivalDeck = match.area(player.opponent).deck.length;
    if (rivalDeck <= 1 && !_winningOnTrophies(match)) return;
    _use(match, const NoChoice(), plays);
  }

  /// Si el sistema tiene más cartas que el rival en su Trophy Stack.
  bool _winningOnTrophies(GameMatch match) =>
      match.area(player).trophyStack.length >
      match.area(player.opponent).trophyStack.length;

  /// Loyalty: la Creature propia que está en el Trophy Stack rival y vale más
  /// trofeos, contando sus Items.
  void _useLoyalty(GameMatch match, List<OpponentPlay> plays) {
    if (match.activeKindOf(player) != InitialEffectKind.loyalty) return;
    final options = match
        .activeOptions(player)
        .whereType<MatchCard<Creature>>()
        .toList();
    if (options.isEmpty) return;
    options.sort((a, b) {
      final stack = match.area(player.opponent).trophyStack;
      final byValue = _trophyValue(stack, b).compareTo(_trophyValue(stack, a));
      return byValue != 0 ? byValue : b.card.power.compareTo(a.card.power);
    });
    _use(match, CardChoice(options.first), plays);
  }

  /// Honesty: solo en el primer Clash. Deja la Creature más fuerte arriba en
  /// su Deck y la más débil arriba en el del rival; el resto conserva su
  /// orden.
  void _useHonesty(GameMatch match, List<OpponentPlay> plays) {
    if (match.activeKindOf(player) != InitialEffectKind.honesty) return;
    if (match.lastClashResult != null) return;
    final cards = match.honestyCards(player);
    if (cards.own.isEmpty && cards.enemy.isEmpty) return;
    _use(
      match,
      ReorderChoice(
        own: _withStrongestFirst(cards.own),
        enemy: _withWeakestFirst(cards.enemy),
      ),
      plays,
    );
  }

  /// Reordena [cards] con la Creature de más Power primero. Si no hay
  /// Creatures, deja el orden igual.
  List<MatchCard> _withStrongestFirst(List<MatchCard> cards) =>
      _withCreatureFirst(cards, (a, b) => b.card.power.compareTo(a.card.power));

  /// Reordena [cards] con la Creature de menos Power primero.
  List<MatchCard> _withWeakestFirst(List<MatchCard> cards) =>
      _withCreatureFirst(cards, (a, b) => a.card.power.compareTo(b.card.power));

  List<MatchCard> _withCreatureFirst(
    List<MatchCard> cards,
    int Function(MatchCard<Creature>, MatchCard<Creature>) compare,
  ) {
    final creatures = cards.whereType<MatchCard<Creature>>().toList();
    if (creatures.isEmpty) return cards;
    creatures.sort(compare);
    final first = creatures.first;
    return [
      first,
      for (final card in cards)
        if (card != first) card,
    ];
  }

  /// Cartas que aporta [card] al Trophy Stack [stack]: ella y los Items que
  /// la siguen hasta la próxima Creature.
  int _trophyValue(List<MatchCard> stack, MatchCard card) {
    final start = stack.indexOf(card);
    if (start < 0) return 1;
    var value = 1;
    for (var i = start + 1; i < stack.length; i++) {
      if (stack[i] is MatchCard<Creature>) break;
      if (stack[i] is MatchCard<Item>) value++;
    }
    return value;
  }

  /// La carta de [options] que aporta más cartas a [stack].
  MatchCard _mostValuable(List<MatchCard> stack, List<MatchCard> options) {
    var best = options.first;
    var bestValue = _trophyValue(stack, best);
    for (final option in options.skip(1)) {
      final value = _trophyValue(stack, option);
      if (value > bestValue) {
        best = option;
        bestValue = value;
      }
    }
    return best;
  }
}
