import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/layout/screen_size.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/widgets/account_chip.dart';
import '../../../core/widgets/app_background.dart';
import '../../auth/auth_providers.dart';
import '../../auth/domain/app_user.dart';
import '../cards/presentation/cards_admin_screen.dart';
import '../codes/presentation/reward_codes_screen.dart';
import '../courses/presentation/students_courses_screen.dart';
import '../stats/presentation/stats_screen.dart';
import '../../../core/widgets/game_ui.dart';
import '../../../core/widgets/game_widgets.dart';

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
    // En un celular el alto no alcanza para el emblema y las cuatro
    // secciones con su nombre: la barra lateral se angosta, sin emblema, y
    // solo nombra la sección elegida.
    final phone = context.isPhone;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AppBackground(
        child: EmberField(
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.all(phone ? AppSpacing.sm : AppSpacing.lg),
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
                  SizedBox(height: phone ? AppSpacing.sm : AppSpacing.md),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Entrance(
                          offset: const Offset(-0.15, 0),
                          child: _RailPanel(
                            width: phone ? 104 : 150,
                            child: NavigationRail(
                              backgroundColor: Colors.transparent,
                              selectedIndex: _selected.index,
                              onDestinationSelected: (index) => setState(
                                () => _selected = _PanelSection.values[index],
                              ),
                              minWidth: phone ? 88 : 130,
                              labelType: phone
                                  ? NavigationRailLabelType.selected
                                  : NavigationRailLabelType.all,
                              leading: phone ? null : const _RailEmblem(),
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
                        SizedBox(width: phone ? AppSpacing.sm : AppSpacing.md),
                        Expanded(
                          child: FramedPanel(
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
                                  _PanelSection.cards =>
                                    const CardsAdminScreen(),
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

/// Marco de la barra lateral.
class _RailPanel extends StatelessWidget {
  const _RailPanel({required this.child, this.width = 150});

  final Widget child;

  /// Ancho de la barra.
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: FramedPanel(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: child,
    ),
  );
}

/// Escudo con cartas arriba de la barra lateral.
class _RailEmblem extends StatelessWidget {
  const _RailEmblem();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Column(
      children: [
        const Medallion(icon: Icons.auto_awesome, size: 40),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'ADMIN',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: gold,
            letterSpacing: 3,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 72, child: GoldRule()),
      ],
    ),
  );
}

/// Ícono de una sección de la barra lateral. Elegida, va sobre una placa
/// biselada con degradado, filete dorado y brillo.
class _RailIcon extends StatelessWidget {
  const _RailIcon({required this.icon, this.selected = false});

  final IconData icon;
  final bool selected;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: selected ? 0.8 : 1, end: 1),
    duration: AppMotion.of(context, AppMotion.enter),
    curve: Curves.easeOutBack,
    builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
    child: Container(
      width: 76,
      height: 38,
      decoration: selected
          ? ShapeDecoration(
              shape: bevelShape(cut: 9, line: gold, width: 1.5),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.accent, AppColors.magenta],
              ),
              shadows: [
                BoxShadow(
                  color: AppColors.accent.withValues(alpha: 0.7),
                  blurRadius: 18,
                ),
              ],
            )
          : null,
      child: Icon(icon, size: 26),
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
