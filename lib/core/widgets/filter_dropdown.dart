import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_theme.dart';

/// Lista desplegable de un filtro, con el mismo fondo, borde y radio que los
/// campos de texto.
class FilterDropdown<T> extends StatelessWidget {
  /// Crea la lista con el valor elegido [value], un [hint] y sus [items].
  const FilterDropdown({
    super.key,
    required this.value,
    required this.hint,
    required this.items,
    required this.onChanged,
  });

  /// Valor elegido.
  final T value;

  /// Texto cuando no hay valor.
  final String hint;

  /// Opciones.
  final List<DropdownMenuItem<T>> items;

  /// Se eligió una opción.
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: minTouchTarget),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.input,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: AppColors.panelBorder),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          hint: Text(hint),
          style: Theme.of(context).textTheme.bodyLarge,
          items: items,
          onChanged: onChanged,
          dropdownColor: AppColors.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
          focusColor: Colors.transparent,
        ),
      ),
    );
  }
}
