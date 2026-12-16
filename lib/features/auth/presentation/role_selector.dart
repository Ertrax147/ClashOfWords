import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';

/// Rol elegido en el login.
enum LoginRole {
  /// Estudiante: entra con su nombre de usuario.
  student,

  /// Profesor: entra con credenciales y código.
  teacher,
}

/// Pestañas en píldora "Student / Teacher": la píldora morada se desliza de
/// una a otra (250 ms). Cada pestaña responde al mouse y al teclado.
class RoleSelector extends StatelessWidget {
  /// Crea el selector.
  const RoleSelector({super.key, required this.role, required this.onChanged});

  /// Rol marcado.
  final LoginRole role;

  /// Se tocó otra pestaña.
  final ValueChanged<LoginRole> onChanged;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.titleSmall;

    Widget tab(LoginRole value, String label, IconData icon) {
      return Expanded(
        child: Semantics(
          button: true,
          selected: role == value,
          excludeSemantics: true,
          label: label,
          child: InkWell(
            onTap: () => onChanged(value),
            customBorder: const StadiumBorder(),
            splashFactory: InkRipple.splashFactory,
            child: Container(
              constraints: const BoxConstraints(minHeight: minTouchTarget),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 20, color: AppColors.textPrimary),
                  const SizedBox(width: AppSpacing.sm),
                  Text(label, style: labelStyle),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: AppColors.input,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: AppMotion.of(context, AppMotion.standard),
              curve: AppMotion.curve,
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
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
            ),
          ),
          // Material propio, sobre la píldora, para que se vean el hover y el
          // foco de cada pestaña.
          Material(
            type: MaterialType.transparency,
            child: Row(
              children: [
                tab(LoginRole.student, 'Student', Icons.school_outlined),
                tab(LoginRole.teacher, 'Teacher', Icons.badge_outlined),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
