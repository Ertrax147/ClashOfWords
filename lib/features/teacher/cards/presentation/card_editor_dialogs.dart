import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../catalog/catalog_providers.dart';
import '../../../catalog/data/models/card_model.dart';
import '../../../catalog/domain/card_catalog.dart';
import '../../../catalog/domain/catalog_admin_repository.dart';
import '../../presentation/widgets/teacher_widgets.dart';
import '../domain/card_draft.dart';

/// Edita una carta del catálogo: nombre, descripción, traducción, imagen,
/// audio y si está activa (CU-02). En un Initial Effect solo se editan el
/// nombre, la imagen, el audio y la traducción.
///
/// Devuelve `true` si se guardó algo.
Future<bool> showCardEditorDialog(
  BuildContext context,
  CatalogEntry entry,
) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => PopIn(child: _CardEditorDialog(entry: entry)),
  );
  return saved ?? false;
}

/// Crea una carta nueva: Creature con una Class, Item con 0 o más, o Effect.
/// Los Initial Effects no se crean desde el panel (CU-02).
///
/// Devuelve `true` si se creó.
Future<bool> showNewCardDialog(BuildContext context) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => const PopIn(child: _NewCardDialog()),
  );
  return saved ?? false;
}

/// Revisa que [path] sea un asset que existe en la app.
Future<bool> assetExists(String path) async {
  try {
    await rootBundle.load(path);
    return true;
  } on Object {
    return false;
  }
}

/// Mensaje cuando una ruta no es un asset de la app. La imagen desde un
/// archivo o una dirección web llega con las dependencias de selección de
/// archivos y de descarga.
const imageNotFoundMessage =
    'That image is not in the app. Use a path like assets/cards/<name>.jpg.';

class _CardEditorDialog extends ConsumerStatefulWidget {
  const _CardEditorDialog({required this.entry});

  final CatalogEntry entry;

  @override
  ConsumerState<_CardEditorDialog> createState() => _CardEditorDialogState();
}

class _CardEditorDialogState extends ConsumerState<_CardEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.entry.card.name);
  late final _description = TextEditingController(
    text: widget.entry.meta.description,
  );
  late final _translation = TextEditingController(
    text: widget.entry.meta.translation,
  );
  late final _image = TextEditingController(text: widget.entry.imageAsset);
  late final _audio = TextEditingController(text: widget.entry.meta.audio);
  late bool _active = widget.entry.active;
  bool _saving = false;
  String? _error;

  bool get _isInitialEffect => widget.entry.card is InitialEffect;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _translation.dispose();
    _image.dispose();
    _audio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final image = _image.text.trim();
    if (image != widget.entry.imageAsset && !await assetExists(image)) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = imageNotFoundMessage;
      });
      return;
    }
    final admin = ref.read(catalogAdminRepositoryProvider);
    await admin.saveOverride(
      widget.entry.card.id,
      CardOverride(
        active: _active,
        name: _name.text.trim(),
        description: _isInitialEffect ? null : _description.text.trim(),
        translation: _translation.text.trim(),
        image: image,
        audio: _audio.text.trim(),
      ),
    );
    ref.invalidate(catalogProvider);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: DialogTitle(
        icon: Icons.edit_outlined,
        text: 'Edit ${widget.entry.card.name}',
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const ValueKey('edit-name-field'),
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Name'),
                  validator: (value) =>
                      (value ?? '').trim().isEmpty ? 'Enter a name.' : null,
                ),
                if (!_isInitialEffect) ...[
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    key: const ValueKey('edit-description-field'),
                    controller: _description,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  key: const ValueKey('edit-translation-field'),
                  controller: _translation,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Spanish translation',
                    helperText: 'Shown to students for the ability text.',
                    helperMaxLines: 2,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  key: const ValueKey('edit-image-field'),
                  controller: _image,
                  decoration: const InputDecoration(
                    labelText: 'Image',
                    helperText: 'Asset path, for example assets/cards/x.jpg.',
                    helperMaxLines: 2,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  key: const ValueKey('edit-audio-field'),
                  controller: _audio,
                  decoration: const InputDecoration(
                    labelText: 'Pronunciation audio',
                    helperText: 'Asset path or web address. Optional.',
                    helperMaxLines: 2,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                SwitchListTile(
                  key: const ValueKey('edit-active-switch'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Active'),
                  subtitle: const Text(
                    'A disabled card does not come out of packs.',
                  ),
                  value: _active,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _active = value),
                ),
                if (_error case final error?) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.error,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        PanelButton(onPressed: _saving ? null : _save, label: 'Save changes'),
      ],
    );
  }
}

class _NewCardDialog extends ConsumerStatefulWidget {
  const _NewCardDialog();

  @override
  ConsumerState<_NewCardDialog> createState() => _NewCardDialogState();
}

