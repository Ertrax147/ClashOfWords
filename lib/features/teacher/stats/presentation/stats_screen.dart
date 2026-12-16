import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/filter_dropdown.dart';
import '../../../history/domain/match_record.dart';
import '../../presentation/widgets/game_ui.dart';
import '../../presentation/widgets/teacher_widgets.dart';
import '../../courses/domain/course.dart';
import '../../courses/roster_providers.dart';
import '../domain/stats_repository.dart';
import '../stats_providers.dart';

/// Estadísticas por curso y por estudiante (CU-14), calculadas con el
/// historial guardado en esta tablet.
class StatsScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla.
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  String? _courseId;

  @override
  Widget build(BuildContext context) {
    final courses = ref.watch(coursesProvider);
    return courses.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const EmptyState(
        icon: Icons.error_outline,
        title: 'Could not load the courses',
        hint: 'Close the panel and open it again.',
      ),
      data: (list) {
        if (list.isEmpty) {
          return const EmptyState(
            icon: Icons.insights_outlined,
            title: 'No courses yet',
            hint: 'Create a course in Students & courses to see its stats.',
          );
        }
        final selected = list.firstWhere(
          (course) => course.id == _courseId,
          orElse: () => list.first,
        );
        return _StatsBody(
          courses: list,
          selected: selected,
          onCourse: (course) => setState(() => _courseId = course.id),
        );
      },
    );
  }
}

class _StatsBody extends ConsumerWidget {
  const _StatsBody({
    required this.courses,
    required this.selected,
    required this.onCourse,
  });

  final List<Course> courses;
  final Course selected;
  final ValueChanged<Course> onCourse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(courseStatsProvider(selected.id));
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: SectionHeader(
                  icon: Icons.insights,
                  title: 'Stats',
                  subtitle: 'How each course is playing',
                ),
              ),
              const _ThisTabletOnly(),
              const SizedBox(width: AppSpacing.md),
              SizedBox(
                width: 300,
                child: FilterDropdown<String>(
                  value: selected.id,
                  hint: 'Course',
                  items: [
                    for (final course in courses)
                      DropdownMenuItem(
                        value: course.id,
                        child: Text('${course.name} (${course.year})'),
                      ),
                  ],
                  onChanged: (id) {
                    if (id == null) return;
                    onCourse(courses.firstWhere((c) => c.id == id));
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            // Mientras carga otro curso se sigue mostrando el anterior.
            child: stats.when(
              skipLoadingOnReload: true,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => const EmptyState(
                icon: Icons.error_outline,
                title: 'Could not load the stats',
                hint: 'Pick the course again to retry.',
              ),
              data: (data) => _CourseStatsView(stats: data),
            ),
          ),
        ],
      ),
    );
  }
}

/// Aviso de que los números solo cuentan lo jugado en esta tablet.
class _ThisTabletOnly extends StatelessWidget {
  const _ThisTabletOnly();

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message:
          'Only matches played on this tablet are counted. Stats from other '
          'tablets will appear once online sync is available.',
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: AppColors.input,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: AppColors.panelBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.tablet_android,
              size: 18,
              color: AppColors.lavender,
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              'This tablet only',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.lavender),
            ),
          ],
        ),
      ),
    );
  }
}

class _CourseStatsView extends StatelessWidget {
  const _CourseStatsView({required this.stats});

  final CourseStats stats;

