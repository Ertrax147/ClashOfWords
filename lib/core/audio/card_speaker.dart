import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Lee en voz alta el texto de una carta, a pedido del estudiante (RF-06,
/// CU-10 4b). Funciona sin internet con la voz del dispositivo.
abstract interface class CardSpeaker {
  /// Lee [text] en inglés; si ya estaba leyendo, empieza de nuevo.
  Future<void> speak(String text);

  /// Corta la lectura.
  Future<void> stop();
}

/// [CardSpeaker] con la voz del dispositivo (`flutter_tts`).
///
/// El motor de voz se crea recién en la primera lectura, así que abrir el
/// visor no cuesta nada. Si el dispositivo no tiene voz, falla en silencio.
class DeviceCardSpeaker implements CardSpeaker {
  FlutterTts? _tts;

  Future<FlutterTts> _engine() async {
    final existing = _tts;
    if (existing != null) return existing;
    final tts = FlutterTts();
    await tts.setLanguage('en-US');
    // Un poco más lento que lo normal: es para practicar la pronunciación.
    await tts.setSpeechRate(0.42);
    await tts.setPitch(1);
    return _tts = tts;
  }

  @override
  Future<void> speak(String text) async {
    try {
      final tts = await _engine();
      await tts.stop();
      await tts.speak(text);
    } on Object catch (error) {
      debugPrint('Card audio is not available: $error');
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _tts?.stop();
    } on Object catch (error) {
      debugPrint('Could not stop the card audio: $error');
    }
  }
}

/// El lector de cartas de la app; las pruebas lo reemplazan por uno falso.
final cardSpeakerProvider = Provider<CardSpeaker>((ref) => DeviceCardSpeaker());
