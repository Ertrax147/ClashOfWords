import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/course.dart';
import '../domain/roster_repository.dart';
import '../domain/student_account.dart';
import '../roster_providers.dart';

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
      builder: (_) => const _CourseFormDialog(),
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
    final theme = Theme.of(context);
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
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
              child: Row(
                children: [
                  Semantics(
                    header: true,
                    child: Text('Courses', style: theme.textTheme.titleMedium),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: _createCourse,
                    icon: const Icon(Icons.add),
                    label: const Text('New course'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: courses.isEmpty
                  ? const _Message('No courses yet. Create the first one.')
                  : Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                            children: [
                              for (final course in courses)
                                _CourseTile(
                                  course: course,
                                  selected: course.id == selected?.id,
                                  onTap: () => setState(
                                    () => _selectedCourseId = course.id,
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
    child: ListTile(
      onTap: onTap,
      selected: selected,
      leading: const Icon(Icons.school_outlined),
      title: Text(
        course.name,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        'Year ${course.year}',
        style: const TextStyle(fontSize: 14),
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
      builder: (_) => _StudentFormDialog(courseId: course.id),
    );
    if (student == null || !context.mounted) return;
    ref.invalidate(studentsProvider(course.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final students = ref.watch(studentsProvider(course.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(course.name, style: theme.textTheme.titleMedium),
                ),
              ),
              FilledButton.icon(
                onPressed: () => _addStudent(context, ref),
                icon: const Icon(Icons.person_add_alt_1_outlined),
                label: const Text('Add student'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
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
                ? const _Message('No students yet.')
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    itemCount: students.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, index) =>
                        _StudentTile(student: students[index]),
                  ),
          ),
        ),
      ],
    );
  }
}

/// Un estudiante del curso.
///
/// No muestra los coins a propósito (CR-02): el roster local guarda los 100
/// coins de alta de API-25, no el saldo real de `profile_<username>` que la
/// tienda ajusta. Enseñar ese valor congelado sería un dato viejo.
class _StudentTile extends StatelessWidget {
  const _StudentTile({required this.student});

  final StudentAccount student;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const CircleAvatar(child: Icon(Icons.person_outline)),
      title: Text(
        student.username,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
  );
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
  border: const OutlineInputBorder(),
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
      title: const Text('New course'),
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
        FilledButton(
          onPressed: _submitting ? null : _submit,
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Create course'),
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
      title: const Text('Add student'),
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
        FilledButton(
          onPressed: _submitting ? null : _submit,
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Create student'),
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

/// Mensaje para las listas vacías.
class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 18),
      ),
    ),
  );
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
            style: const TextStyle(fontSize: 18),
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
