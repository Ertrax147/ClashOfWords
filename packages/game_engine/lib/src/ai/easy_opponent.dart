import '../entities/game_card.dart';
import '../entities/initial_effect_kind.dart';
import '../match/game_match.dart';
import '../match/initial_effect_choice.dart';
import '../match/match_card.dart';
import '../match/player.dart';
import 'system_opponent.dart';

/// Jugada que hizo el rival del sistema, para mostrarla en la interfaz.
///
/// Es `sealed`: un `switch` sobre una jugada obliga a contemplar todos los
/// tipos. Los que juegan una carta la exponen en `card`; usar la habilidad
/// activa del Initial Effect no juega ninguna y expone la elección.
sealed class OpponentPlay {
  const OpponentPlay();
}

/// El rival equipó un Item a su Creature.
final class EquippedItem extends OpponentPlay {
  /// Crea la jugada de equipar [card].
  const EquippedItem(this.card);

  /// Item que equipó.
  final MatchCard card;
}

/// El rival jugó un Effect.
final class PlayedEffect extends OpponentPlay {
  /// Crea la jugada de jugar [card].
  const PlayedEffect(this.card);

  /// Effect que jugó.
  final MatchCard card;
}

/// El rival usó la habilidad activa de su Initial Effect (RF-10, CU-09).
final class UsedInitialEffect extends OpponentPlay {
  /// Crea la jugada de usar la activa [kind] con la elección [choice].
  const UsedInitialEffect({required this.kind, required this.choice});

  /// Habilidad activa que usó. Con Empathy es la que copió del rival.
  final InitialEffectKind kind;

  /// Lo que eligió al usarla ([NoChoice], [CardChoice] o [ReorderChoice]).
  final InitialEffectChoice choice;
}

/// Rival del sistema en nivel Fácil (RF-15).
///
/// Juega sin estrategia: en cada Clash equipa los Items que le permitan las
/// reglas, juega todos sus Effects y usa la habilidad activa de su Initial
/// Effect apenas puede, eligiendo la primera opción que le ofrezca la
/// partida. Con Honesty deja los Decks como estaban. Si pierde un Clash con
/// Commitment, siempre lo usa.
final class EasyOpponent implements SystemOpponent {
  /// Crea el rival que controla al jugador [player].
  const EasyOpponent(this.player);

  /// Jugador que controla el sistema.
  final Player player;

  /// Juega las cartas de su Hand y su habilidad activa en el Clash actual de
  /// [match].
  ///
  /// Debe llamarse en la fase [MatchPhase.play]. Devuelve las jugadas que
  /// hizo, en orden. Si un Effect termina la partida (por ejemplo, porque el
  /// rival se queda sin Creatures), deja de jugar.
  @override
  List<OpponentPlay> playTurn(GameMatch match) {
    final plays = <OpponentPlay>[];
    if (match.phase != MatchPhase.play) return plays;
    _useActive(match, plays);
    for (final card in match.area(player).hand) {
      if (match.phase != MatchPhase.play) break;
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
    return plays;
  }

  /// Usa Commitment en el primer Clash que pierde, moviendo la primera
  /// Creature de su Trophy Stack si la partida se lo exige.
  ///
  /// Devuelve `null` si no es él quien debe decidir, o si la partida rechaza
  /// la jugada.
  @override
  InitialEffectChoice? commitmentChoice(GameMatch match) {
    if (match.awaitingCommitment != player) return null;
    if (match.activeKindOf(player) != InitialEffectKind.commitment) {
      return null;
    }
    final options = match.activeOptions(player);
    final choice = options.isEmpty
        ? const NoChoice()
        : CardChoice(options.first);
    if (match.checkUseInitialEffect(player, choice) != null) return null;
    return choice;
  }

  /// Usa la habilidad activa de su Initial Effect si la partida la permite
  /// ahora, con la primera opción disponible.
  void _useActive(GameMatch match, List<OpponentPlay> plays) {
    final kind = match.activeKindOf(player);
    if (kind == null) return;
    final choice = kind == InitialEffectKind.honesty
        ? _sameOrder(match)
        : _firstOption(match);
    if (choice == null) return;
    if (match.checkUseInitialEffect(player, choice) != null) return;
    match.useInitialEffect(player, choice);
    plays.add(UsedInitialEffect(kind: kind, choice: choice));
  }

  /// Honesty sin estrategia: el mismo orden que ya tenían los Decks.
  InitialEffectChoice? _sameOrder(GameMatch match) {
    final cards = match.honestyCards(player);
    if (cards.own.isEmpty && cards.enemy.isEmpty) return null;
    return ReorderChoice(own: cards.own, enemy: cards.enemy);
  }

  /// Primera carta que ofrece la habilidad, o [NoChoice] si no pide ninguna.
  InitialEffectChoice _firstOption(GameMatch match) {
    final options = match.activeOptions(player);
    return options.isEmpty ? const NoChoice() : CardChoice(options.first);
  }
}
