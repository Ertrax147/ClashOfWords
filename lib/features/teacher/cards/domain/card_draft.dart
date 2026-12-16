import 'package:game_engine/game_engine.dart';

/// Tipos de carta que el profesor puede crear. Los Initial Effects no se
/// crean desde el panel: tienen lógica fija en el motor (CU-02).
enum NewCardKind {
  /// Creature con una sola Class.
  creature('Creature'),

  /// Item con 0 o más Class.
  item('Item'),

  /// Effect con Duration y habilidades.
  effect('Effect');

  const NewCardKind(this.label);

  /// Nombre visible.
  final String label;
}

/// Tipos de habilidad que el motor ya entiende y se pueden elegir al crear
/// una carta.
enum AbilityKind {
  /// Cambia Power, Rarity o Class de unas Creatures.
  statModifier('Change stats'),

  /// Saca del juego a las Creatures rivales de una Class.
  discardEnemyCreatures('Discard enemy creatures'),

  /// Impide al rival jugar Items o Effects.
  forbidEnemyPlays('Forbid enemy plays');

  const AbilityKind(this.label);

  /// Nombre visible.
  final String label;
}

/// Habilidad que el profesor arma en el formulario.
class AbilityDraft {
  /// Crea la habilidad de tipo [kind].
  AbilityDraft({
    this.kind = AbilityKind.statModifier,
    this.target = AbilityTarget.own,
    this.powerDelta = 0,
    this.rarity,
    this.addedClass = '',
    this.filterClass = '',
    this.forbidItems = false,
    this.forbidEffects = false,
  });

  /// Qué hace.
  AbilityKind kind;

  /// A quién apunta, solo para [AbilityKind.statModifier].
  AbilityTarget target;

  /// Cambio de Power, solo para [AbilityKind.statModifier].
  int powerDelta;

  /// Rarity que da, solo para [AbilityKind.statModifier].
  Rarity? rarity;

  /// Class que agrega, solo para [AbilityKind.statModifier]. Vacío si no.
  String addedClass;

  /// Class de las Creatures a las que afecta. Vacío si a todas.
  String filterClass;

  /// Prohíbe Items, solo para [AbilityKind.forbidEnemyPlays].
  bool forbidItems;

  /// Prohíbe Effects, solo para [AbilityKind.forbidEnemyPlays].
  bool forbidEffects;

  /// Si la habilidad hace algo (el motor rechaza una que no cambia nada).
  bool get isValid => switch (kind) {
    AbilityKind.statModifier =>
      powerDelta != 0 || rarity != null || addedClass.trim().isNotEmpty,
    AbilityKind.discardEnemyCreatures => true,
    AbilityKind.forbidEnemyPlays => forbidItems || forbidEffects,
  };

  /// La habilidad en el formato de `cards.json`.
  Map<String, dynamic> toJson() {
    final filter = filterClass.trim();
    return switch (kind) {
      AbilityKind.statModifier => {
        'type': 'statModifier',
        'target': target.name,
        if (filter.isNotEmpty) 'classes': [filter],
        if (powerDelta != 0) 'power': powerDelta,
        if (rarity != null) 'rarity': rarity!.name,
        if (addedClass.trim().isNotEmpty) 'addedClass': addedClass.trim(),
      },
      AbilityKind.discardEnemyCreatures => {
        'type': 'discardEnemyCreatures',
        if (filter.isNotEmpty) 'classes': [filter],
      },
      AbilityKind.forbidEnemyPlays => {
        'type': 'forbidEnemyPlays',
        if (forbidItems) 'items': true,
        if (forbidEffects) 'effects': true,
      },
    };
  }
}

/// Problema de un [CardDraft], con un texto para el profesor.
enum DraftIssue {
  /// Falta el nombre.
  missingName('Enter a name.'),

  /// Ya hay una carta con ese nombre.
  nameTaken('There is already a card with that name.'),

  /// Falta la Class de la Creature.
  missingClass('Choose a Class.'),

  /// El Power está fuera del rango permitido.
  powerOutOfRange('Power must be between 0 and 9.'),

  /// Una habilidad no cambia nada.
  emptyAbility('Every ability must do something.'),

  /// Un Effect sin habilidades.
  noAbilities('An Effect needs at least one ability.');

  const DraftIssue(this.message);

  /// Texto en inglés para mostrar.
  final String message;
}

/// Carta nueva que arma el profesor (CU-02).
///
/// Se valida y se convierte al formato de `cards.json`, el mismo que lee el
/// catálogo, así que el motor la trata como a cualquier otra carta.
class CardDraft {
  /// Crea un borrador de [kind].
  CardDraft(this.kind);

  /// Tipo de carta.
  NewCardKind kind;

  /// Nombre en inglés.
  String name = '';

  /// Rarity.
  Rarity rarity = Rarity.common;

  /// Class de la Creature (una sola).
  String cardClass = '';

  /// Class del Item (0 o más).
  Set<String> classes = {};

  /// Power de la Creature.
  int power = 1;

  /// Power que da el Item.
  int powerBonus = 1;

  /// Clashes que dura la Creature o el Effect; `null` es infinita.
  int? duration = 1;

  /// Habilidades de la Creature o del Effect.
  List<AbilityDraft> abilities = [];

  /// Los problemas del borrador. [takenNames] son los nombres ya usados, en
  /// minúsculas.
  List<DraftIssue> issues({Set<String> takenNames = const {}}) {
    final trimmed = name.trim();
    return [
      if (trimmed.isEmpty) DraftIssue.missingName,
      if (trimmed.isNotEmpty && takenNames.contains(trimmed.toLowerCase()))
        DraftIssue.nameTaken,
      if (kind == NewCardKind.creature && cardClass.trim().isEmpty)
        DraftIssue.missingClass,
      if (kind == NewCardKind.creature &&
          (power < Creature.minPower || power > Creature.maxPower))
        DraftIssue.powerOutOfRange,
      if (kind != NewCardKind.item && abilities.any((a) => !a.isValid))
        DraftIssue.emptyAbility,
      if (kind == NewCardKind.effect && abilities.isEmpty)
        DraftIssue.noAbilities,
    ];
  }

  /// El id estable de la carta: el nombre en minúsculas con guiones, con un
  /// número si [takenIds] ya tiene ese.
  String idFor(Set<String> takenIds) {
    final base = name
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final slug = base.isEmpty ? 'card' : base;
    var id = slug;
    for (var n = 2; takenIds.contains(id); n++) {
      id = '$slug-$n';
    }
    return id;
  }

  /// La carta en el formato de `cards.json`.
  Map<String, dynamic> toJson(String id) => switch (kind) {
    NewCardKind.creature => {
      'id': id,
      'type': 'creature',
      'name': name.trim(),
      'rarity': rarity.name,
      'class': cardClass.trim(),
      'power': power,
      'duration': duration ?? 'infinite',
      if (abilities.isNotEmpty)
        'abilities': [for (final a in abilities) a.toJson()],
    },
    NewCardKind.item => {
      'id': id,
      'type': 'item',
      'name': name.trim(),
      'rarity': rarity.name,
      'classes': classes.toList()..sort(),
      'powerBonus': powerBonus,
    },
    NewCardKind.effect => {
      'id': id,
      'type': 'effect',
      'name': name.trim(),
      'rarity': rarity.name,
      'duration': duration ?? 'infinite',
      'abilities': [for (final a in abilities) a.toJson()],
    },
  };
}
