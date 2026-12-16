import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/widgets/account_chip.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_panel.dart';
import '../../auth/auth_providers.dart';
import '../../auth/domain/app_user.dart';
import '../cards/presentation/cards_admin_screen.dart';
import '../codes/presentation/reward_codes_screen.dart';
import '../courses/presentation/students_courses_screen.dart';
import '../stats/presentation/stats_screen.dart';

/// Panel del profesor: navegación lateral entre las secciones del curso
/// (RF-01), con el mismo estilo que el menú del estudiante.
///
/// Todas las secciones están implementadas: "Cards" (CU-02), "Reward codes"
/// (CU-15), "Stats" y "Students & courses" (CU-14).
class TeacherHomeScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla.
  const TeacherHomeScreen({super.key});

  @override
  ConsumerState<TeacherHomeScreen> createState() => _TeacherHomeScreenState();
}

class _TeacherHomeScreenState extends ConsumerState<TeacherHomeScreen> {
  _PanelSection _selected = _PanelSection.cards;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = ref.watch(sessionProvider).value;
    final displayName = switch (user) {
      Teacher(:final displayName) => displayName,
      _ => '',
    };
    // RNF-10 pide 14 pt como mínimo; el estilo por defecto del rail
    // (labelMedium) es más chico, así que se fija bodyMedium en las etiquetas.
    final labelStyle = theme.textTheme.bodyMedium;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AppBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Una sola barra: el título y la cuenta, en vez de un
                // encabezado de bienvenida aparte.
                Row(
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Teacher panel',
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                    const Spacer(),
                    AccountChip(
                      username: displayName,
                      onSignOut: () =>
                          ref.read(sessionProvider.notifier).signOut(),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppPanel(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.sm,
                        ),
                        child: NavigationRail(
                          backgroundColor: Colors.transparent,
                          selectedIndex: _selected.index,
                          onDestinationSelected: (index) => setState(
                            () => _selected = _PanelSection.values[index],
                          ),
                          labelType: NavigationRailLabelType.all,
                          indicatorColor: AppColors.accent.withValues(
                            alpha: 0.35,
                          ),
                          selectedIconTheme: const IconThemeData(
                            color: AppColors.textPrimary,
                          ),
                          unselectedIconTheme: const IconThemeData(
                            color: AppColors.lavender,
                          ),
                          selectedLabelTextStyle: labelStyle?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                          unselectedLabelTextStyle: labelStyle?.copyWith(
                            color: AppColors.lavender,
                          ),
                          destinations: [
                            for (final section in _PanelSection.values)
                              NavigationRailDestination(
                                icon: Icon(section.icon),
                                selectedIcon: Icon(section.selectedIcon),
                                label: Text(section.label),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: AppPanel(
                          padding: EdgeInsets.zero,
                          child: switch (_selected) {
                            _PanelSection.cards => const CardsAdminScreen(),
                            _PanelSection.rewardCodes =>
                              const RewardCodesScreen(),
                            _PanelSection.stats => const StatsScreen(),
                            _PanelSection.studentsAndCourses =>
                              const StudentsCoursesScreen(),
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Secciones del panel, en el orden en que aparecen en la barra lateral.
enum _PanelSection {
  cards(label: 'Cards', icon: Icons.style_outlined, selectedIcon: Icons.style),
  rewardCodes(
    label: 'Reward codes',
    icon: Icons.card_giftcard_outlined,
    selectedIcon: Icons.card_giftcard,
  ),
  stats(
    label: 'Stats',
    icon: Icons.insights_outlined,
    selectedIcon: Icons.insights,
  ),
  studentsAndCourses(
    label: 'Students & courses',
    icon: Icons.groups_outlined,
    selectedIcon: Icons.groups,
  );

  const _PanelSection({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  /// Nombre visible de la sección.
  final String label;

  /// Icono de la sección sin seleccionar.
  final IconData icon;

  /// Icono de la sección seleccionada.
  final IconData selectedIcon;
}
