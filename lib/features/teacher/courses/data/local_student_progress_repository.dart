import '../../../collection/domain/collection_repository.dart';
import '../../../profile/domain/profile_repository.dart';
import '../domain/roster_repository.dart';

/// Lee el saldo y la colección reales de un estudiante en esta tablet
/// (CU-14, RNF-05).
class LocalStudentProgressRepository implements StudentProgressRepository {
  /// Crea el lector. [profileFor] y [collectionFor] entregan los
  /// repositorios del estudiante pedido.
  const LocalStudentProgressRepository({
    required this.profileFor,
    required this.collectionFor,
  });

  /// Perfil de un estudiante, por nombre de usuario.
  final ProfileRepository Function(String username) profileFor;

  /// Colección de un estudiante, por nombre de usuario.
  final CollectionRepository Function(String username) collectionFor;

  @override
  Future<StudentOverview> overview(String username) async {
    final profile = await profileFor(username).load();
    final collection = await collectionFor(username).load();
    var total = 0;
    for (final id in collection.copies.keys) {
      total += collection.copiesOf(id);
    }
    return StudentOverview(
      coins: profile.coins,
      totalCards: total,
      distinctCards: collection.copies.length,
    );
  }
}
