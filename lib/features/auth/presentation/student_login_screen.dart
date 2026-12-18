import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/layout/screen_size.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../core/widgets/app_panel.dart';
import '../../../core/widgets/gradient_button.dart';
import '../auth_providers.dart';
import '../domain/auth_repository.dart';
import 'role_selector.dart';
import 'teacher_login_form.dart';

/// Login del estudiante: solo con un nombre de usuario, sin datos
/// personales, recordado en la tablet (RF-01, RNF-05).
///
/// Las pestañas "Student / Teacher" cambian el formulario dentro de la misma
/// tarjeta, sin cambiar de pantalla. Los dos formularios quedan montados uno
/// sobre otro: la tarjeta mide lo del más alto y no cambia de tamaño al
/// pasar de una pestaña a otra; solo se funden uno en el otro.
class StudentLoginScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla.
  const StudentLoginScreen({super.key});

  @override
  ConsumerState<StudentLoginScreen> createState() => _StudentLoginScreenState();
}

class _StudentLoginScreenState extends ConsumerState<StudentLoginScreen> {
  final _usernameController = TextEditingController();
  final _usernameFocus = FocusNode();
  final _emailFocus = FocusNode();
  bool _submitting = false;
  String? _error;
  LoginRole _role = LoginRole.student;

  @override
  void dispose() {
    _usernameController.dispose();
    _usernameFocus.dispose();
    _emailFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_usernameController.text.trim().isEmpty) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      // SessionGate reemplaza esta pantalla cuando la sesión queda abierta,
      // así que no hace falta navegar.
      await ref
          .read(sessionProvider.notifier)
          .signInStudent(_usernameController.text);
    } on AuthException catch (e) {
      // Sin esto el botón quedaba deshabilitado para siempre cuando el
      // servidor rechaza el nombre (401 INVALID_CREDENTIALS).
      if (mounted) setState(() => _error = explainStudentAuthError(e.code));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _selectRole(LoginRole role) {
    if (role == _role) return;
    setState(() => _role = role);
    // El formulario que se muestra recibe el foco una vez que deja de estar
    // excluido, en el cuadro siguiente.
    final target = role == LoginRole.student ? _usernameFocus : _emailFocus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) target.requestFocus();
    });
  }

  /// Muestra [form] o lo oculta fundiéndolo, sin quitarlo del árbol para
  /// que siga ocupando su alto. El oculto no recibe toques, foco ni lector
  /// de pantalla.
  Widget _tabBody({required bool visible, required Widget form}) {
    return ExcludeFocus(
      excluding: !visible,
      child: ExcludeSemantics(
        excluding: !visible,
        child: IgnorePointer(
          ignoring: !visible,
          child: AnimatedOpacity(
            duration: AppMotion.of(context, AppMotion.standard),
            curve: AppMotion.curve,
            opacity: visible ? 1 : 0,
            child: form,
          ),
        ),
      ),
    );
  }

  Widget _studentForm() {
    return Column(
      key: const ValueKey('student-form'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Enter the username your teacher gave you.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppColors.lavender),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _usernameController,
          focusNode: _usernameFocus,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          decoration: const InputDecoration(
            labelText: 'Username',
            prefixIcon: Icon(Icons.person_outline),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (_error case final error?) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.error),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        GradientButton(
          onPressed: _submitting ? null : _submit,
          child: const Text('Sign In'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cardBody = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: AppPanel(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Welcome back',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Choose your role to continue',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.lavender,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            RoleSelector(role: _role, onChanged: _selectRole),
            const SizedBox(height: AppSpacing.lg),
            // El Stack mide lo del formulario más alto, así que la tarjeta
            // no cambia de alto al cambiar de pestaña. Si el formulario del
            // profesor cambia (error, código), AnimatedSize suaviza el salto.
            AnimatedSize(
              duration: AppMotion.of(context, AppMotion.standard),
              curve: AppMotion.curve,
              alignment: Alignment.topCenter,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  _tabBody(
                    visible: _role == LoginRole.student,
                    form: _studentForm(),
                  ),
                  _tabBody(
                    visible: _role == LoginRole.teacher,
                    form: TeacherLoginForm(
                      key: const ValueKey('teacher-form'),
                      emailFocusNode: _emailFocus,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    // La tarjeta entra una sola vez: se funde y sube un poco (300 ms).
    final card = TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.of(context, AppMotion.enter),
      curve: AppMotion.enterCurve,
      child: cardBody,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 16),
          child: child,
        ),
      ),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AppBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 720;
              // En un celular el logo y los márgenes se achican para que el
              // formulario quepa sin tanto scroll.
              final phone = context.isPhone;
              return Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(phone ? 12 : 24),
                  child: wide
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: phone ? 200 : 260,
                              child: AppLogo(size: phone ? 72 : 120),
                            ),
                            SizedBox(
                              width: phone ? AppSpacing.lg : AppSpacing.xxl,
                            ),
                            Flexible(child: card),
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const AppLogo(size: 72),
                            const SizedBox(height: 24),
                            card,
                          ],
                        ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
