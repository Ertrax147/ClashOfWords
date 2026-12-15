import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Rol elegido en el login.
enum LoginRole {
  /// Estudiante: entra con su nombre de usuario.
  student,

  /// Profesor: entra con credenciales y código.
  teacher,
}

/// Pestañas en píldora "Student / Teacher": la píldora morada se desliza de
/// una a otra (250 ms).
class RoleSelector extends StatelessWidget {
  /// Crea el selector.
  const RoleSelector({super.key, required this.role, required this.onChanged});

  /// Rol marcado.
  final LoginRole role;

  /// Se tocó otra pestaña.
  final ValueChanged<LoginRole> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(LoginRole value, String label, IconData icon) {
      return Expanded(
        child: Semantics(
          button: true,
          selected: role == value,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(value),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 20, color: AppColors.textPrimary),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: const TextStyle(
                      fontFamily: 'Fredoka',
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.input,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeInOut,
              alignment: role == LoginRole.student
                  ? Alignment.centerLeft
                  : Alignment.centerRight,
              child: FractionallySizedBox(
                widthFactor: 0.5,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.accent, AppColors.magenta],
                    ),
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              tab(LoginRole.student, 'Student', Icons.school_outlined),
              tab(LoginRole.teacher, 'Teacher', Icons.badge_outlined),
            ],
          ),
        ],
      ),
    );
  }
}
