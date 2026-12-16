import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_theme.dart';

/// Chip pequeño con el nombre de quien tiene la sesión y "Sign out".
class AccountChip extends StatelessWidget {
  /// Crea el chip con el [username] y lo que hace "Sign out".
  const AccountChip({
    super.key,
    required this.username,
    required this.onSignOut,
  });

  /// Nombre que se muestra.
  final String username;

  /// Se tocó "Sign out".
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: minTouchTarget),
      padding: const EdgeInsets.only(left: 14, right: 4),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.panelBorder, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.account_circle_outlined,
            color: AppColors.lavender,
            size: 20,
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: Text(
              username,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          const SizedBox(width: 4),
          TextButton(
            onPressed: onSignOut,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.lavender,
              shape: const StadiumBorder(),
            ),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
  }
}
