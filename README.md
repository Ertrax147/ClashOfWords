# Clash of Words

Aplicación móvil educativa para tablets Android que digitaliza el juego de cartas físico *Clash of Words*, creado por el profesor Orlando Muñoz para estudiantes de 5° y 6° básico. El juego apoya el aprendizaje de vocabulario en inglés, la comprensión lectora, la expresión oral y la convivencia escolar.

Proyecto del ramo Proyecto de Investigación e Innovación, Universidad de La Frontera.

Los requisitos completos están en [docs/SRS.md](docs/SRS.md).

## Requisitos

- [Flutter](https://docs.flutter.dev/get-started/install) 3.41.6, que incluye Dart 3.11.4 (canal `stable`). El repositorio fija estas versiones exactas en [`.fvmrc`](.fvmrc).
- Android SDK, instalado con Android Studio.
- Un emulador de tablet o una tablet con Android 8.0 o superior.

Para revisar que todo esté instalado:

```bash
flutter doctor
```

## Cómo empezar

```bash
git clone https://github.com/Ertrax147/ClashOfWords.git
cd ClashOfWords
flutter pub get
flutter run
```

`flutter pub get` instala las dependencias de la app y del motor del juego de una sola vez, porque el proyecto es un *workspace* de Dart.

El archivo [`.fvmrc`](.fvmrc) fija Flutter 3.41.6 para el proyecto. Si usas [FVM](https://fvm.app), ejecuta `fvm use 3.41.6` para activar esa versión (descarga el SDK, lo enlaza al proyecto y lo deja seleccionado) y luego corre los comandos con `fvm flutter`, por ejemplo `fvm flutter pub get` y `fvm flutter run`. Si no usas FVM, basta con tener Flutter 3.41.6 en el `PATH` (el archivo no afecta al `flutter` del sistema).

## Cómo correr los tests

Tests de la app:

```bash
flutter test
```

Tests del motor del juego:

```bash
cd packages/game_engine
dart test
```

Antes de abrir un Pull Request, además, el análisis estático debe pasar sin errores:

```bash
flutter analyze
```

## Estructura del proyecto

```
ClashOfWords/
├── docs/                  Documentación (SRS)
├── packages/
│   └── game_engine/       Motor del juego en Dart puro
├── lib/                   App Flutter
│   ├── main.dart
│   ├── app.dart
│   ├── core/              Tema, rutas, inyección de dependencias
│   ├── features/          Una carpeta por funcionalidad
│   └── shared/            Widgets y utilidades comunes
├── test/                  Tests de la app
└── android/               Configuración de Android
```

Algunas carpetas todavía no existen: se crean a medida que se implementa cada funcionalidad.

### Motor del juego (`packages/game_engine`)

Contiene las reglas del juego: cartas, resolución de Clash, Items, Effects, pilas y fin de partida. Está escrito en Dart puro y **no puede depender de Flutter**, de la interfaz ni del almacenamiento (RNF-09). Así se puede probar por sí solo y reutilizar en otras plataformas. Un test falla si alguien agrega Flutter como dependencia del motor.

### App (`lib/`)

Sigue clean architecture, organizada por funcionalidad. Cada carpeta dentro de `features/` tiene tres capas:

- `domain/`: qué necesita la funcionalidad, expresado como interfaces de repositorio y casos de uso. No conoce Flutter ni la base de datos.
- `data/`: cómo se obtienen y guardan los datos. Implementa los repositorios y contiene los *models*, que convierten los datos guardados en entidades del juego.
- `presentation/`: pantallas, widgets y estado de la interfaz.

El estado se maneja con [Riverpod](https://riverpod.dev).

La interfaz va íntegramente en inglés. Lo único en español es la traducción de las habilidades.

## Flujo de trabajo

- `main`: versión estable. Solo recibe merges desde `dev`.
- `dev`: rama de integración.
- `feature/<nombre>`, `fix/<nombre>`, `docs/<nombre>`: una rama por tarea, creada desde `dev` y unida a `dev` mediante Pull Request.

Los commits son pequeños, en español y con prefijo: `feat:`, `fix:`, `docs:`, `refactor:`, `test:` o `chore:`. Cuando corresponde, se cita el requisito implementado, por ejemplo `feat: resuelve Clash por Rarity (RF-04)`.

Antes de abrir un Pull Request, los tests deben pasar y `flutter analyze` no debe mostrar errores. No se hace force push a `main` ni a `dev`.

## Integración y entrega continua

- **CI** ([`ci.yml`](.github/workflows/ci.yml)): en cada push a `dev` y en cada Pull Request hacia `dev` corre `flutter analyze`, los tests de la app y del motor, y construye un APK debug que queda como artefacto del run durante 7 días.
- **CD** ([`release.yml`](.github/workflows/release.yml)): en cada push a `main`, o a mano desde la pestaña *Actions* (*Release* → *Run workflow*), repite el análisis y los tests, construye el APK release conectado a Supabase y lo publica en *Releases* con el tag `v<versión del pubspec>-run.<número del run>`. Si están los secrets del backend, además aplica las migraciones pendientes y despliega las Edge Functions de `supabase/`.

El APK queda en la página *Releases* del repositorio y se instala descargándolo en la tablet. Por ahora se firma con la llave de debug.

### Secrets

Se configuran en *Settings → Secrets and variables → Actions*:

| Secret | Obligatorio | De dónde sale |
|---|---|---|
| `SUPABASE_URL` | Sí, para el APK | Supabase → *Project Settings* → *Data API*: *Project URL* |
| `SUPABASE_ANON_KEY` | Sí, para el APK | Supabase → *Project Settings* → *API Keys*: la clave *publishable* (o *anon*). Nunca la *service_role* |
| `TEACHER_PIN` | No | El PIN del profesor que usa la app |
| `SUPABASE_ACCESS_TOKEN` | Para el backend | Supabase → *Account* → *Access Tokens* → *Generate new token* |
| `SUPABASE_PROJECT_REF` | Para el backend | El id del proyecto: *Project Settings* → *General* → *Project ID* (también está en la URL del panel) |
| `SUPABASE_DB_PASSWORD` | Para el backend | La contraseña de la base que se eligió al crear el proyecto (se puede cambiar en *Database* → *Settings*) |

Sin `SUPABASE_URL` o `SUPABASE_ANON_KEY` el release falla con un mensaje que dice cuál falta. Sin los tres secrets del backend, el despliegue de Supabase se salta y el APK se publica igual.

Si las Edge Functions del proyecto están desplegadas sin verificación de JWT, hay que crear la *variable* (no secret) `SUPABASE_FUNCTIONS_NO_VERIFY_JWT` con el valor `true`, para que el CD las despliegue igual.

Si el esquema de la base se creó a mano (por ejemplo, pegando el SQL en el panel), Supabase no sabe que la migración ya está aplicada y `supabase db push` falla al intentar crear tablas que ya existen. En ese caso, se marca como aplicada una sola vez con `supabase migration repair --status applied 20261216000001`.

## Problemas conocidos

### Windows: `Unable to establish loopback connection` al compilar

Gradle falla con este error en algunos equipos Windows, sobre todo cuando el nombre de usuario tiene espacios. Para resolverlo:

1. Crea la carpeta `C:\temp`.
2. Abre "Editar las variables de entorno de esta cuenta" desde el menú Inicio.
3. Agrega una variable de usuario llamada `JAVA_TOOL_OPTIONS` con el valor `-Djdk.net.unixdomain.tmpdir=C:\temp`.
4. Cierra y vuelve a abrir la terminal y el editor.
