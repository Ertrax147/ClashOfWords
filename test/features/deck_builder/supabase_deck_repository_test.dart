import 'package:clash_of_words/core/connectivity/connectivity_service.dart';
import 'package:clash_of_words/core/supabase/api_error.dart';
import 'package:clash_of_words/features/deck_builder/data/supabase_deck_repository.dart';
import 'package:clash_of_words/features/deck_builder/domain/deck_repository.dart';
import 'package:clash_of_words/features/deck_builder/domain/saved_deck.dart';
import 'package:flutter_test/flutter_test.dart';

class _InMemoryDeckRepository implements DeckRepository {
  final List<SavedDeck> decks = [];
  String? activeId;

  @override
  Future<List<SavedDeck>> loadAll() async => List.of(decks);

  @override
  Future<void> save(SavedDeck deck) async {
    final index = decks.indexWhere((d) => d.id == deck.id);
    if (index == -1) {
      decks.add(deck);
    } else {
      decks[index] = deck;
    }
  }

  @override
  Future<void> delete(String id) async {
    decks.removeWhere((d) => d.id == id);
    if (activeId == id) activeId = null;
  }

  @override
  Future<String?> loadActiveId() async => activeId;

  @override
  Future<void> saveActiveId(String? id) async {
    activeId = id;
  }
}

