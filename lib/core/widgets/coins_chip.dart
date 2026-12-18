import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_theme.dart';

/// Píldora con el saldo de monedas del estudiante; `…` mientras carga.
class CoinsChip extends StatelessWidget {
  /// Crea la píldora con el saldo [coins].
  const CoinsChip({super.key, required this.coins});

  /// Saldo, o `null` si todavía no se sabe.
  final int? coins;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${coins ?? 'Loading'} coins',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: minTouchTarget),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        decoration: BoxDecoration(
          color: AppColors.panel,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: AppColors.panelBorder, width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.monetization_on, color: AppColors.orange),
            const SizedBox(width: 6),
            Text(
              '${coins ?? '…'}',
              style: Theme.of(
                context,
              ).textTheme.labelLarge?.copyWith(color: AppColors.orange),
            ),
          ],
        ),
      ),
    );
  }
}
