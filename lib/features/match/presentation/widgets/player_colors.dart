import 'package:flutter/material.dart';
import 'package:game_engine/game_engine.dart';

import '../match_controller.dart';

/// Color del estudiante en la mesa: bordes, contadores y resultado.
const humanColor = Color(0xFF42A5F5);

/// Color del rival en la mesa.
const systemColor = Color(0xFFEF5350);

/// Color de [player], para ver de un vistazo de quién es cada zona y quién
/// va ganando. [local] es el jugador de esta tablet, que va en azul.
Color playerColor(Player player, {Player local = humanPlayer}) =>
    player == local ? humanColor : systemColor;
