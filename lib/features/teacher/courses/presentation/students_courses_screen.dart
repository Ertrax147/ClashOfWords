import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../catalog/catalog_providers.dart';
import '../../../history/data/local_card_acquisition_repository.dart';
import '../../../history/domain/card_acquisition_record.dart';


import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/filter_dropdown.dart';
import '../../presentation/widgets/game_ui.dart';
import '../../presentation/widgets/teacher_widgets.dart';
import '../domain/course.dart';
import '../domain/roster_repository.dart';
import '../domain/student_account.dart';
import '../roster_providers.dart';
import 'student_profile_screen.dart';


/// Cursos del profesor y estudiantes de cada curso (CU-14, RF-01).
///
/// Se muestra dentro del panel del profesor, en la sección
/// "Students & courses". Lista los cursos y, al elegir uno, sus estudiantes
/// con el botón para dar de alta a uno nuevo.
class StudentsCoursesScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla.
  const StudentsCoursesScreen({super.key});

  @override
  ConsumerState<StudentsCoursesScreen> createState() =>
      _StudentsCoursesScreenState();
}

class _StudentsCoursesScreenState extends ConsumerState<StudentsCoursesScreen> {
  String? _selectedCourseId;

  Future<void> _createCourse() async {
    final course = await showDialog<Course>(
      context: context,
      builder: (_) => const PopIn(child: _CourseFormDialog()),
    );
    if (course == null || !mounted) return;
    setState(() => _selectedCourseId = course.id);
    ref.invalidate(coursesProvider);
  }

  /// El curso elegido, o el primero si todavía no se eligió ninguno.
  Course? _effectiveCourse(List<Course> courses) {
    for (final course in courses) {
      if (course.id == _selectedCourseId) return course;
    }
    return courses.isEmpty ? null : courses.first;
  }

