import 'package:flutter/material.dart';
import 'package:game_engine/game_engine.dart';

/// Color de cada [Rarity], el mismo en el panel del profesor y en la app del
/// alumno: gris, verde, azul, morado y dorado.
Color rarityAccent(Rarity rarity) => switch (rarity) {
  Rarity.common => const Color(0xFF9CA3AF),
  Rarity.uncommon => const Color(0xFF34D399),
  Rarity.rare => const Color(0xFF60A5FA),
  Rarity.epic => const Color(0xFFC084FC),
  Rarity.legendary => const Color(0xFFFBBF24),
};

/// Color de una carta: el de su Rarity, o dorado si no tiene (Initial Effect).
Color accentOfCard(GameCard card) => switch (card) {
  Creature(:final rarity) => rarityAccent(rarity),
  Item(:final rarity) => rarityAccent(rarity),
  Effect(:final rarity) => rarityAccent(rarity),
  InitialEffect() => const Color(0xFFFBBF24),
};
