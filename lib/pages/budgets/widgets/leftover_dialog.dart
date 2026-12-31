import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/finance/input_rules.dart';
import '../../../core/utils/date_helpers.dart';
import '../../../models/account.dart';
import '../../../providers/accounts_provider.dart';
import '../../../providers/budget_leftover.dart';
import '../../../providers/transactions_provider.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common/glass_sheet.dart';
import '../../../widgets/common/segment_track.dart';
import '../../../widgets/common/toast_notification.dart';
import 'allocation_meter.dart' show planAmount;

String _monthName(String month) => DateHelpers.formatMonthYear(DateHelpers.parseMonthString(month)).split(' ').first;

/// Asks what to do with the [minor] left in [month]'s budget. Yes opens the transfer.
Future<void> askAboutLeftover(BuildContext context, {required String month, required int minor}) async {
  await BudgetLeftover.markAsked(month, DateTime.now());
  if (!context.mounted) return;
  final text = Theme.of(context).textTheme;
  final palette = AppPalette.of(context);
  final send = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      icon: Icon(Icons.savings_outlined, color: palette.gold, size: 32),
      title: Text('Money left in your ${_monthName(month)} budget', textAlign: TextAlign.center),
      content: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(planAmount(minor), style: text.displaySmall?.copyWith(color: palette.income)),
          ),
          const SizedBox(height: 12),
          const Text(
            'Do you want to send it to your emergency fund, savings or investment account?',
            textAlign: TextAlign.center,
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('No')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Not now')),
        ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Yes')),
      ],
    ),
  );
  if (send == false) await BudgetLeftover.markAnswered(month);
  if (send != true || !context.mounted) return;
  await showGlassSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => LeftoverTransferSheet(month: month, leftMinor: minor),
  );
}

/// Records a transfer of all or part of the money left over.
class LeftoverTransferSheet extends ConsumerStatefulWidget {
  final String month;
  final int leftMinor;
  const LeftoverTransferSheet({super.key, required this.month, required this.leftMinor});

  @override
  ConsumerState<LeftoverTransferSheet> createState() => _LeftoverTransferSheetState();
}

class _LeftoverTransferSheetState extends ConsumerState<LeftoverTransferSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  bool _all = true;
  int? _fromId;
  int? _toId;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  /// Null while the typed amount is not a valid one.
  int? get _minor => _all ? widget.leftMinor : InputRules.minorUnits(_amount.text);

  String? _amountError(String? value) {
    final error = InputRules.amountError(value);
    if (error != null) return error;
    return InputRules.minorUnits(value)! > widget.leftMinor
        ? 'Only ${planAmount(widget.leftMinor)} is left over'
        : null;
  }

  Future<void> _send(Account from, Account to) async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final minor = _minor!;
    setState(() => _saving = true);
    final saved = await ref.read(transactionsProvider.notifier).addTransaction(
          accountId: from.id!,
          categoryId: 0, // a transfer gets the Transfer category
          title: 'Left over from ${_monthName(widget.month)} budget',
          amount: minor / 100,
          type: 'transfer',
          date: DateTime.now(),
          recurrence: 'none',
          isPrivate: false,
          transferToAccountId: to.id,
        );
    if (saved) await BudgetLeftover.markAnswered(widget.month);
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) {
      ToastNotification.show(context, '${planAmount(minor)} moved to ${to.name}.');
      Navigator.pop(context);
    } else {
      ToastNotification.show(
          context, ref.read(transactionsProvider).errorMessage ?? 'The transfer could not be saved.',
          isError: true);
    }
  }

  Widget _picker(String label, IconData icon, List<Account> accounts, Account? selected,
          ValueChanged<int?> onChanged, {String? Function(int?)? validator}) =>
      DropdownButtonFormField<int>(
        key: ValueKey('$label ${selected?.id}'),
        value: selected?.id,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon), errorMaxLines: 3),
        style: Theme.of(context).textTheme.dropdown,
        items: [
          for (final a in accounts)
            DropdownMenuItem(
              value: a.id,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('${a.name} (${planAmount(a.balanceMinorUnits)})'),
              ),
            ),
        ],
        onChanged: _saving ? null : onChanged,
        validator: validator,
      );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final palette = AppPalette.of(context);
    final active = ref.watch(accountsProvider).orderedActiveAccounts;
    final sources = BudgetLeftover.destinations(active);
    final from = sources.where((a) => a.id == _fromId).firstOrNull ?? BudgetLeftover.suggestedSource(active);
    final targets = [for (final a in sources) if (a.id != from?.id) a];
    final to = targets.where((a) => a.id == _toId).firstOrNull ?? targets.firstOrNull;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Move what is left over', style: text.titleLarge),
            const SizedBox(height: 4),
            Text('${planAmount(widget.leftMinor)} left in your ${_monthName(widget.month)} budget',
                style: text.bodyMedium?.copyWith(color: palette.muted)),
            const SizedBox(height: 16),
            if (from == null || to == null) ...[
              const Text('You need a second account to move money to, such as an emergency fund, savings or '
                  'investment account. Add one in Accounts; this question comes back tomorrow.'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  final router = GoRouter.of(context);
                  Navigator.pop(context);
                  router.go('/accounts');
                },
                child: const Text('Open Accounts'),
              ),
            ] else ...[
              SegmentTrack([
                (label: 'Full amount', selected: _all, onTap: () => setState(() => _all = true), color: null),
                (label: 'Other amount', selected: !_all, onTap: () => setState(() => _all = false), color: null),
              ]),
              const SizedBox(height: 16),
              if (_all)
                Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(planAmount(widget.leftMinor), style: text.displaySmall),
                  ),
                )
              else
                TextFormField(
                  controller: _amount,
                  enabled: !_saving,
                  autofocus: true,
                  style: text.titleLarge?.copyWith(color: palette.ink),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      labelText: 'Amount', prefixIcon: Icon(Icons.payments_outlined), errorMaxLines: 3),
                  validator: _amountError,
                ),
              const SizedBox(height: 16),
              _picker('From', Icons.account_balance_wallet_outlined, sources, from,
                  (id) => setState(() => _fromId = id),
                  validator: (_) => _minor == null || from.canCover(_minor!)
                      ? null
                      : '${from.name} has only ${planAmount(from.balanceMinorUnits)}. '
                          'Choose another account or a smaller amount.'),
              const SizedBox(height: 16),
              _picker('To', Icons.savings_outlined, targets, to, (id) => setState(() => _toId = id)),
              const SizedBox(height: 16),
              Text('This records the transfer here. Move the real money in your bank app.',
                  style: text.bodySmall?.copyWith(color: palette.muted)),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _saving ? null : () => _send(from, to),
                child: Text(_saving ? 'Saving...' : 'Move money'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
