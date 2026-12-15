import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/auth_providers.dart';
import '../../auth/data/local_auth_repository.dart';
import 'data/local_roster_repository.dart';
import 'domain/course.dart';
import 'domain/roster_repository.dart';
import 'domain/student_account.dart';

/// Cursos y estudiantes del profesor (CU-14). Los tests pueden reemplazarlo.
///
/// Mientras no exista Supabase, el panel usa la implementación local y por
/// eso necesita el login local: el alta de estudiantes escribe en su almacén
/// (AC-T009-3). La versión con backend usará API-22 a API-25.
final rosterRepositoryProvider = Provider<RosterRepository>((ref) {
  final auth = ref.watch(authRepositoryProvider);
  if (auth is! LocalAuthRepository) {
    throw StateError(
      'The local roster needs LocalAuthRepository; the Supabase version will '
      'use API-22 to API-25 instead.',
    );
  }
  return LocalRosterRepository(authRepository: auth);
});

/// Cursos del profesor, en el orden en que se crearon (API-22).
final coursesProvider = FutureProvider.autoDispose<List<Course>>(
  (ref) => ref.watch(rosterRepositoryProvider).courses(),
);

/// Estudiantes de un curso (API-24).
final studentsProvider = FutureProvider.autoDispose
    .family<List<StudentAccount>, String>(
      (ref, courseId) => ref.watch(rosterRepositoryProvider).students(courseId),
    );

/// Texto por defecto para un error que no viene del contrato.
const rosterUnexpectedError = 'Something went wrong. Please try again.';

/// Explica en inglés, para la pantalla, qué salió mal (API-23 a API-25).
String explainRosterError(String code) => switch (code) {
  usernameTakenCode => 'Username already taken (USERNAME_TAKEN)',
  courseNotFoundCode => 'That course no longer exists.',
  validationErrorCode => 'Check the data and try again.',
  storageErrorCode => 'Could not save the changes. Please try again.',
  _ => rosterUnexpectedError,
};