class _NewCardDialogState extends ConsumerState<_NewCardDialog> {
  CardDraft _draft = CardDraft(NewCardKind.creature);
  List<DraftIssue> _shown = const [];
  bool _saving = false;
  String? _error;

  /// Nombres de Class del catálogo, para ofrecerlos al elegir.
  List<String> _classNames(CardCatalog catalog) {
    final names = <String>{};
    for (final card in catalog.cards) {
      switch (card) {
        case Creature(:final cardClass):
          names.add(cardClass.name);
        case Item(:final classes):
          names.addAll(classes.map((c) => c.name));
        default:
      }
    }
    return names.toList()..sort();
  }

  Future<void> _save(CardCatalog catalog) async {
    if (_saving) return;
    final issues = _draft.issues(
      takenNames: {for (final c in catalog.cards) c.name.toLowerCase()},
    );
    if (issues.isNotEmpty) {
      setState(() => _shown = issues);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final id = _draft.idFor({for (final c in catalog.cards) c.id});
    final json = _draft.toJson(id);
    try {
      // El mismo lector del catálogo confirma que el motor entiende la carta.
      CardModel.fromJson(json);
    } on Object {
      setState(() {
        _saving = false;
        _error = 'The engine could not read that card. Check its abilities.';
      });
      return;
    }
    await ref.read(catalogAdminRepositoryProvider).addCustomCard(json);
    ref.invalidate(catalogProvider);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  void _changeKind(NewCardKind kind) {
    final old = _draft;
    setState(() {
      _draft = CardDraft(kind)
        ..name = old.name
        ..rarity = old.rarity;
      _shown = const [];
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final catalog = ref.watch(catalogProvider).value;
    if (catalog == null) {
      return const AlertDialog(
        content: SizedBox(
          height: 80,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    final classes = _classNames(catalog);
    final draft = _draft;
    final hasDuration = draft.kind != NewCardKind.item;
    return AlertDialog(
      title: const DialogTitle(icon: Icons.add_card, text: 'New card'),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<NewCardKind>(
                key: const ValueKey('new-card-kind'),
                segments: [
                  for (final kind in NewCardKind.values)
                    ButtonSegment(value: kind, label: Text(kind.label)),
                ],
                selected: {draft.kind},
                showSelectedIcon: false,
                onSelectionChanged: (s) => _changeKind(s.first),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                key: const ValueKey('new-card-name'),
                onChanged: (value) => draft.name = value,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<Rarity>(
                key: ValueKey('rarity-${draft.kind}'),
                initialValue: draft.rarity,
                decoration: const InputDecoration(labelText: 'Rarity'),
                items: [
                  for (final rarity in Rarity.values)
                    DropdownMenuItem(value: rarity, child: Text(rarity.name)),
                ],
                onChanged: (value) =>
                    setState(() => draft.rarity = value ?? Rarity.common),
              ),
              if (draft.kind == NewCardKind.creature) ...[
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  key: const ValueKey('new-card-class'),
                  initialValue: draft.cardClass.isEmpty
                      ? null
                      : draft.cardClass,
                  decoration: const InputDecoration(labelText: 'Class'),
                  items: [
                    for (final name in classes)
                      DropdownMenuItem(value: name, child: Text(name)),
                  ],
                  onChanged: (value) =>
                      setState(() => draft.cardClass = value ?? ''),
                ),
                const SizedBox(height: AppSpacing.md),
                _Stepper(
                  label: 'Power',
                  value: draft.power,
                  min: Creature.minPower,
                  max: Creature.maxPower,
                  onChanged: (v) => setState(() => draft.power = v),
                ),
              ],
              if (draft.kind == NewCardKind.item) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Classes (none means any Creature can equip it)',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final name in classes)
                      FilterChip(
                        label: Text(name),
                        selected: draft.classes.contains(name),
                        onSelected: (on) => setState(
                          () => on
                              ? draft.classes.add(name)
                              : draft.classes.remove(name),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                _Stepper(
                  label: 'Power bonus',
                  value: draft.powerBonus,
                  min: 0,
                  max: 9,
                  onChanged: (v) => setState(() => draft.powerBonus = v),
                ),
              ],
              if (hasDuration) ...[
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<int?>(
                  key: ValueKey('duration-${draft.kind}'),
                  initialValue: draft.duration,
                  decoration: const InputDecoration(labelText: 'Duration'),
                  items: [
                    for (var n = 1; n <= 5; n++)
                      DropdownMenuItem(
                        value: n,
                        child: Text(n == 1 ? '1 Clash' : '$n Clashes'),
                      ),
                    const DropdownMenuItem(child: Text('Infinite')),
                  ],
                  onChanged: (value) => setState(() => draft.duration = value),
                ),
                const SizedBox(height: AppSpacing.md),
                _AbilitiesEditor(
                  draft: draft,
                  classes: classes,
                  onChanged: () => setState(() {}),
                ),
              ],
              if (_shown.isNotEmpty || _error != null) ...[
                const SizedBox(height: AppSpacing.md),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error ?? _shown.map((i) => i.message).join('\n'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.error,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        PanelButton(
          onPressed: _saving ? null : () => _save(catalog),
          label: 'Create card',
        ),
      ],
    );
  }
}

/// Un número con botones de más y menos.
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyLarge),
        ),
        IconButton(
          tooltip: 'Less $label',
          onPressed: value > min ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        SizedBox(
          width: 32,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        IconButton(
          tooltip: 'More $label',
          onPressed: value < max ? () => onChanged(value + 1) : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}

/// Lista de habilidades de una Creature o un Effect, de los tipos que el
/// motor ya entiende.
class _AbilitiesEditor extends StatelessWidget {
  const _AbilitiesEditor({
    required this.draft,
    required this.classes,
    required this.onChanged,
  });

  final CardDraft draft;
  final List<String> classes;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Abilities', style: theme.textTheme.titleSmall),
            ),
            TextButton.icon(
              onPressed: () {
                draft.abilities.add(AbilityDraft());
                onChanged();
              },
              icon: const Icon(Icons.add),
              label: const Text('Add ability'),
            ),
          ],
        ),
        for (var i = 0; i < draft.abilities.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _AbilityRow(
              ability: draft.abilities[i],
              classes: classes,
              onChanged: onChanged,
              onRemove: () {
                draft.abilities.removeAt(i);
                onChanged();
              },
            ),
          ),
      ],
    );
  }
}

class _AbilityRow extends StatelessWidget {
  const _AbilityRow({
    required this.ability,
    required this.classes,
    required this.onChanged,
    required this.onRemove,
  });

  final AbilityDraft ability;
  final List<String> classes;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    Widget classPicker(String label, String value, ValueChanged<String> set) =>
        DropdownButtonFormField<String>(
          initialValue: value.isEmpty ? '' : value,
          decoration: InputDecoration(labelText: label),
          items: [
            const DropdownMenuItem(value: '', child: Text('Any')),
            for (final name in classes)
              DropdownMenuItem(value: name, child: Text(name)),
          ],
          onChanged: (v) {
            set(v ?? '');
            onChanged();
          },
        );

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.panelBorder),
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<AbilityKind>(
                    initialValue: ability.kind,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: [
                      for (final kind in AbilityKind.values)
                        DropdownMenuItem(value: kind, child: Text(kind.label)),
                    ],
                    onChanged: (v) {
                      ability.kind = v ?? AbilityKind.statModifier;
                      onChanged();
                    },
                  ),
                ),
                IconButton(
                  tooltip: 'Remove ability',
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            switch (ability.kind) {
              AbilityKind.statModifier => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<AbilityTarget>(
                    segments: const [
                      ButtonSegment(
                        value: AbilityTarget.own,
                        label: Text('Your creatures'),
                      ),
                      ButtonSegment(
                        value: AbilityTarget.enemy,
                        label: Text('Enemy creatures'),
                      ),
                    ],
                    selected: {ability.target},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) {
                      ability.target = s.first;
                      onChanged();
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  classPicker(
                    'Only Class',
                    ability.filterClass,
                    (v) => ability.filterClass = v,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _Stepper(
                    label: 'Power change',
                    value: ability.powerDelta,
                    min: -9,
                    max: 9,
                    onChanged: (v) {
                      ability.powerDelta = v;
                      onChanged();
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<Rarity?>(
                    initialValue: ability.rarity,
                    decoration: const InputDecoration(
                      labelText: 'Gives Rarity',
                    ),
                    items: [
                      const DropdownMenuItem(child: Text('No change')),
                      for (final r in Rarity.values)
                        DropdownMenuItem(value: r, child: Text(r.name)),
                    ],
                    onChanged: (v) {
                      ability.rarity = v;
                      onChanged();
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  classPicker(
                    'Adds Class',
                    ability.addedClass,
                    (v) => ability.addedClass = v,
                  ),
                ],
              ),
              AbilityKind.discardEnemyCreatures => classPicker(
                'Enemy Class',
                ability.filterClass,
                (v) => ability.filterClass = v,
              ),
              AbilityKind.forbidEnemyPlays => Column(
                children: [
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Enemy cannot play Items'),
                    value: ability.forbidItems,
                    onChanged: (v) {
                      ability.forbidItems = v ?? false;
                      onChanged();
                    },
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Enemy cannot play Effects'),
                    value: ability.forbidEffects,
                    onChanged: (v) {
                      ability.forbidEffects = v ?? false;
                      onChanged();
                    },
                  ),
                ],
              ),
            },
          ],
        ),
      ),
    );
  }
}
