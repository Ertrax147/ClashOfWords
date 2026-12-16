# Traspaso al backend (Supabase)

Guía para quien conecte la app a Supabase. Hoy todo el estado vive en la tablet con `shared_preferences`, detrás de interfaces de `domain/`. **La interfaz no debería cambiar**: el trabajo es escribir una segunda implementación (`Supabase...Repository`) por cada interfaz y cambiar el provider que la entrega.

Estado de este documento: escrito sobre `dev` después del PR #42. Dos ramas aún sin mergear cambian partes de lo que sigue y se marcan como **(pendiente)**:

- PR #43, `feature/catalog-admin-editor`: editar y crear cartas desde el panel (amplía `CatalogAdminRepository`).
- PR #44, `feature/teacher-stats`: estadísticas del panel (agrega `StatsRepository`).

> Decisiones de arquitectura vigentes: ver `CLAUDE.md`, sección "Arquitectura y datos". El contrato de la API v1.0 no está en este repositorio; solo se citan los endpoints que ya aparecen en los comentarios del código (API-18, 19, 21, 22 a 25). El resto hay que tomarlo del contrato.

## Reglas generales

- **Offline-first.** Jugar contra el sistema, armar mazos, ver la colección y el historial funcionan sin internet. Requieren conexión: primer login en una tablet nueva, comprar sobres, canjear códigos, actualizar el catálogo y todo el panel del profesor.
- **La nube manda.** Si un dato local no coincide con el servidor, gana el servidor. Lo local es copia y cola de envío (outbox).
- **El servidor decide** monedas, sobres y canjes. La tablet nunca calcula el saldo final.
- **IDs:** las cartas usan un slug de texto estable (`card.id`); el resto, UUID generado en la tablet (`MatchRecord.newId()` ya lo hace).
- **Sin datos personales** de estudiantes: solo nombre de usuario (RNF-05). Se guarda normalizado (trim y minúsculas).
- **Base local futura:** SQLite con drift. Los almacenes de `shared_preferences` de abajo son provisionales; cada uno dice a qué tabla local equivale.
- **Errores:** cada repositorio lanza una excepción con un `code` en mayúsculas igual al del contrato (`INVALID_CREDENTIALS`, `INSUFFICIENT_COINS`...). La interfaz traduce el código al inglés. Mantener los mismos códigos al pasar a Supabase.
- **Dónde se elige la implementación:** los providers en `lib/features/*/..._providers.dart` (`authRepositoryProvider`, `rosterRepositoryProvider`, `studentProgressRepositoryProvider`, `catalogAdminRepositoryProvider`, etc.). Los tests los reemplazan con `overrideWithValue`.

## Resumen por repositorio