  @override
  Widget build(BuildContext context) {
    if (stats.students.isEmpty) {
      return const EmptyState(
        icon: Icons.groups_outlined,
        title: 'No students in this course',
        hint: 'Add students in Students & courses.',
      );
    }
    final rate = stats.winRatePercent;
    // Podio: los tres mejores win rate (con al menos una victoria).
    final ranked =
        [
          for (final p in stats.students)
            if ((p.winRatePercent ?? 0) > 0) p,
        ]..sort((a, b) {
          final byRate = (b.winRatePercent ?? 0).compareTo(
            a.winRatePercent ?? 0,
          );
          return byRate != 0 ? byRate : b.wins.compareTo(a.wins);
        });
    const podium = [Color(0xFFFBBF24), Color(0xFFD1D5DB), Color(0xFFD08A4B)];
    final medals = <String, Color>{
      for (var i = 0; i < ranked.length && i < 3; i++)
        ranked[i].username: podium[i],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _SummaryTile(
              index: 0,
              icon: Icons.groups,
              label: 'Students',
              number: stats.students.length,
            ),
            const SizedBox(width: AppSpacing.md),
            _SummaryTile(
              index: 1,
              icon: Icons.sports_esports,
              label: 'Played at least once',
              number: stats.activeStudents,
            ),
            const SizedBox(width: AppSpacing.md),
            _SummaryTile(
              index: 2,
              icon: Icons.flag,
              label: 'Matches',
              number: stats.played,
            ),
            const SizedBox(width: AppSpacing.md),
            _SummaryTile(
              index: 3,
              icon: Icons.emoji_events,
              label: 'Win rate',
              number: rate,
              suffix: '%',
              meter: rate == null ? null : rate / 100,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        const _HeaderRow(),
        const SizedBox(height: AppSpacing.xs),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            itemCount: stats.students.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.xs),
            itemBuilder: (_, index) => Entrance(
              index: index + 4,
              child: _StudentRow(
                player: stats.students[index],
                medal: medals[stats.students[index].username],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.index,
    required this.icon,
    required this.label,
    required this.number,
    this.suffix = '',
    this.meter,
  });

  final int index;
  final IconData icon;
  final String label;

  /// Valor del marcador, o `null` si todavía no hay datos (se ve "–").
  final int? number;
  final String suffix;

  /// Relleno del anillo, entre 0 y 1; sin anillo si es `null`.
  final double? meter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.displaySmall?.copyWith(
      color: Colors.white,
      fontSize: 40,
      height: 1.05,
    );
    final value = number == null
        ? Text('–', style: style)
        : CountUp(
            value: number!,
            style: style,
            format: (value) => '$value$suffix',
          );
    final score = ShaderMask(
      shaderCallback: (rect) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFFFFF1B8),
          AppColors.primaryStart,
          AppColors.primaryEnd,
        ],
      ).createShader(rect),
      blendMode: BlendMode.srcIn,
      child: value,
    );
    return Expanded(
      child: Entrance(
        index: index,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: bevelShape(cut: 14, line: gold.withValues(alpha: 0.55)),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF2C2450), Color(0xFF181430)],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -8,
                bottom: -10,
                child: ExcludeSemantics(
                  child: Icon(
                    icon,
                    size: 84,
                    color: AppColors.accent.withValues(alpha: 0.16),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label.toUpperCase(),
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: gold,
                              letterSpacing: 1.6,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          if (meter == null) score,
                        ],
                      ),
                    ),
                    if (meter != null)
                      RingGauge(
                        fraction: meter!,
                        size: 78,
                        child: ShaderMask(
                          shaderCallback: (rect) => const LinearGradient(
                            colors: [
                              AppColors.primaryStart,
                              AppColors.primaryEnd,
                            ],
                          ).createShader(rect),
                          blendMode: BlendMode.srcIn,
                          child: value is Text
                              ? value
                              : CountUp(
                                  value: number!,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    color: Colors.white,
                                  ),
                                  format: (v) => '$v$suffix',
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
    );
  }
}

const _nameFlex = 3;
const _numberFlex = 2;
const _lastFlex = 3;

class _HeaderRow extends StatelessWidget {
  const _HeaderRow();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: AppColors.lavender);
    Widget cell(String text, int flex, {TextAlign align = TextAlign.center}) =>
        Expanded(
          flex: flex,
          child: Text(text, textAlign: align, style: style),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Row(
        children: [
          cell('Student', _nameFlex, align: TextAlign.start),
          cell('Played', _numberFlex),
          cell('W / L / D', _numberFlex),
          cell('Win rate', _numberFlex),
          cell('vs System / 1v1', _numberFlex),
          cell('Last match', _lastFlex),
        ],
      ),
    );
  }
}

class _StudentRow extends StatelessWidget {
  const _StudentRow({required this.player, this.medal});

  final PlayerStats player;

