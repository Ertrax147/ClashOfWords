/// Quién usa la app, según su rol (RF-01).
sealed class AppUser {
  const AppUser();
}

/// Estudiante identificado solo por su nombre de usuario, sin datos
/// personales (RNF-05).
class Student extends AppUser {
  /// Crea el estudiante.
  const Student({
    required this.id,
    required this.username,
    required this.courseId,
  });

  /// Identificador del perfil, estable entre sesiones.
  final String id;

  /// Nombre de usuario, ya normalizado (trim y minúsculas).
  final String username;

  /// Curso al que pertenece, asignado por el profesor. Vacío mientras no
  /// exista la gestión de cursos (ver CLAUDE.md, Supabase pendiente).
  final String courseId;
}

/// Profesor autenticado con credenciales y un código de seguridad.
class Teacher extends AppUser {
  /// Crea el profesor.
  const Teacher({required this.id, required this.displayName});

  /// Identificador de la cuenta.
  final String id;

  /// Nombre para mostrar en la interfaz.
  final String displayName;
}
