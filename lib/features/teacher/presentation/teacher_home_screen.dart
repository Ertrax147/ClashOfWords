import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/widgets/account_chip.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_panel.dart';
import '../../auth/auth_providers.dart';
import '../../auth/domain/app_user.dart';
import '../cards/presentation/cards_admin_screen.dart';
import '../codes/presentation/reward_codes_screen.dart';
import '../courses/presentation/students_courses_screen.dart';
import '../stats/presentation/stats_screen.dart';
import 'widgets/teacher_widgets.dart';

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
                // Una sola barra: la marca, el título y la cuenta, en vez de
                // un encabezado de bienvenida aparte.
                Entrance(
                  offset: const Offset(0, -0.4),
                  child: Row(
                    children: [
                      const _BrandMark(),
                      const SizedBox(width: AppSpacing.md),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              'Teacher panel',
                              style: theme.textTheme.headlineSmall,
                            ),
                          ),
                          Text(
                            'Clash of Words',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.orange,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      AccountChip(
                        username: displayName,
                        onSignOut: () =>
                            ref.read(sessionProvider.notifier).signOut(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Entrance(
                        offset: const Offset(-0.15, 0),
                        child: _RailPanel(
                          child: NavigationRail(
                            backgroundColor: Colors.transparent,
                            selectedIndex: _selected.index,
                            onDestinationSelected: (index) => setState(
                              () => _selected = _PanelSection.values[index],
                            ),
                            labelType: NavigationRailLabelType.all,
                            useIndicator: false,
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
                                  icon: _RailIcon(icon: section.icon),
                                  selectedIcon: _RailIcon(
                                    icon: section.selectedIcon,
                                    selected: true,
                                  ),
                                  label: Text(section.label),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: AppSpacing.xs,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: AppPanel(
                          padding: EdgeInsets.zero,
                          child: AnimatedSwitcher(
                            duration: AppMotion.of(context, AppMotion.enter),
                            switchInCurve: AppMotion.enterCurve,
                            switchOutCurve: AppMotion.exitCurve,
                            layoutBuilder: (current, previous) => Stack(
                              fit: StackFit.expand,
                              children: [...previous, ?current],
                            ),
                            transitionBuilder: (child, animation) =>
                                FadeTransition(
                                  opacity: animation,
                                  child: SlideTransition(
                                    position: Tween<Offset>(
                                      begin: const Offset(0.03, 0),
                                      end: Offset.zero,
                                    ).animate(animation),
                                    child: child,
                                  ),
                                ),
                            child: KeyedSubtree(
                              key: ValueKey(_selected),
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

/// Marca del panel: cuadro morado con degradado y una carta, como el logo
/// del menú del estudiante pero en chico.
class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.accent, AppColors.magenta],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withValues(alpha: 0.55),
            blurRadius: 18,
          ),
        ],
      ),
      child: const Icon(Icons.shield_moon, color: AppColors.textPrimary),
    ),
  );
}

/// Panel oscuro de la barra lateral, con un degradado muy tenue hacia el
/// acento para separarlo del contenido.
class _RailPanel extends StatelessWidget {
  const _RailPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(AppRadius.card),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.lerp(AppColors.panel, AppColors.accent, 0.16)!,
          AppColors.panel,
        ],
      ),
      border: Border.all(color: AppColors.panelBorder, width: 1.5),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: child,
    ),
  );
}

/// Ícono de una sección de la barra lateral. Elegida, va sobre una píldora
/// con degradado que crece y brilla.
class _RailIcon extends StatelessWidget {
  const _RailIcon({required this.icon, this.selected = false});

  final IconData icon;
  final bool selected;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: selected ? 0.85 : 1, end: 1),
    duration: AppMotion.of(context, AppMotion.enter),
    curve: Curves.easeOutBack,
    builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
    child: Container(
      width: 60,
      height: 36,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        gradient: selected
            ? const LinearGradient(
                colors: [AppColors.accent, AppColors.magenta],
              )
            : null,
        boxShadow: selected
            ? [
                BoxShadow(
                  color: AppColors.accent.withValues(alpha: 0.6),
                  blurRadius: 16,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Icon(icon),
    ),
  );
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