  /// Color de la medalla del podio, o `null` si no está entre los tres mejores.
  final Color? medal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rate = player.winRatePercent;
    final last = player.lastPlayedAt;
    Widget cell(String text, int flex) => Expanded(
      flex: flex,
      child: Text(text, textAlign: TextAlign.center),
    );
    final rateColor = rate == null
        ? AppColors.lavender
        : rate >= 60
        ? AppColors.success
        : rate >= 40
        ? AppColors.orange
        : AppColors.error;
    return HoverCard(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.control),
        onTap: () => showDialog<void>(
          context: context,
          builder: (_) => PopIn(child: _RecentMatchesDialog(player: player)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: minTouchTarget + 8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: DefaultTextStyle.merge(
              style: theme.textTheme.bodyLarge,
              child: Row(
                children: [
                  Expanded(
                    flex: _nameFlex,
                    child: Row(
                      children: [
                        Medallion(
                          size: 36,
                          ring: medal ?? AppColors.panelBorder,
                          letter: player.username.isEmpty
                              ? '?'
                              : player.username[0].toUpperCase(),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            player.username,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                  cell('${player.played}', _numberFlex),
                  Expanded(
                    flex: _numberFlex,
                    child: Text.rich(
                      textAlign: TextAlign.center,
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${player.wins}',
                            style: const TextStyle(color: AppColors.success),
                          ),
                          const TextSpan(text: ' / '),
                          TextSpan(
                            text: '${player.losses}',
                            style: const TextStyle(color: AppColors.error),
                          ),
                          const TextSpan(text: ' / '),
                          TextSpan(
                            text: '${player.draws}',
                            style: const TextStyle(color: AppColors.lavender),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    flex: _numberFlex,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            rate == null ? '–' : '$rate%',
                            style: TextStyle(
                              color: rateColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (rate != null) ...[
                            const SizedBox(height: 4),
                            MeterBar(
                              fraction: rate / 100,
                              colors: [
                                rateColor.withValues(alpha: 0.7),
                                rateColor,
                              ],
                              height: 5,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  cell('${player.vsSystem} / ${player.oneVsOne}', _numberFlex),
                  cell(last == null ? 'Never' : _dateText(last), _lastFlex),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ventana con las partidas recientes de un estudiante.
///
/// El detalle partida por partida es provisorio: hoy sale del historial de
/// esta tablet y con la sincronización traerá también el de otras tablets.
class _RecentMatchesDialog extends ConsumerWidget {
  const _RecentMatchesDialog({required this.player});

  final PlayerStats player;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final matches = ref.watch(recentMatchesProvider(player.username));
    return AlertDialog(
      title: DialogTitle(
        icon: Icons.history,
        text: 'Recent matches · ${player.username}',
      ),
      content: SizedBox(
        width: 480,
        child: matches.when(
          loading: () => const SizedBox(
            height: 80,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, _) => const Text('Could not load the matches.'),
          data: (records) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (records.isEmpty)
                const Text('This student has not played on this tablet yet.')
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final record in records) _MatchLine(record: record),
                    ],
                  ),
                ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Placeholder: matches played on other tablets will show here '
                'once online sync is available.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.lavender,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _MatchLine extends StatelessWidget {
  const _MatchLine({required this.record});

  final MatchRecord record;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (record.outcome) {
      MatchOutcome.win => ('Victory', AppColors.success),
      MatchOutcome.loss => ('Defeat', AppColors.error),
      MatchOutcome.draw => ('Draw', AppColors.lavender),
    };
    final mode = switch (record.mode) {
      MatchMode.vsSystem => 'vs System',
      MatchMode.localOneVsOne => '1 vs 1',
    };
    final icon = switch (record.outcome) {
      MatchOutcome.win => Icons.emoji_events,
      MatchOutcome.loss => Icons.close,
      MatchOutcome.draw => Icons.handshake_outlined,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.input,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border(left: BorderSide(color: color, width: 4)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                flex: 2,
                child: Text(label, style: TextStyle(color: color)),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  '${record.myTrophies} – ${record.opponentTrophies} · $mode',
                ),
              ),
              Expanded(flex: 3, child: Text(_dateText(record.playedAt))),
            ],
          ),
        ),
      ),
    );
  }
}

String _dateText(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)} '
      '${two(date.hour)}:${two(date.minute)}';
}