void main() {
  const uuidDeck = '11111111-1111-4111-8111-111111111111';

  test('loadAll mapea mazo y mazo_carta desde API-12', () async {
    final local = _InMemoryDeckRepository();
    final repo = SupabaseDeckRepository(
      localFallback: local,
      currentUserId: () => 'student-1',
      fetchDecks: (userId) async {
        expect(userId, 'student-1');
        return [
          {
            'id': uuidDeck,
            'nombre': 'Starter deck',
            'initial_effect_id': 'loyalty',
            'activo': true,
            'mazo_carta': [
              {'carta_id': 'c1', 'cantidad': 2},
              {'carta_id': 'c2', 'cantidad': 1},
            ],
          },
        ];
      },
    );

    final decks = await repo.loadAll();
    expect(decks, hasLength(1));
    expect(decks.single.id, uuidDeck);
    expect(decks.single.name, 'Starter deck');
    expect(decks.single.initialEffectId, 'loyalty');
    expect(decks.single.copies, {'c1': 2, 'c2': 1});
  });

  test('loadAll usa respaldo local cuando no hay conexion', () async {
    final local = _InMemoryDeckRepository();
    await local.save(const SavedDeck(id: 'local-1', name: 'Local'));
    var calledRemote = false;

    final repo = SupabaseDeckRepository(
      localFallback: local,
      connectivity: FakeConnectivityService(online: false),
      currentUserId: () => 'student-1',
      fetchDecks: (_) async {
        calledRemote = true;
        return const [];
      },
    );

    final decks = await repo.loadAll();
    expect(calledRemote, isFalse);
    // El id local se muestra normalizado, igual que lo guarda save().
    expect(decks.single.id, SupabaseDeckRepository.normalizeDeckId('local-1'));
    expect(decks.single.name, 'Local');
  });

  test('loadAll junta los mazos de la tablet con los de Supabase', () async {
    final local = _InMemoryDeckRepository();
    await local.save(const SavedDeck(id: 'old-local', name: 'Before Supabase'));
    await local.save(const SavedDeck(id: uuidDeck, name: 'Edited here'));

    final repo = SupabaseDeckRepository(
      localFallback: local,
      currentUserId: () => 'student-1',
      fetchDecks: (_) async => [
        {'id': uuidDeck, 'nombre': 'Old cloud copy', 'mazo_carta': []},
        {
          'id': '22222222-2222-4222-8222-222222222222',
          'nombre': 'Other tablet',
          'mazo_carta': [],
        },
      ],
    );

    final decks = await repo.loadAll();
    expect(decks.map((d) => d.name), [
      'Before Supabase',
      'Edited here',
      'Other tablet',
    ]);
  });

  test('save guarda en la tablet si Supabase solo reclama cartas que no '
      'están en su colección (CARD_NOT_OWNED)', () async {
    final local = _InMemoryDeckRepository();
    final repo = SupabaseDeckRepository(
      localFallback: local,
      currentUserId: () => 'student-1',
      invokeFunction: (_, _) async => throw const ApiError(
        codigo: deckRuleViolationCode,
        mensaje: "Solo tienes 0 copias de 'pirate-parrot'.",
        statusCode: 422,
        detalles: {
          'regla': 'CARD_NOT_OWNED',
          'reglas': ['CARD_NOT_OWNED'],
        },
      ),
    );

    await repo.save(const SavedDeck(id: uuidDeck, name: 'Starter deck'));

    expect(local.decks.single.name, 'Starter deck');
  });

  test('save cae al guardado local si guardar-mazo no está desplegada', () async {
    final local = _InMemoryDeckRepository();
    await local.save(const SavedDeck(id: 'old-local', name: 'Deck'));
    local.activeId = 'old-local';

    final repo = SupabaseDeckRepository(
      localFallback: local,
      currentUserId: () => 'student-1',
      invokeFunction: (_, _) async => throw const ApiError(
        codigo: 'NOT_FOUND',
        mensaje: 'Function not found',
        statusCode: 404,
      ),
    );

    await repo.save(const SavedDeck(id: 'old-local', name: 'Deck v2'));

    final id = SupabaseDeckRepository.normalizeDeckId('old-local');
    // Sin copia repetida con el id viejo, y el mazo activo sigue siendo él.
    expect(local.decks.map((d) => (d.id, d.name)), [(id, 'Deck v2')]);
    expect(await repo.loadActiveId(), id);
  });

  test('save envia el mazo a guardar-mazo (API-13) y actualiza respaldo local', () async {
    final local = _InMemoryDeckRepository();
    Map<String, dynamic>? sentBody;

    final repo = SupabaseDeckRepository(
      localFallback: local,
      currentUserId: () => 'student-1',
      invokeFunction: (fn, body) async {
        expect(fn, 'guardar-mazo');
        sentBody = body;
        return {'mazo': body};
      },
    );

    const deck = SavedDeck(
      id: uuidDeck,
      name: 'My deck',
      copies: {'c1': 2, 'c2': 3},
      initialEffectId: 'loyalty',
    );
    await repo.save(deck);

    expect(sentBody?['id'], uuidDeck);
    expect(sentBody?['nombre'], 'My deck');
    expect(sentBody?['initial_effect_id'], 'loyalty');
    expect(sentBody?['cartas'], [
      {'carta_id': 'c1', 'cantidad': 2},
      {'carta_id': 'c2', 'cantidad': 3},
    ]);
    expect(local.decks.single.id, uuidDeck);
  });

  test('save y saveActiveId normalizan ids locales no-UUID de forma determinista', () async {
    final local = _InMemoryDeckRepository();
    String? sentId;

    final repo = SupabaseDeckRepository(
      localFallback: local,
      currentUserId: () => 'student-1',
      invokeFunction: (_, body) async {
        sentId = body['id'] as String?;
        return const {};
      },
    );

    const localTimestampId = '1766033662123456';
    await repo.save(
      const SavedDeck(
        id: localTimestampId,
        name: 'Mi mazo',
        copies: {'c1': 1},
        initialEffectId: 'loyalty',
      ),
    );
    await repo.saveActiveId(localTimestampId);

    final uuidPattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    expect(sentId, isNotNull);
    expect(uuidPattern.hasMatch(sentId!), isTrue);
    expect(await repo.loadActiveId(), sentId);
    expect(local.decks.single.id, sentId);
  });

  test('save convierte DECK_RULE_VIOLATION (422) en DeckException con la regla', () async {
    final local = _InMemoryDeckRepository();
    final repo = SupabaseDeckRepository(
      localFallback: local,
      currentUserId: () => 'student-1',
      invokeFunction: (_, _) async {
        throw const ApiError(
          codigo: deckRuleViolationCode,
          mensaje: 'Máximo 3 copias por carta',
          statusCode: 422,
          detalles: {'regla': maxCopiesRuleCode},
        );
      },
    );

    await expectLater(
      () => repo.save(
        const SavedDeck(
          id: uuidDeck,
          name: 'Tramposo',
          copies: {'c1': 3},
          initialEffectId: 'loyalty',
        ),
      ),
      throwsA(
        isA<DeckException>().having((e) => e.code, 'code', maxCopiesRuleCode),
      ),
    );
    expect(local.decks, isEmpty);
  });

  test('save guarda localmente cuando no hay conexion', () async {
    final local = _InMemoryDeckRepository();
    var calledRemote = false;

    final repo = SupabaseDeckRepository(
      localFallback: local,
      connectivity: FakeConnectivityService(online: false),
      currentUserId: () => 'student-1',
      invokeFunction: (_, _) async {
        calledRemote = true;
        return const {};
      },
    );

    await repo.save(
      const SavedDeck(
        id: uuidDeck,
        name: 'Offline deck',
        copies: {'c1': 1},
        initialEffectId: 'loyalty',
      ),
    );

    expect(calledRemote, isFalse);
    expect(local.decks.single.id, uuidDeck);
  });

  test('loadActiveId toma el mazo activo remoto si no hay uno local', () async {
    final local = _InMemoryDeckRepository();
    final repo = SupabaseDeckRepository(
      localFallback: local,
      currentUserId: () => 'student-1',
      fetchDecks: (_) async => [
        {'id': uuidDeck, 'activo': true},
      ],
    );

    expect(await repo.loadActiveId(), uuidDeck);
  });
}
