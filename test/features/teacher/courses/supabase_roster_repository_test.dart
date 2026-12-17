import 'package:clash_of_words/features/teacher/courses/data/supabase_roster_repository.dart';
import 'package:clash_of_words/features/teacher/courses/domain/course.dart';
import 'package:clash_of_words/features/teacher/courses/domain/roster_repository.dart';
import 'package:clash_of_words/features/teacher/courses/domain/student_account.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRoster implements RosterRepository {
  @override
  Future<List<Course>> courses() async => const [];

  @override
  Future<Course> createCourse(String name, int year) async =>
      Course(id: 'c1', name: name, year: year);

  @override
  Future<StudentAccount> createStudent(String username, String courseId) async =>
      StudentAccount(id: 's1', username: username, courseId: courseId);

  @override
  Future<void> deleteStudent(String username) async {}

  @override
  Future<StudentAccount> moveStudent(String username, String courseId) async =>
      StudentAccount(id: 's1', username: username, courseId: courseId);

  @override
  Future<List<StudentAccount>> students(String courseId) async => const [];
}

void main() {
  test('createStudent normaliza username e invoca crear-estudiante', () async {
    Map<String, dynamic>? sentBody;
    final repo = SupabaseRosterRepository(
      localFallback: _FakeRoster(),
      invokeFunction: (fn, body) async {
        expect(fn, 'crear-estudiante');
        sentBody = body;
        return {
          'estudiante': {
            'id': 'stu-uuid-1',
            'nombre_usuario': 'ana_perez',
            'curso_id': 'curso-1',
            'coins': 100,
          },
        };
      },
    );

    final student = await repo.createStudent('  Ana_Perez  ', 'curso-1');
    expect(sentBody?['nombre_usuario'], 'ana_perez');
    expect(sentBody?['curso_id'], 'curso-1');
    expect(student.id, 'stu-uuid-1');
    expect(student.username, 'ana_perez');
    expect(student.coins, 100);
  });

  test('createStudent lanza VALIDATION_ERROR si username esta vacio', () async {
    final repo = SupabaseRosterRepository(localFallback: _FakeRoster());

    await expectLater(
      () => repo.createStudent('   ', 'curso-1'),
      throwsA(
        isA<RosterException>().having((e) => e.code, 'code', validationErrorCode),
      ),
    );
  });
}
