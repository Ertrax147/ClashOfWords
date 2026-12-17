import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/auth_providers.dart';
import '../../auth/data/local_auth_repository.dart';
import '../../catalog/catalog_providers.dart';
import '../../collection/data/local_collection_repository.dart';
import '../../profile/data/shared_prefs_profile_repository.dart';
import '../../../core/supabase/supabase_config.dart';
import 'data/local_roster_repository.dart';
import 'data/supabase_roster_repository.dart';
import 'data/local_student_progress_repository.dart';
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
  if (SupabaseConfig.isConfigured) {
    final fallback = auth is LocalAuthRepository
        ? LocalRosterRepository(authRepository: auth)
        : LocalRosterRepository(authRepository: LocalAuthRepository(teacherPin: ''));
    return SupabaseRosterRepository(localFallback: fallback);
  }
  if (auth is! LocalAuthRepository) {
    throw StateError(
      'The local roster needs LocalAuthRepository; the Supabase version will '
      'use API-22 to API-25 instead.',
    );
  }
  return LocalRosterRepository(authRepository: auth);
});

/// Saldo y colección reales de los estudiantes (CU-14). Los tests pueden
/// reemplazarlo; con Supabase vendrá del servidor.
final studentProgressRepositoryProvider =
    FutureProvider<StudentProgressRepository>((ref) async {
      final catalog = await ref.watch(catalogProvider.future);
      return LocalStudentProgressRepository(
        profileFor: (username) =>
            SharedPrefsProfileRepository(username: username),
        collectionFor: (username) =>
            LocalCollectionRepository(username: username, catalog: catalog),
      );
    });

/// Saldo y cartas de un estudiante, por nombre de usuario.
final studentOverviewProvider = FutureProvider.autoDispose
    .family<StudentOverview, String>((ref, username) async {
      final repository = await ref.watch(
        studentProgressRepositoryProvider.future,
      );
      return repository.overview(username);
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
  studentNotFoundCode => 'That student no longer exists.',
  validationErrorCode => 'Check the data and try again.',
  storageErrorCode => 'Could not save the changes. Please try again.',
  _ => rosterUnexpectedError,
};
