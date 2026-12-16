import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';

/// Pantalla o zona vacía: un ícono, lo que pasa y qué hacer.
class EmptyState extends StatelessWidget {
  /// Crea el estado vacío con un [title] y una [hint] de qué hacer.
  const EmptyState({
    super.key,
    required this.title,
    required this.hint,
    this.icon = Icons.search_off,
  });

  /// Qué pasa.
  final String title;

  /// Qué hacer.
  final String hint;

  /// Ícono sobre el texto.
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: AppColors.lavender),
          const SizedBox(height: AppSpacing.md),
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            hint,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.lavender,
            ),
          ),
        ],
      ),
    );
  }
}
