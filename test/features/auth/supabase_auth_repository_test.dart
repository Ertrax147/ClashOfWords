import 'package:clash_of_words/core/supabase/api_error.dart';
import 'package:clash_of_words/features/auth/data/local_auth_repository.dart';
import 'package:clash_of_words/features/auth/data/supabase_auth_repository.dart';
import 'package:clash_of_words/features/auth/domain/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('completa el flujo de dos pasos de login-profesor y guarda sesion', () async {
    final llamadas = <Map<String, dynamic>>[];
    String? tokenAplicado;

    final repo = SupabaseAuthRepository(
      localFallback: const LocalAuthRepository(teacherPin: ''),
      invokeFunction: (fn, body) async {
        expect(fn, 'login-profesor');
        llamadas.add(body);
        if (body['paso'] == 'credenciales') {
          return {
            'requiere_pin': true,
            'profesor': {'id': 'prof-1', 'nombre_usuario': 'Orlando'},
          };
        }
        return {
          'profesor': {'id': 'prof-1', 'nombre_usuario': 'Orlando'},
          'session': {
            'access_token': 'acc-123',
            'refresh_token': 'ref-456',
            'expires_at': 1800000000,
          },
        };
      },
      setSession: (refreshToken) async {
        tokenAplicado = refreshToken;
      },
    );

    final challenge = await repo.signInTeacher('  Orlando@UFRO.cl ', 'secret');
    expect(challenge.id, 'prof-1');
    expect(challenge.displayName, 'Orlando');

    final teacher = await repo.verifyTeacherCode(challenge, ' 1234 ');
    expect(teacher.id, 'prof-1');
    expect(teacher.displayName, 'Orlando');
    expect(tokenAplicado, 'ref-456');
    expect(llamadas.length, 2);
    expect(llamadas[0]['email'], 'orlando@ufro.cl');
    expect(llamadas[1]['pin'], '1234');
  });

  test('completa login-estudiante, normaliza nombre y guarda sesion', () async {
    Map<String, dynamic>? enviado;
    String? tokenAplicado;

    final repo = SupabaseAuthRepository(
      localFallback: const LocalAuthRepository(teacherPin: ''),
      invokeFunction: (fn, body) async {
        expect(fn, 'login-estudiante');
        enviado = body;
        return {
          'estudiante': {
            'id': 'est-1',
            'nombre_usuario': 'sofia5a',
            'curso_id': 'curso-1',
          },
          'session': {
            'access_token': 'acc-est',
            'refresh_token': 'ref-est',
            'expires_at': 1800000000,
          },
        };
      },
      setSession: (refreshToken) async {
        tokenAplicado = refreshToken;
      },
    );

    final student = await repo.signInStudent('  Sofia5A ');
    expect(enviado?['nombre_usuario'], 'sofia5a');
    expect(student.id, 'est-1');
    expect(student.username, 'sofia5a');
    expect(student.courseId, 'curso-1');
    expect(tokenAplicado, 'ref-est');
  });

  test('propaga INVALID_CREDENTIALS cuando el PIN o clave no calzan', () async {
    final repo = SupabaseAuthRepository(
      localFallback: const LocalAuthRepository(teacherPin: ''),
      invokeFunction: (fn, body) async {
        throw const ApiError(
          codigo: invalidCredentialsCode,
          mensaje: 'Credenciales o codigo incorrectos.',
          statusCode: 401,
        );
      },
    );

    await expectLater(
      () => repo.signInTeacher('bad@ufro.cl', 'wrong'),
      throwsA(
        isA<AuthException>().having((e) => e.code, 'code', invalidCredentialsCode),
      ),
    );
  });
}
