import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../presentation/widgets/game_ui.dart';
import '../../presentation/widgets/teacher_widgets.dart';
import '../codes_providers.dart';
import '../redemption_counts_provider.dart';
import '../domain/reward_code.dart';
import '../domain/reward_code_repository.dart';
import '../domain/reward_spec.dart';

/// Códigos de recompensa que el profesor entrega a sus estudiantes (RF-07,
/// CU-15).
///
/// Se muestra dentro del panel del profesor, en la sección "Reward codes".
/// Lista los códigos generados y ofrece el formulario para crear uno nuevo
/// con coins o un sobre, indicando cuántas cuentas pueden canjearlo.
class RewardCodesScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla.
  const RewardCodesScreen({super.key});

  @override
  ConsumerState<RewardCodesScreen> createState() => _RewardCodesScreenState();
}

class _RewardCodesScreenState extends ConsumerState<RewardCodesScreen> {
  Future<void> _createCode() async {
    final created = await showDialog<RewardCode>(
      context: context,
      builder: (_) => const PopIn(child: _RewardCodeFormDialog()),
    );
    if (created == null || !mounted) return;
    ref.invalidate(rewardCodesProvider);
    ref.invalidate(rewardRedemptionCountsProvider);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Code ${created.code} created.')));
  }

  @override
  Widget build(BuildContext context) {
    final codes = ref.watch(rewardCodesProvider);
    final counts = ref.watch(rewardRedemptionCountsProvider).value ?? const {};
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
              icon: Icons.card_giftcard,
              title: 'Reward codes',
              subtitle: 'Coins and packs for your students',
              actions: [
                if (!(codes.value?.isEmpty ?? false))
                  PanelButton(
                    onPressed: _createCode,
                    icon: Icons.add,
                    label: 'New code',
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: codes.when(
            loading: () => const _Loading('Loading reward codes'),
            error: (_, _) => _ErrorState(
              message: 'Could not load the reward codes.',
              onRetry: () => ref.invalidate(rewardCodesProvider),
            ),
            data: (codes) => codes.isEmpty
                ? EmptyIllustration(
                    icon: Icons.card_giftcard,
                    title: 'No reward codes yet. Create the first one.',
                    hint: 'Codes give your students coins or card packs.',
                    action: PanelButton(
                      onPressed: _createCode,
                      icon: Icons.add,
                      label: 'New code',
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      0,
                      AppSpacing.xl,
                      AppSpacing.lg,
                    ),
                    itemCount: codes.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (_, index) => Entrance(
                      index: index,
                      child: _RewardCodeTile(
                        code: codes[index],
                        redeemed: counts[codes[index].code] ?? 0,
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// Un código generado, con su recompensa y el número de cuentas que pueden
/// canjearlo.
class _RewardCodeTile extends StatelessWidget {
  const _RewardCodeTile({required this.code, required this.redeemed});

  final RewardCode code;

  /// Veces que ya se canjeó.
  final int redeemed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = code.spec;
    final reward = switch (spec.kind) {
      RewardKind.coins => '${spec.amount} coins',
      RewardKind.envelope =>
        spec.amount == 1 ? '1 pack' : '${spec.amount} packs',
    };
    final accounts = spec.maxRedemptions == 1
        ? '1 account can redeem it'
        : '${spec.maxRedemptions} accounts can redeem it';
    final isCoins = spec.kind == RewardKind.coins;
    final accent = isCoins ? AppColors.primaryStart : AppColors.magenta;
    final fraction = spec.maxRedemptions == 0
        ? 0.0
        : redeemed / spec.maxRedemptions;
    final done = redeemed >= spec.maxRedemptions && spec.maxRedemptions > 0;
    return TicketCard(
      accent: accent,
      stub: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ShaderMask(
            shaderCallback: (rect) => LinearGradient(
              colors: isCoins
                  ? const [AppColors.primaryStart, AppColors.primaryEnd]
                  : const [Color(0xFFE9D5FF), AppColors.magenta],
            ).createShader(rect),
            blendMode: BlendMode.srcIn,
            child: ExcludeSemantics(
              child: Text(
                '${spec.amount}',
                style: theme.textTheme.displaySmall?.copyWith(
                  color: Colors.white,
                  height: 1,
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          ExcludeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isCoins
                      ? Icons.monetization_on_outlined
                      : Icons.inventory_2_outlined,
                  size: 16,
                  color: gold,
                ),
                const SizedBox(width: 4),
                Text(
                  isCoins ? 'COINS' : (spec.amount == 1 ? 'PACK' : 'PACKS'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: gold,
                    letterSpacing: 2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  code.code,
                  style: theme.textTheme.titleLarge?.copyWith(
                    letterSpacing: 2.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$reward · $accounts',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.lavender,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          SizedBox(
            width: 190,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Redeemed $redeemed of ${spec.maxRedemptions}',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: done ? AppColors.success : AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                MeterBar(
                  fraction: fraction,
                  colors: [accent.withValues(alpha: 0.7), accent],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Decoración de los campos del panel.
///
/// Las ayudas, los errores y la etiqueta flotante se fijan a bodyMedium
/// (14 sp) porque los estilos por defecto son más chicos y RNF-10 pide 14 pt
/// como mínimo.
InputDecoration _fieldDecoration(
  ThemeData theme, {
  required String labelText,
  String? helperText,
}) => InputDecoration(
  labelText: labelText,
  helperText: helperText,
  helperMaxLines: 2,
  helperStyle: theme.textTheme.bodyMedium,
  errorStyle: theme.textTheme.bodyMedium?.copyWith(
    color: theme.colorScheme.error,
  ),
  floatingLabelStyle: theme.textTheme.bodyMedium?.copyWith(
    color: theme.colorScheme.primary,
  ),
);

/// Formulario de código nuevo: tipo de recompensa, cantidad de coins y
/// número de cuentas que pueden canjearlo (CU-15).
class _RewardCodeFormDialog extends ConsumerStatefulWidget {
  const _RewardCodeFormDialog();

  @override
  ConsumerState<_RewardCodeFormDialog> createState() =>
      _RewardCodeFormDialogState();
}

class _RewardCodeFormDialogState extends ConsumerState<_RewardCodeFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController(text: '100');
  final _accountsController = TextEditingController(text: '1');
  RewardKind _kind = RewardKind.coins;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _amountController.dispose();
    _accountsController.dispose();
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
      final created = await ref
          .read(rewardCodeRepositoryProvider)
          .create(
            RewardSpec(
              kind: _kind,
              // Un sobre no lleva cantidad en CU-15: se entrega uno.
              amount: _kind == RewardKind.coins
                  ? int.parse(_amountController.text.trim())
                  : 1,
              maxRedemptions: int.parse(_accountsController.text.trim()),
            ),
          );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } on RewardCodeException catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = explainRewardCodeError(error.code);
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = rewardCodeUnexpectedError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const DialogTitle(
        icon: Icons.card_giftcard,
        text: 'New reward code',
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Reward type', style: theme.textTheme.bodyMedium),
                const SizedBox(height: 8),
                SegmentedButton<RewardKind>(
                  key: const ValueKey('reward-kind-field'),
                  segments: const [
                    ButtonSegment(
                      value: RewardKind.coins,
                      label: Text('Coins'),
                      icon: Icon(Icons.monetization_on_outlined),
                    ),
                    ButtonSegment(
                      value: RewardKind.envelope,
                      label: Text('Pack'),
                      icon: Icon(Icons.inventory_2_outlined),
                    ),
                  ],
                  selected: {_kind},
                  showSelectedIcon: false,
                  onSelectionChanged: _submitting
                      ? null
                      : (selection) => setState(() => _kind = selection.first),
                ),
                if (_kind == RewardKind.coins) ...[
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const ValueKey('reward-amount-field'),
                    controller: _amountController,
                    enabled: !_submitting,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    textInputAction: TextInputAction.next,
                    decoration: _fieldDecoration(theme, labelText: 'Coins'),
                    validator: (value) {
                      final coins = int.tryParse((value ?? '').trim());
                      if (coins == null || coins <= 0) {
                        return 'Enter a number of coins greater than 0.';
                      }
                      return null;
                    },
                  ),
                ],
                const SizedBox(height: 16),
                TextFormField(
                  key: const ValueKey('reward-accounts-field'),
                  controller: _accountsController,
                  enabled: !_submitting,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: _fieldDecoration(
                    theme,
                    labelText: 'Accounts',
                    helperText: 'Accounts that can redeem this code.',
                  ),
                  validator: (value) {
                    final accounts = int.tryParse((value ?? '').trim());
                    if (accounts == null || accounts <= 0) {
                      return 'Enter at least 1 account.';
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
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        PanelButton(
          onPressed: _submitting ? null : _submit,
          label: 'Create code',
        ),
      ],
    );
  }
}

/// Indicador de carga accesible para la lista.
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
