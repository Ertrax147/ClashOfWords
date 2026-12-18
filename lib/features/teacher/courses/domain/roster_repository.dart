import 'course.dart';
import 'student_account.dart';

/// Código de [RosterException] cuando falta un dato obligatorio, como el
/// nombre de un curso (API-23, API-25).
const validationErrorCode = 'VALIDATION_ERROR';

/// Código de [RosterException] cuando el curso pedido no existe (API-24,
/// API-25).
const courseNotFoundCode = 'COURSE_NOT_FOUND';

/// Código de [RosterException] cuando el nombre de usuario ya está ocupado
/// (API-25).
const usernameTakenCode = 'USERNAME_TAKEN';

/// Código de [RosterException] cuando el estudiante pedido no existe.
const studentNotFoundCode = 'STUDENT_NOT_FOUND';

/// Código local de [RosterException] cuando la tablet no pudo guardar los
/// cursos o los estudiantes. No forma parte del contrato HTTP: existe para no
/// silenciar un fallo de `SharedPreferences` (CR-03).
const storageErrorCode = 'STORAGE_ERROR';

/// Error al gestionar cursos y estudiantes, con un código estable para
/// traducirlo en la interfaz (API-22 a API-25).
class RosterException implements Exception {
  /// Crea el error con su [code].
  const RosterException(this.code);

  /// Código del error, por ejemplo [usernameTakenCode].
  final String code;

  @override
  String toString() => 'RosterException($code)';
}

/// Cursos y estudiantes del profesor (CU-14).
///
/// Hoy la implementación es local y sin conexión; cuando exista Supabase,
/// esto pasará por API-22 a API-25 (ver `CLAUDE.md`).
abstract interface class RosterRepository {
  /// Los cursos del profesor (API-22).
  Future<List<Course>> courses();

  /// Crea un curso con [name] y [year] (API-23). Lanza [RosterException] con
  /// [validationErrorCode] si el nombre está vacío o el año no es positivo.
  Future<Course> createCourse(String name, int year);

  /// Los estudiantes de [courseId] (API-24). Lanza [RosterException] con
  /// [courseNotFoundCode] si el curso no existe.
  Future<List<StudentAccount>> students(String courseId);

  /// Crea un estudiante con [username] en [courseId] (API-25).
  ///
  /// El nombre se normaliza con `trim().toLowerCase()` y es único en la
  /// tablet. Lanza [RosterException] con [usernameTakenCode] si ya existe,
  /// [validationErrorCode] si el nombre está vacío y [courseNotFoundCode] si
  /// el curso no existe.
  Future<StudentAccount> createStudent(String username, String courseId);

  /// Mueve a [username] a [courseId]. Lanza [RosterException] con
  /// [studentNotFoundCode] si no existe y con [courseNotFoundCode] si el curso
  /// no existe.
  Future<StudentAccount> moveStudent(String username, String courseId);

  /// Borra a [username] del curso y su cuenta en esta tablet: su perfil, su
  /// colección y su historial. Lanza [RosterException] con
  /// [studentNotFoundCode] si no existe.
  Future<void> deleteStudent(String username);
}

/// Lo que el profesor ve de un estudiante: su saldo y sus cartas (CU-14).
class StudentOverview {
  /// Crea el resumen.
  const StudentOverview({
    required this.coins,
    required this.totalCards,
    required this.distinctCards,
  });

  /// Coins que tiene hoy.
  final int coins;

  /// Cartas que tiene, contando las copias.
  final int totalCards;

  /// Cartas distintas que tiene.
  final int distinctCards;
}

/// Saldo y colección de un estudiante, para el panel del profesor (CU-14).
///
/// Hoy se lee de los datos de la tablet; con Supabase vendrá del servidor.
abstract interface class StudentProgressRepository {
  /// El resumen de [username].
  Future<StudentOverview> overview(String username);
}
