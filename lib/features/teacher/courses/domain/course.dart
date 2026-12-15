/// Curso del profesor, con nombre y año (CU-14, API-22 y API-23).
class Course {
  /// Crea el curso.
  const Course({required this.id, required this.name, required this.year});

  /// Identificador estable del curso.
  final String id;

  /// Nombre visible del curso, sin espacios de sobra.
  final String name;

  /// Año del curso, por ejemplo 2026.
  final int year;
}