| Área | Interfaz | Implementación local | Clave de `shared_preferences` |
| --- | --- | --- | --- |
| Login | `AuthRepository` | `LocalAuthRepository` | `auth_students`, `auth_session` |
| Perfil y coins | `ProfileRepository` | `SharedPrefsProfileRepository` | `profile_<username>` |
| Colección | `CollectionRepository` | `LocalCollectionRepository` | `collection_<username>` |
| Mazos | `DeckRepository` | `SharedPrefsDeckRepository` | `saved_decks`, `active_deck_id` |
| Tienda | `ShopRepository` | `LocalShopRepository` | `shop_purchases_<username>` |
| Códigos del profesor | `RewardCodeRepository` | `LocalRewardCodeRepository` | `reward_codes` |
| Canje de códigos | `RedeemCodeSource`, `RedemptionLedger` | `TeacherRedeemCodeSource`, `LocalRedemptionLedger` | `shop_redeemed_<username>`, `shop_redemptions_<code>` |
| Historial | `MatchHistoryRepository` | `LocalMatchHistoryRepository` | `match_history_<username>` |
| Cursos y alumnos | `RosterRepository` | `LocalRosterRepository` | `roster_courses`, `roster_students` |
| Progreso de alumnos | `StudentProgressRepository` | `LocalStudentProgressRepository` | (lee perfil y colección) |
| Catálogo | `CatalogRepository` | `AssetCatalogRepository`, `OverriddenCatalogRepository` | (JSON en `assets/catalog/cards.json`) |
| Admin de catálogo | `CatalogAdminRepository` | `LocalCatalogAdminRepository` | `catalog_overrides` |
| Estadísticas **(pendiente, #44)** | `StatsRepository` | `LocalStatsRepository` | (lee el historial) |

---

## 1. Login: `AuthRepository`

Archivos: `lib/features/auth/domain/auth_repository.dart`, `data/local_auth_repository.dart`.

**Qué guarda hoy**

- `auth_students`: lista JSON de estudiantes (`id`, `username`, `courseId`). Los crea el panel del profesor.
- `auth_session`: sesión activa, `{role: 'student', username}` o `{role: 'teacher', id, displayName}`.
- El profesor de demostración (`teacher@clashofwords.local` / `demo1234`) y su PIN (`--dart-define=TEACHER_PIN=...`) son solo de desarrollo.

**Métodos**

| Método | Hace |
| --- | --- |
| `restoreSession()` | Devuelve el usuario con sesión o `null`. |
| `signInStudent(username)` | Entra solo con nombre de usuario. Lanza `INVALID_CREDENTIALS` si no existe. |
| `signInTeacher(email, password)` | Primer paso: devuelve un `TeacherChallenge`. |
| `verifyTeacherCode(challenge, code)` | Segundo paso: el PIN. Devuelve el `Teacher`. |
| `signOut()` | Cierra la sesión local. |

**Con Supabase**

- El login pasa por **Edge Functions**, no directo por Auth (decisión del equipo). El estudiante entra solo con nombre de usuario; el profesor, con credenciales y PIN.
- Guardar el token de sesión en almacenamiento seguro, no en `shared_preferences` (`flutter_secure_storage` sería una dependencia nueva: consultar antes).
- El **primer login** en una tablet nueva requiere conexión; después `restoreSession()` debe funcionar sin red con la sesión guardada.
- Quitar el profesor demo y la constante `demoTeacherPassword`.
- `LocalAuthRepository` también expone `moveStudentProfile` y el alta de estudiantes, que usa el roster local (ver sección 9). Con backend eso desaparece del cliente.

**Decisiones abiertas**: duración de la sesión y cuándo se vuelve a pedir el PIN; qué pasa con una sesión de estudiante cuyo usuario el profesor borró.

---

## 2. Perfil y coins: `ProfileRepository`

Archivos: `lib/features/profile/domain/profile_repository.dart`, `data/shared_prefs_profile_repository.dart`.

**Guarda** `profile_<username>` = `{username, coins, starterDeckGranted}`. Saldo inicial: 100 coins (`initialCoinsBalance`).

**Métodos:** `load()`, `watch()` (stream para refrescar la interfaz), `markStarterDeckGranted()`, `adjustCoins(delta)`.

**Con Supabase**

- `adjustCoins` **no debe existir en el cliente**: el saldo solo cambia por operaciones del servidor (comprar sobre, canjear código). El cliente lo lee y lo muestra. Hoy lo usan `LocalShopRepository` y el canje; eso pasa a ser un solo endpoint que devuelve `coinsLeft`.
- `starterDeckGranted` debe ser un campo del servidor para que el mazo inicial se otorgue una sola vez aunque el estudiante use otra tablet.
- `watch()` se puede mantener emitiendo el último valor conocido más lo que devuelva cada operación.

---

## 3. Colección: `CollectionRepository`

Archivos: `lib/features/collection/domain/collection_repository.dart`, `collection.dart`, `data/local_collection_repository.dart`.

**Guarda** `collection_<username>`: copias por carta y por origen (`CardOrigin`: sobre, código, mazo inicial...): `Map<cardId, Map<origin, count>>`.

**Métodos:** `load()`, `grantStarterDeck()` (otorga el mazo inicial de 22 cartas una vez y devuelve el mazo guardado), `addCards(cardIds, origin)`.

**Con Supabase** (API-21 aparece como referencia del historial de cartas obtenidas)

- La colección es de lectura para el cliente; `addCards` lo hace el servidor al comprar o canjear.
- `grantStarterDeck()` debe ser idempotente en el servidor. El motor genera el mazo con `starterDeck` (RF-11, Rarity al azar); decidir si lo sortea el servidor o la tablet y el servidor valida. Hoy lo sortea la tablet.
- Guardar el origen y la fecha de cada carta: la pantalla "Cards obtained" del historial lo espera (hoy muestra vacío).
- Copia local en drift para ver la colección sin conexión.

**Abierto:** qué hacer si el catálogo desactiva una carta que el estudiante ya tiene (hoy se conserva en la colección y el mazo queda inválido con `CARD_INACTIVE`).

---

## 4. Mazos: `DeckRepository`

Archivos: `lib/features/deck_builder/domain/deck_repository.dart`, `data/shared_prefs_deck_repository.dart`.

**Guarda** `saved_decks` = lista de `{id, name, copies}` y `active_deck_id`. Nota: la clave **no** incluye el usuario; con varios estudiantes en la misma tablet los mazos se mezclan. Al migrar, el mazo debe pertenecer a un estudiante.

**Métodos:** `loadAll()`, `save(deck)`, `delete(id)`, `loadActiveId()`, `saveActiveId(id)`.

**Con Supabase**

- Mazos por estudiante, con id UUID. Validación con `validateDeck` del motor (RF-03): 20 a 25 cartas más un Initial Effect, máximo 3 copias; se puede validar también en el servidor.
- Armar mazos funciona sin conexión: cola de sincronización (outbox) con el último guardado ganando.
- `SavedDeck.hasInactiveCards` y `validateDeck(..., inactiveCardIds)` ya marcan mazos con cartas desactivadas.

**Abierto:** conflicto cuando el mismo mazo se edita en dos tablets.

---

## 5. Tienda y sobres: `ShopRepository`

Archivos: `lib/features/shop/domain/shop_repository.dart`, `data/local_shop_repository.dart`, `data/local_pack_generator.dart`, `domain/pack_odds.dart`.

**Guarda** `shop_purchases_<username>`: mapa `idempotencyKey -> cardIds`, para que repetir una compra devuelva el mismo resultado.

**Métodos**

| Método | Hace |
| --- | --- |
| `buyPack({idempotencyKey})` | Cobra 50 coins y entrega 3 cartas. Devuelve `PackResult{cardIds, coinsLeft}`. |
| `redeemCode(code)` | Canjea un código del profesor. Devuelve `RedeemResult{coins, cardIds, coinsLeft}`. |

Errores: `INSUFFICIENT_COINS`, `CODE_ALREADY_REDEEMED`, `CODE_LIMIT_REACHED`, `SERVICE_UNAVAILABLE` (sin conexión).

**Con Supabase**

- Una Edge Function transaccional por operación: descontar coins, sortear cartas y agregarlas a la colección **en una sola transacción**.
- `Idempotency-Key` en la compra (ya existe en la interfaz). Guardar la clave y el resultado en el servidor.
- Probabilidades por defecto (`PackOdds.standard`): Common 50 %, Uncommon 25 %, Rare 15 %, Epic 8 %, Legendary 2 %. El servidor las sortea; que sean configurables.
- **Excluir cartas desactivadas** del sorteo (ya lo hace `LocalPackGenerator`; hay test de 10 000 sobres).
- Sin conexión, `_requireConnection()` lanza `SERVICE_UNAVAILABLE`; con backend, mapearlo a los errores de red.

**Observaciones del código actual** (para no copiarlas)

- Un código inexistente hoy lanza `CODE_LIMIT_REACHED`. Conviene un código propio (`CODE_NOT_FOUND`) en el contrato.
- El canje registra el uso **antes** de entregar la recompensa y no es atómico. En el servidor tiene que ser una sola transacción.

---

## 6. Códigos del profesor y canje

Archivos: `lib/features/teacher/codes/` (`domain/reward_code_repository.dart`, `reward_spec.dart`, `data/local_reward_code_repository.dart`, `data/teacher_redeem_code_source.dart`), `lib/features/shop/domain/redeem_code.dart`, `redemption_ledger.dart`, `data/local_redemption_ledger.dart`.

**Guarda**

- `reward_codes`: lista de `{id, code, kind (coins|pack), amount, maxRedemptions, createdAt}`.
- `shop_redeemed_<username>`: códigos que ya canjeó ese estudiante.
- `shop_redemptions_<code>`: cuántas veces se canjeó cada código en esta tablet.

**Métodos**

- `RewardCodeRepository`: `create(spec)` (genera un código con formato `COW-XXXX-XXXX`, sin I, O, 0 ni 1), `list()`.
- `RedeemCodeSource.find(code)`: busca un código canjeable. `CompositeRedeemCodeSource` junta `TeacherRedeemCodeSource` (los del profesor) y `DebugRedeemCodeSource` (códigos de prueba, solo desarrollo).
- `RedemptionLedger`: `countOf(code)`, `hasRedeemed(username, code)`, `record(username, code)`.
- El panel muestra "Redeemed n of N" con `redemptionCountsProvider`.

**Con Supabase**

- Los códigos y los canjes viven en tablas del servidor. `RedemptionLedger` desaparece del cliente: el límite y "una vez por estudiante" se validan en la Edge Function de canje.
- El conteo "Redeemed n of N" debe ser global, no el de esta tablet.
- Quitar `DebugRedeemCodeSource` del build de producción.
- Las coins solo se obtienen con códigos del profesor (decisión del equipo).

---

## 7. Historial: `MatchHistoryRepository`

Archivos: `lib/features/history/domain/match_history_repository.dart`, `match_record.dart`, `data/local_match_history_repository.dart`.

**Guarda** `match_history_<username>`: lista de partidas con los nombres del contrato, listos para enviar: `{id, modalidad (contra_sistema|local_1v1), dificultad (facil|normal|null), resultado (victoria|derrota|empate), trofeos_propios, trofeos_rival, jugada_en (UTC ISO 8601), sincronizada}`.

**Métodos:** `record(record)` (ignora ids repetidos), `loadMine()` (más reciente primero).

**Con Supabase**

- `record` → cola de sincronización → **API-18**. El `id` UUID generado en la tablet hace que reenviar sea seguro (idempotente). Al confirmar, marcar `sincronizada = true`.
- `loadMine` → **API-19** más las locales sin enviar. La interfaz ya muestra "Not synced yet" para las pendientes.
- En 1 vs 1 lo corre la tablet que envía el desafío; decidir cuál de las dos registra la partida (o ambas con el mismo `id`).
- Desconexión en 1 vs 1: si se cancela tras 60 segundos no se registra nada.

---

## 8. Catálogo y admin de cartas

Archivos: `lib/features/catalog/` (`domain/card_catalog.dart`, `catalog_repository.dart`, `catalog_admin_repository.dart`, `data/asset_catalog_repository.dart`, `overridden_catalog_repository.dart`, `local_catalog_admin_repository.dart`).

**Hoy**

- 422 cartas en `assets/catalog/cards.json`, imágenes en `assets/cards/<id>.jpg`. `AssetCatalogRepository` lo lee.
- `OverriddenCatalogRepository` aplica encima los cambios del profesor guardados en `catalog_overrides`: `{cardId: {active}}`. Una carta con `active = false` no sale en sobres, no se ofrece en el armado de mazos y deja inválido un mazo que la tenga (`CARD_INACTIVE`); el estudiante ve "A card in your deck was disabled".
- `CatalogEntry` lleva `card`, `imageAsset` y `active`.

**Métodos de `CatalogAdminRepository`:** `overrides()`, `setActive(cardId, active)`.

**(Pendiente, #43)** amplía el admin: `saveOverride` (nombre, descripción, traducción, imagen, audio, activa), `customCards()` y `addCustomCard()` (Creatures con una Class, Items con 0 o más, Effects; sin Initial Effects). Claves nuevas: `catalog_overrides` (con más campos) y `catalog_custom_cards`. La imagen hoy es solo una ruta de asset; subir archivos o URL requiere `image_picker` y `http`, que **no están aprobados** (consultar antes de agregarlos) y el permiso INTERNET en `AndroidManifest.xml`.

**Con Supabase**

- Cartas, traducciones, audios e imágenes en tablas y Storage. Los Initial Effects no se crean desde el panel: solo se editan nombre, imagen, audio y traducción.
- La app trae una **copia base** (el JSON de los assets) y sincroniza las diferencias con `actualizada_en`. Las cartas nuevas llegan con su imagen: hay que descargarla y guardarla; `CatalogEntry.imageAsset` hoy asume un asset del paquete y `Image.asset(catalog.imageOf(card))` lo usa la pantalla de partida, así que habrá que abstraer cómo se carga la imagen.
- Activar/desactivar y editar se hace con Edge Functions del profesor; el cliente solo lee.
- Actualizar el catálogo requiere conexión; sin ella se usa la copia local.

**Abierto:** quién puede editar el catálogo (cualquier profesor o solo uno), y si una carta personalizada de un profesor la ven los estudiantes de otros.

---

## 9. Cursos y alumnos: `RosterRepository`

Archivos: `lib/features/teacher/courses/domain/roster_repository.dart`, `course.dart`, `student_account.dart`, `data/local_roster_repository.dart`, `roster_providers.dart`.

**Guarda** `roster_courses` (`{id, name, year}`) y `roster_students` (`{id, username, courseId, coins}`). Las cuentas de estudiante también viven en `auth_students`, porque hoy el login las lee de ahí.

**Métodos**

| Método | Contrato |
| --- | --- |
| `courses()` | API-22 |
| `createCourse(name, year)` | API-23 |
| `students(courseId)` | API-24 |
| `createStudent(username, courseId)` | API-25 |
| `moveStudent(username, courseId)` | por definir |
| `deleteStudent(username)` | por definir |

Errores (`RosterException`): `USERNAME_TAKEN`, `COURSE_NOT_FOUND`, `STUDENT_NOT_FOUND`, `VALIDATION_ERROR`, `STORAGE_ERROR`.

**`StudentProgressRepository.overview(username)`** devuelve `StudentOverview{coins, totalCards, distinctCards}` para la ventana "ver monedas y cartas". Hoy lee el perfil y la colección locales; con Supabase debe leerlos del servidor (una consulta del profesor sobre sus alumnos).

**Con Supabase**

- Quitar la dependencia de `LocalAuthRepository` en `rosterRepositoryProvider` (hoy lanza `StateError` si el login no es el local): el alta y el borrado pasan solo por las Edge Functions.
- Definir en el contrato `moveStudent` y `deleteStudent` (hoy solo existen en el repositorio local). Borrar un alumno debe decidir qué pasa con su historial y sus cartas.
- El profesor solo ve sus cursos y alumnos (políticas RLS por profesor).

---

## 10. Estadísticas del profesor **(pendiente, #44)**

Archivos: `lib/features/teacher/stats/` (`domain/stats_repository.dart`, `data/local_stats_repository.dart`, `stats_providers.dart`, `presentation/stats_screen.dart`).

**Hoy** calcula todo con el historial de esta tablet (`MatchHistoryRepository` de cada alumno del curso) y lo marca como **"This tablet only"**.

**Métodos de `StatsRepository`:** `forCourse(courseId)` → `CourseStats` (un `PlayerStats` por alumno: jugadas, ganadas, perdidas, empatadas, vs sistema / 1 vs 1, última partida) y `recentMatches(username, {limit})`.

**Con Supabase:** consultas agregadas en el servidor sobre las partidas sincronizadas (API-18), que incluyen las de otras tablets. Cuando eso exista:

- quitar la etiqueta "This tablet only";
- reemplazar el aviso provisorio "Placeholder: matches played on other tablets…" de las partidas recientes;
- las partidas aún sin sincronizar de una tablet no aparecen para el profesor hasta que se envíen.

---

## 11. Motor del juego

`packages/game_engine` es Dart puro y **no cambia** con el backend: corre en la tablet. En 1 vs 1 lo corre la tablet que envía el desafío; la conectividad es por Google Nearby Connections, sin internet (aún no implementado). El servidor solo recibe el resultado de la partida (historial).

---

## Cola de sincronización (outbox)

Todo lo que se hace sin conexión y debe subirse después:

| Operación | Idempotencia |
| --- | --- |
| Registrar partida (API-18) | `id` UUID de la partida |
| Guardar mazo | `id` UUID del mazo, gana el último |
| Intercambio de cartas al terminar una partida | `partida_id` único |

Las compras de sobres y los canjes **no** van a la cola: requieren conexión en el momento.

## Orden sugerido de trabajo

1. Proyecto Supabase, tablas y RLS; carga del catálogo.
2. Login por Edge Functions (`AuthRepository`).
3. Perfil, colección y tienda (compra de sobres y canje) con transacciones.
4. Cursos y alumnos del panel (API-22 a API-25).
5. Historial y cola de sincronización (API-18, API-19).
6. Mazos.
7. Admin de catálogo y sincronización incremental con `actualizada_en`.
8. Estadísticas del profesor sobre datos del servidor.
9. Base local con drift en reemplazo de `shared_preferences`.

## Puntos abiertos (resumen)

- Duración de la sesión y reingreso del PIN del profesor.
- Mazo inicial: ¿lo sortea el servidor o la tablet?
- Conflictos de mazos editados en dos tablets.
- Código de error para un código de canje inexistente.
- Qué se hace con las cartas y el historial de un alumno borrado.
- Quién edita el catálogo y la visibilidad de cartas personalizadas.
- Carga de imágenes de cartas nuevas (archivo o URL) y dependencias `image_picker` / `http`: **pendiente de aprobación**.
- Cuál de las dos tablets registra una partida 1 vs 1.
