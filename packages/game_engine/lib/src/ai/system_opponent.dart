import '../match/game_match.dart';
import '../match/initial_effect_choice.dart';
import 'easy_opponent.dart';

/// Rival controlado por el sistema (RF-15).
///
/// La partida le pide que juegue el Clash actual y, si pierde con
/// Commitment, que decida si lo usa. Cada nivel ([EasyOpponent],
/// [NormalOpponent]) decide distinto, pero ninguno puede hacer una jugada que
/// la partida rechace: siempre consultan antes ([GameMatch.checkEquipItem],
/// [GameMatch.checkPlayEffect], [GameMatch.checkUseInitialEffect]).
abstract interface class SystemOpponent {
  /// Juega las cartas de su Hand en el Clash actual de [match] y usa la
  /// habilidad activa de su Initial Effect si corresponde.
  ///
  /// Debe llamarse en la fase [MatchPhase.play]. Devuelve las jugadas que
  /// hizo, en orden. Si una jugada termina la partida deja de jugar.
  List<OpponentPlay> playTurn(GameMatch match);

  /// Elección con la que usa Commitment tras perder un Clash, o `null` si
  /// decide no usarlo.
  ///
  /// Debe llamarse cuando [GameMatch.awaitingCommitment] es el rival. Si
  /// devuelve una elección, la partida la aplica con
  /// [GameMatch.useInitialEffect]; si devuelve `null`, con
  /// [GameMatch.declineCommitment].
  InitialEffectChoice? commitmentChoice(GameMatch match);
}
