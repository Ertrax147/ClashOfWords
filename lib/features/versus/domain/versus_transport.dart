import 'versus_message.dart';

/// Conexión entre dos tablets cercanas para el 1 vs 1 local (RF-16).
///
/// La implementación real usa Google Nearby Connections, sin internet; los
/// tests usan una en memoria. Todo lo que pasa llega por [events].
///
/// Cada tablet busca y se anuncia a la vez. El que desafía pide la conexión
/// ([challenge]) y será el host; el desafiado la acepta o la rechaza
/// ([answerChallenge]).
abstract interface class VersusTransport {
  /// Lo que pasa en la conexión, en orden.
  Stream<TransportEvent> get events;

  /// Pide los permisos que la conexión necesita. Devuelve `false` si el
  /// estudiante no los dio o el servicio de ubicación está apagado.
  Future<bool> ensurePermissions();

  /// Empieza a anunciarse con el nombre [name] y a buscar tablets cercanas.
  ///
  /// Una cosa puede fallar sin la otra: si se anuncia pero no busca, las
  /// demás tablets la ven y la pueden desafiar, aunque ella no las vea.
  Future<SearchStatus> startSearching(String name);

  /// Deja de anunciarse y de buscar. No corta una conexión ya hecha.
  Future<void> stopSearching();

  /// Desafía a [peerId] presentándose como [name].
  Future<void> challenge(String peerId, String name);

  /// Acepta o rechaza el desafío de [peerId].
  Future<void> answerChallenge(String peerId, {required bool accept});

  /// Envía [message] a [peerId], que debe estar conectado.
  Future<void> send(String peerId, VersusMessage message);

  /// Corta todas las conexiones y deja de buscar.
  Future<void> disconnect();
}

/// Qué partes de la búsqueda funcionaron.
final class SearchStatus {
  /// Crea el resultado.
  const SearchStatus({required this.advertising, required this.discovering});

  /// Si esta tablet se anuncia: las demás la pueden ver.
  final bool advertising;

  /// Si esta tablet busca: ve a las demás.
  final bool discovering;
}

/// Algo que pasó en la conexión.
sealed class TransportEvent {
  const TransportEvent(this.peerId);

  /// Tablet a la que se refiere.
  final String peerId;
}

/// Apareció una tablet cercana que se anuncia con [name].
final class PeerFound extends TransportEvent {
  /// Crea el evento.
  const PeerFound(super.peerId, this.name);

  /// Nombre con que se anuncia (ver [PeerName]).
  final String name;
}

/// Una tablet cercana dejó de anunciarse.
final class PeerLost extends TransportEvent {
  /// Crea el evento.
  const PeerLost(super.peerId);
}

/// [name] desafía a esta tablet.
final class ChallengeReceived extends TransportEvent {
  /// Crea el evento.
  const ChallengeReceived(super.peerId, this.name);

  /// Nombre con que se presenta quien desafía.
  final String name;
}

/// Quedó hecha la conexión con [peerId].
final class PeerConnected extends TransportEvent {
  /// Crea el evento.
  const PeerConnected(super.peerId);
}

/// No se pudo conectar con [peerId]: rechazó el desafío o falló la
/// conexión.
final class ConnectionFailed extends TransportEvent {
  /// Crea el evento.
  const ConnectionFailed(super.peerId, {this.rejected = false});

  /// Si el otro rechazó el desafío.
  final bool rejected;
}

/// Se perdió la conexión con [peerId].
final class PeerDisconnected extends TransportEvent {
  /// Crea el evento.
  const PeerDisconnected(super.peerId);
}

/// Una línea del registro de la conexión, para ver en la tablet qué pasa
/// (por ejemplo, qué respondió Nearby a cada paso).
final class TransportLog extends TransportEvent {
  /// Crea la línea.
  const TransportLog(this.text) : super('');

  /// Lo que pasó, en inglés.
  final String text;
}

/// Llegó [message] de [peerId].
final class MessageReceived extends TransportEvent {
  /// Crea el evento.
  const MessageReceived(super.peerId, this.message);

  /// Mensaje recibido.
  final VersusMessage message;
}

/// Nombre con que se anuncia una tablet: el del estudiante y, mientras
/// espera reconectarse a una partida, una marca de esa partida (RF-18).
///
/// Así el host reconoce al mismo rival aunque Nearby le dé otro id.
final class PeerName {
  /// Crea el nombre de [username], con la marca [matchTag] si la hay.
  const PeerName(this.username, [this.matchTag]);

  /// Lee un nombre anunciado.
  factory PeerName.parse(String raw) {
    final at = raw.lastIndexOf(_separator);
    final tag = at < 0 ? null : raw.substring(at + 1);
    // Un "#" en el nombre del estudiante no es una marca.
    return tag == null || !_tagPattern.hasMatch(tag)
        ? PeerName(raw)
        : PeerName(raw.substring(0, at), tag);
  }

  static const _separator = '#';
  static final _tagPattern = RegExp(r'^[0-9a-f]{8}$');

  /// Nombre del estudiante.
  final String username;

  /// Marca de la partida que se quiere retomar, o `null`.
  final String? matchTag;

  /// Marca corta de la partida [matchId].
  static String tagOf(String matchId) => matchId.substring(0, 8);

  @override
  String toString() =>
      matchTag == null ? username : '$username$_separator$matchTag';
}