  @override
  Widget build(BuildContext context) {
    final courses = ref.watch(coursesProvider);
    return courses.when(
      loading: () => const _Loading('Loading courses'),
      error: (_, _) => _ErrorState(
        message: 'Could not load the courses.',
        onRetry: () => ref.invalidate(coursesProvider),
      ),
      data: (courses) {
        final selected = _effectiveCourse(courses);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.xl,
                AppSpacing.md,
              ),
              child: Entrance(
                offset: const Offset(0, -0.2),
                child: SectionHeader(
                  icon: Icons.groups,
                  title: 'Courses',
                  subtitle: 'Pick one to manage its students',
                  actions: [
                    if (courses.isNotEmpty)
                      PanelButton(
                        onPressed: _createCourse,
                        icon: Icons.add,
                        label: 'New course',
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: courses.isEmpty
                  ? EmptyIllustration(
                      icon: Icons.groups,
                      title: 'No courses yet. Create the first one.',
                      hint: 'A course groups the students of a class.',
                      action: PanelButton(
                        onPressed: _createCourse,
                        icon: Icons.add,
                        label: 'New course',
                      ),
                    )
                  : Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            children: [
                              for (final (index, course) in courses.indexed)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: AppSpacing.sm,
                                  ),
                                  child: Entrance(
                                    index: index,
                                    child: _CourseTile(
                                      course: course,
                                      selected: course.id == selected?.id,
                                      onTap: () => setState(
                                        () => _selectedCourseId = course.id,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(
                          flex: 3,
                          // `courses` no está vacío acá, así que siempre hay
                          // un curso elegido (el primero o el tocado).
                          child: _StudentsPane(course: selected!),
                        ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Un curso en la lista, con su nombre y año.
class _CourseTile extends StatelessWidget {
  const _CourseTile({
    required this.course,
    required this.selected,
    required this.onTap,
  });

  final Course course;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: HoverCard(
      selected: selected,
      child: ListTile(
        onTap: onTap,
        selected: selected,
        leading: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.quick),
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.control),
            gradient: selected
                ? const LinearGradient(
                    colors: [AppColors.accent, AppColors.magenta],
                  )
                : null,
            color: selected ? null : AppColors.input,
          ),
          child: const Icon(Icons.school_outlined),
        ),
        selectedColor: AppColors.textPrimary,
        iconColor: AppColors.lavender,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        title: Text(course.name, style: Theme.of(context).textTheme.titleSmall),
        subtitle: Text(
          'Year ${course.year}',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        trailing: AnimatedOpacity(
          duration: AppMotion.of(context, AppMotion.quick),
          opacity: selected ? 1 : 0,
          child: const Icon(Icons.chevron_right),
        ),
      ),
    ),
  );
}

/// Estudiantes del curso elegido, con el alta de uno nuevo (API-24, API-25).
class _StudentsPane extends ConsumerWidget {
  const _StudentsPane({required this.course});

  final Course course;

  Future<void> _addStudent(BuildContext context, WidgetRef ref) async {
    final student = await showDialog<StudentAccount>(
      context: context,
      builder: (_) => PopIn(child: _StudentFormDialog(courseId: course.id)),
    );
    if (student == null || !context.mounted) return;
    ref.invalidate(studentsProvider(course.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final students = ref.watch(studentsProvider(course.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.lg,
            AppSpacing.xl,
            AppSpacing.md,
          ),
          child: SectionHeader(
            icon: Icons.school,
            title: course.name,
            subtitle: 'Its students',
            actions: [
              if (!(students.value?.isEmpty ?? false))
                PanelButton(
                  onPressed: () => _addStudent(context, ref),
                  icon: Icons.person_add_alt_1_outlined,
                  label: 'Add student',
                ),
            ],
          ),
        ),
        Expanded(
          child: students.when(
            loading: () => const _Loading('Loading students'),
            error: (error, _) => _ErrorState(
              message: switch (error) {
                RosterException(:final code) => explainRosterError(code),
                _ => 'Could not load the students.',
              },
              onRetry: () => ref.invalidate(studentsProvider(course.id)),
            ),
            data: (students) => students.isEmpty
                ? EmptyIllustration(
                    icon: Icons.person_add_alt_1,
                    title: 'No students yet.',
                    hint: 'Add the first student of this course.',
                    action: PanelButton(
                      onPressed: () => _addStudent(context, ref),
                      icon: Icons.person_add_alt_1_outlined,
                      label: 'Add student',
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 330,
                          mainAxisExtent: 148,
                          crossAxisSpacing: AppSpacing.md,
                          mainAxisSpacing: AppSpacing.md,
                        ),
                    itemCount: students.length,
                    itemBuilder: (_, index) => Entrance(
                      index: index,
                      child: _StudentTile(
                        student: students[index],
                        course: course,
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// Un estudiante del curso, con su saldo, sus cartas y las acciones del
/// profesor: ver el detalle, mover de curso y borrar (CU-14).
///
/// El saldo y las cartas se leen de los datos reales de la cuenta, no del
/// roster, que guarda solo el saldo de alta (CR-02).
class _StudentTile extends ConsumerWidget {
  const _StudentTile({required this.student, required this.course});

  final StudentAccount student;
  final Course course;

  void _refresh(WidgetRef ref) {
    ref.invalidate(studentsProvider(course.id));
    ref.invalidate(studentOverviewProvider(student.username));
  }

  Future<void> _move(BuildContext context, WidgetRef ref) async {
    final moved = await showDialog<Course>(
      context: context,
      builder: (_) => PopIn(
        child: _MoveStudentDialog(student: student, from: course),
      ),
    );
    if (moved == null || !context.mounted) return;
    ref.invalidate(studentsProvider(moved.id));
    _refresh(ref);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${student.username} moved to ${moved.name}.')),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final deleted = await showDialog<bool>(
      context: context,
      builder: (_) => PopIn(child: _DeleteStudentDialog(student: student)),
    );
    if (deleted != true || !context.mounted) return;
    _refresh(ref);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('${student.username} deleted.')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final overview = ref.watch(studentOverviewProvider(student.username));
    final summary = overview.when(
      data: (o) =>
          '${o.coins} coins · ${o.totalCards} '
          '${o.totalCards == 1 ? 'card' : 'cards'} '
          '(${o.distinctCards} different)',
      loading: () => 'Loading…',
      error: (_, _) => 'Could not load this account.',
    );
    Widget action(
      String tooltip,
      IconData icon,
      VoidCallback onTap, {
      Color? color,
    }) => IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon),
      color: color,
      constraints: const BoxConstraints(
        minWidth: minTouchTarget,
        minHeight: minTouchTarget,
      ),
    );
    return HoverCard(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Medallion(
                size: 54,
                letter: student.username.isEmpty
                    ? '?'
                    : student.username[0].toUpperCase(),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.username,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.lavender,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              action(
                'View ${student.username}',
                Icons.visibility_outlined,
                () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => StudentProfileScreen(student: student),
                  ),
                ),
              ),
              action(
                'Move ${student.username} to another course',
                Icons.drive_file_move_outlined,
                () => _move(context, ref),
              ),
              action(
                'Delete ${student.username}',
                Icons.delete_outline,
                () => _delete(context, ref),
                color: AppColors.error,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

final _studentAcquisitionHistoryProvider = FutureProvider.autoDispose
    .family<List<CardAcquisitionRecord>, String>(
  (ref, username) => LocalCardAcquisitionRepository(username: username).loadAll(),
);

/// Coins, cartas, compras de sobres y códigos canjeados de un estudiante (CU-14).
class _StudentDetailsDialog extends ConsumerWidget {
  const _StudentDetailsDialog({required this.student});

  final StudentAccount student;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final overview = ref.watch(studentOverviewProvider(student.username));
    final history = ref.watch(_studentAcquisitionHistoryProvider(student.username));
    final catalog = ref.watch(catalogProvider).value;

    String dateText(DateTime d) {
      String two(int v) => v.toString().padLeft(2, '0');
      return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
    }

    return AlertDialog(
      title: DialogTitle(icon: Icons.person, text: student.username),
      content: SizedBox(
        width: 440,
        child: overview.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const Text('Could not load this account.'),
          data: (o) {
            final records = history.value ?? const <CardAcquisitionRecord>[];
            final coinsSpent = records.fold<int>(0, (s, r) => s + r.coinsSpent);
            final codes = records.where((r) => r.source == AcquisitionSource.code).toList();
            final packs = records.where((r) => r.source == AcquisitionSource.pack).toList();
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _DetailRow(Icons.monetization_on_outlined, 'Coins', '${o.coins}'),
                  const SizedBox(height: AppSpacing.sm),
                  _DetailRow(Icons.shopping_bag_outlined, 'Coins spent', '$coinsSpent'),
                  const SizedBox(height: AppSpacing.sm),
                  _DetailRow(Icons.style_outlined, 'Cards', '${o.totalCards}'),
                  const SizedBox(height: AppSpacing.sm),
                  _DetailRow(
                    Icons.collections_bookmark_outlined,
                    'Different cards',
                    '${o.distinctCards}',
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Redeemed codes (${codes.length})',
                    style: theme.textTheme.titleSmall?.copyWith(color: AppColors.orange),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (codes.isEmpty)
                    Text(
                      'No codes redeemed yet.',
                      style: theme.textTheme.bodySmall?.copyWith(color: AppColors.lavender),
                    )
                  else
                    for (final r in codes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: Text(
                          '• ${r.code ?? "Code"} · ${dateText(r.obtainedAt)}'
                          '${r.coinsGained > 0 ? " · +${r.coinsGained} coins" : ""}'
                          '${r.cardIds.isNotEmpty ? " · ${r.cardIds.map((id) => catalog?.byId(id)?.card.name ?? id).join(", ")}" : ""}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Purchased packs (${packs.length})',
                    style: theme.textTheme.titleSmall?.copyWith(color: AppColors.lavender),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (packs.isEmpty)
                    Text(
                      'No packs purchased yet.',
                      style: theme.textTheme.bodySmall?.copyWith(color: AppColors.lavender),
                    )
                  else
                    for (final r in packs)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: Text(
                          '• ${dateText(r.obtainedAt)} · -${r.coinsSpent} coins · '
                          '${r.cardIds.map((id) => catalog?.byId(id)?.card.name ?? id).join(", ")}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Read from this tablet.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.lavender,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
      actions: [
        PanelButton(
          onPressed: () => Navigator.of(context).pop(),
          label: 'Close',
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.icon, this.label, this.value);

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, color: AppColors.lavender, size: 20),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
        Text(value, style: theme.textTheme.titleSmall),
      ],
    );
  }
}

/// Elige otro curso para el estudiante (CU-14).
class _MoveStudentDialog extends ConsumerStatefulWidget {
  const _MoveStudentDialog({required this.student, required this.from});

  final StudentAccount student;
  final Course from;

  @override
  ConsumerState<_MoveStudentDialog> createState() => _MoveStudentDialogState();
}

class _MoveStudentDialogState extends ConsumerState<_MoveStudentDialog> {
  String? _targetId;
  bool _submitting = false;
  String? _error;

  Future<void> _submit(List<Course> others) async {
    final target = others.firstWhere(
      (course) => course.id == _targetId,
      orElse: () => others.first,
    );
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref
          .read(rosterRepositoryProvider)
          .moveStudent(widget.student.username, target.id);
      if (!mounted) return;
      Navigator.of(context).pop(target);
    } on RosterException catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = explainRosterError(error.code);
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = rosterUnexpectedError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final courses = ref.watch(coursesProvider).value ?? const <Course>[];
    final others = [
      for (final course in courses)
        if (course.id != widget.from.id) course,
    ];
    final selected = _targetId ?? (others.isEmpty ? null : others.first.id);
    return AlertDialog(
      title: DialogTitle(
        icon: Icons.drive_file_move_outlined,
        text: 'Move ${widget.student.username}',
      ),
      content: SizedBox(
        width: 360,
        child: others.isEmpty
            ? Text(
                'There is no other course yet. Create one first.',
                style: theme.textTheme.bodyLarge,
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Move from ${widget.from.name} to:',
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  FilterDropdown<String>(
                    value: selected!,
                    hint: 'Course',
                    items: [
                      for (final course in others)
                        DropdownMenuItem(
                          value: course.id,
                          child: Text('${course.name} (${course.year})'),
                        ),
                    ],
                    onChanged: _submitting
                        ? (_) {}
                        : (value) => setState(() => _targetId = value),
                  ),
                  if (_error case final error?) ...[
                    const SizedBox(height: AppSpacing.md),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        error,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        if (others.isNotEmpty)
          PanelButton(
            onPressed: _submitting ? null : () => _submit(others),
            label: 'Move student',
          ),
      ],
    );
  }
}

/// Confirma el borrado de un estudiante (CU-14).
class _DeleteStudentDialog extends ConsumerStatefulWidget {
  const _DeleteStudentDialog({required this.student});

  final StudentAccount student;

  @override
  ConsumerState<_DeleteStudentDialog> createState() =>
      _DeleteStudentDialogState();
}

class _DeleteStudentDialogState extends ConsumerState<_DeleteStudentDialog> {
  bool _submitting = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref
          .read(rosterRepositoryProvider)
          .deleteStudent(widget.student.username);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on RosterException catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = explainRosterError(error.code);
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = rosterUnexpectedError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: DialogTitle(
        icon: Icons.delete_outline,
        text: 'Delete ${widget.student.username}?',
      ),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Their account, coins, cards and match history on this tablet '
              'will be removed. This cannot be undone.',
              style: theme.textTheme.bodyLarge,
            ),
            if (_error case final error?) ...[
              const SizedBox(height: AppSpacing.md),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.error,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.error,
            foregroundColor: AppColors.textPrimary,
          ),
          child: const Text('Delete student'),
        ),
      ],
    );
  }
}

/// Decoración de los campos del panel.
///
/// Las ayudas, los errores y la etiqueta flotante se fijan a bodyMedium
/// (14 sp) porque los estilos por defecto son bodySmall (~12 sp) y RNF-10
/// pide 14 pt como mínimo (CR-01).
InputDecoration _fieldDecoration(
  ThemeData theme, {
  required String labelText,
  String? helperText,
}) => InputDecoration(
  labelText: labelText,
  helperText: helperText,
  helperStyle: theme.textTheme.bodyMedium,
  errorStyle: theme.textTheme.bodyMedium?.copyWith(
    color: theme.colorScheme.error,
  ),
  floatingLabelStyle: theme.textTheme.bodyMedium?.copyWith(
    color: theme.colorScheme.primary,
  ),
);

/// Formulario de curso nuevo: nombre y año (API-23).
class _CourseFormDialog extends ConsumerStatefulWidget {
  const _CourseFormDialog();

  @override
  ConsumerState<_CourseFormDialog> createState() => _CourseFormDialogState();
}

class _CourseFormDialogState extends ConsumerState<_CourseFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _yearController = TextEditingController(text: '${DateTime.now().year}');
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _yearController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final course = await ref
          .read(rosterRepositoryProvider)
          .createCourse(
            _nameController.text,
            int.parse(_yearController.text.trim()),
          );
      if (!mounted) return;
      Navigator.of(context).pop(course);
    } on RosterException catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = explainRosterError(error.code);
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = rosterUnexpectedError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const DialogTitle(
        icon: Icons.add_circle_outline,
        text: 'New course',
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const ValueKey('course-name-field'),
                controller: _nameController,
                autofocus: true,
                enabled: !_submitting,
                textInputAction: TextInputAction.next,
                decoration: _fieldDecoration(theme, labelText: 'Course name'),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'Enter a course name.'
                    : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const ValueKey('course-year-field'),
                controller: _yearController,
                enabled: !_submitting,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: _fieldDecoration(theme, labelText: 'Year'),
                validator: (value) {
                  final year = int.tryParse((value ?? '').trim());
                  if (year == null || year <= 0) {
                    return 'Enter the year, for example 2026.';
                  }
                  return null;
                },
              ),
              if (_error case final error?) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        PanelButton(
          onPressed: _submitting ? null : _submit,
          label: 'Create course',
        ),
      ],
    );
  }
}

/// Formulario de estudiante nuevo: solo el nombre de usuario (API-25).
class _StudentFormDialog extends ConsumerStatefulWidget {
  const _StudentFormDialog({required this.courseId});

  final String courseId;

  @override
  ConsumerState<_StudentFormDialog> createState() => _StudentFormDialogState();
}

class _StudentFormDialogState extends ConsumerState<_StudentFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final student = await ref
          .read(rosterRepositoryProvider)
          .createStudent(_usernameController.text, widget.courseId);
      if (!mounted) return;
      Navigator.of(context).pop(student);
    } on RosterException catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = explainRosterError(error.code);
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = rosterUnexpectedError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const DialogTitle(
        icon: Icons.person_add_alt_1,
        text: 'Add student',
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const ValueKey('student-username-field'),
                controller: _usernameController,
                autofocus: true,
                enabled: !_submitting,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: _fieldDecoration(
                  theme,
                  labelText: 'Username',
                  helperText: 'Saved in lowercase, without surrounding spaces.',
                ),
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? 'Enter a username.' : null,
              ),
              if (_error case final error?) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        PanelButton(
          onPressed: _submitting ? null : _submit,
          label: 'Create student',
        ),
      ],
    );
  }
}

/// Indicador de carga accesible para las listas.
class _Loading extends StatelessWidget {
  const _Loading(this.label);

  final String label;

  @override
  Widget build(BuildContext context) =>
      Center(child: CircularProgressIndicator(semanticsLabel: label));
}

/// Mensaje de error de carga con la opción de reintentar.
class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: const Text('Try again'),
          ),
        ],
      ),
    ),
  );
}
