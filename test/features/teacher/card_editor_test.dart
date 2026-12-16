import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/data/local_catalog_admin_repository.dart';
import 'package:clash_of_words/features/catalog/data/overridden_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/catalog/domain/catalog_admin_repository.dart';
import 'package:clash_of_words/features/teacher/cards/domain/card_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const admin = LocalCatalogAdminRepository();
  final repository = OverriddenCatalogRepository(
    base: AssetCatalogRepository(),
    admin: admin,
  );

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<CardCatalog> load() => repository.loadCatalog();

  group('editing a card (CU-02)', () {
    test(
      'name, description, translation, image and audio are applied',
      () async {
        final base = await load();
        final creature = base.cardsOf<Creature>().first;

        await admin.saveOverride(
          creature.id,
          const CardOverride(
            name: 'Brave Screwdriver',
            description: 'A tool that thinks.',
            translation: 'Una herramienta que piensa.',
            image: 'assets/cards/card-back.jpg',
            audio: 'assets/audio/x.mp3',
          ),
        );
        final entry = (await load()).byId(creature.id)!;

        expect(entry.card.name, 'Brave Screwdriver');
        expect((entry.card as Creature).power, creature.power);
        expect((entry.card as Creature).cardClass, creature.cardClass);
        expect(entry.meta.description, 'A tool that thinks.');
        expect(entry.meta.translation, 'Una herramienta que piensa.');
        expect(entry.imageAsset, 'assets/cards/card-back.jpg');
        expect(entry.meta.audio, 'assets/audio/x.mp3');
        expect(entry.card.id, creature.id);
      },
    );

    test('saving one field keeps the others', () async {
      final id = (await load()).entries.first.card.id;
      await admin.saveOverride(id, const CardOverride(translation: 'hola'));
      await admin.setActive(id, active: false);

      final entry = (await load()).byId(id)!;
      expect(entry.meta.translation, 'hola');
      expect(entry.active, isFalse);
    });

    test('an Initial Effect can be renamed and keeps its kind', () async {
      final effect = (await load()).cardsOf<InitialEffect>().first;

      await admin.saveOverride(effect.id, const CardOverride(name: 'Reuse'));
      final renamed = (await load()).byId(effect.id)!.card as InitialEffect;

      expect(renamed.name, 'Reuse');
      expect(renamed.kind, effect.kind);
    });
  });

  group('creating a card (CU-02)', () {
    Future<CatalogEntry> create(CardDraft draft) async {
      final catalog = await load();
      final id = draft.idFor({for (final c in catalog.cards) c.id});
      await admin.addCustomCard(draft.toJson(id));
      return (await load()).byId(id)!;
    }

    test(
      'a Creature with one Class and an ability enters the catalog',
      () async {
        final draft = CardDraft(NewCardKind.creature)
          ..name = 'Mighty Pencil'
          ..rarity = Rarity.rare
          ..cardClass = 'Smart'
          ..power = 6
          ..duration = 2
          ..abilities = [
            AbilityDraft(kind: AbilityKind.forbidEnemyPlays, forbidItems: true),
          ];

        final entry = await create(draft);
        final card = entry.card as Creature;

        expect(entry.custom, isTrue);
        expect(card.name, 'Mighty Pencil');
        expect(card.cardClass, CardClass('Smart'));
        expect(card.power, 6);
        expect(card.rarity, Rarity.rare);
        expect(card.abilities.single, isA<ForbidEnemyPlays>());
        expect(entry.active, isTrue);
        expect((await load()).activeCards.map((c) => c.id), contains(card.id));
      },
    );

    test('an Item can have zero or several Classes', () async {
      final none = await create(
        CardDraft(NewCardKind.item)
          ..name = 'Plain Ring'
          ..powerBonus = 2,
      );
      final two = await create(
        CardDraft(NewCardKind.item)
          ..name = 'Odd Ring'
          ..classes = {'Wild', 'Smart'},
      );

      expect((none.card as Item).classes, isEmpty);
      expect((two.card as Item).classes, {
        CardClass('Wild'),
        CardClass('Smart'),
      });
    });

    test('an Effect keeps its Duration and abilities', () async {
      final entry = await create(
        CardDraft(NewCardKind.effect)
          ..name = 'Big Boost'
          ..duration = null
          ..abilities = [AbilityDraft(powerDelta: 2)],
      );
      final effect = entry.card as Effect;

      expect(effect.duration, ClashDuration.infinite);
      expect(effect.abilities.single, isA<StatModifier>());
    });

    test('ids are unique even with the same name', () {
      final draft = CardDraft(NewCardKind.item)..name = 'Odd Ring!';

      expect(draft.idFor({}), 'odd-ring');
      expect(draft.idFor({'odd-ring'}), 'odd-ring-2');
    });

    test('invalid drafts explain what is wrong', () {
      final creature = CardDraft(NewCardKind.creature);
      expect(
        creature.issues(),
        containsAll([DraftIssue.missingName, DraftIssue.missingClass]),
      );

      creature
        ..name = 'Ok'
        ..cardClass = 'Wild'
        ..power = 12;
      expect(creature.issues(), [DraftIssue.powerOutOfRange]);

      creature
        ..power = 3
        ..abilities = [AbilityDraft()];
      expect(creature.issues(), [DraftIssue.emptyAbility]);

      expect((CardDraft(NewCardKind.effect)..name = 'E').issues(), [
        DraftIssue.noAbilities,
      ]);
      expect(
        (CardDraft(
          NewCardKind.item,
        )..name = 'Taken').issues(takenNames: {'taken'}),
        [DraftIssue.nameTaken],
      );
    });

    test('a new card is not an Initial Effect: that kind cannot be chosen', () {
      expect(
        NewCardKind.values.map((k) => k.name),
        isNot(contains('initialEffect')),
      );
    });

    test('a custom card can be disabled like any other', () async {
      final entry = await create(
        CardDraft(NewCardKind.item)..name = 'Short Lived',
      );

      await admin.setActive(entry.card.id, active: false);

      expect((await load()).byId(entry.card.id)!.active, isFalse);
      expect((await load()).inactiveIds, contains(entry.card.id));
    });
  });
}
