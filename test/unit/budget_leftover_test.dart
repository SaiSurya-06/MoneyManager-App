import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/models/account.dart';
import 'package:money_manager/providers/budget_leftover.dart';
import 'package:money_manager/providers/budgets_provider.dart';
import 'package:money_manager/providers/monthly_budget_summary_provider.dart';
import 'package:money_manager/providers/planning_state_provider.dart';
import 'package:money_manager/providers/transactions_provider.dart';

import 'real_ledger_support.dart';

/// The month-end question about unspent budget money.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('asks from 7 pm on the last day until the 7th of the next month', () {
    String? at(int month, int day, [int hour = 12]) =>
        BudgetLeftover.monthToAsk(DateTime(2027, month, day, hour));
    expect(at(1, 31, 18), isNull);
    expect(at(1, 31, 19), '2027-01');
    expect(at(2, 28, 19), '2027-02', reason: 'a short month');
    expect(at(2, 7, 23), '2027-01');
    expect(at(2, 8), isNull);
    expect(at(1, 1, 0), '2026-12', reason: 'over the year end');
  });

  group('on the shipped ledger', () {
    late RealLedger ledger;
    late int bank, food;
    final now = DateTime(2026, 4, 2, 9);

    setUp(() async {
      FlutterSecureStorage.setMockInitialValues({});
      ledger = await RealLedger.open();
      bank = await ledger.account('Bank');
      food = await ledger.expenseCategory();
    });
    tearDown(() => ledger.dispose());

    Future<void> plan() => ledger.db.insert('planning_meta', {
          'month': '2026-03', 'estimated_income': 20000.0, 'estimated_income_minor': 2000000,
          'strategy': 'envelope', 'needs_pct': 45.0, 'wants_pct': 25.0, 'savings_pct': 15.0,
          'investments_pct': 10.0, 'emergency_pct': 5.0, 'is_completed': 1, 'updated_at': '2026-03-01',
        });

    test('the amount is the Money Map figure of that month, and a transfer does not change it', () async {
      await plan();
      final savings = await ledger.account('Savings', type: 'Savings');
      await ledger.entry(bank, food, 'expense', 1280050, date: '2026-03-31');
      await ledger.entry(bank, food, 'expense', 90000, date: '2026-04-01'); // the next month
      await ledger.entry(bank, food, 'transfer', 50000, to: savings, date: '2026-03-31');
      final left = await BudgetLeftover.minorFor('2026-03');
      expect(left, 1400000 - 1280050);

      final container = ProviderContainer(
          overrides: [budgetsClockProvider.overrideWithValue(() => DateTime(2026, 3, 31, 20))]);
      container.read(monthlyBudgetSummaryProvider(null));
      await container.read(transactionsProvider.notifier).loadTransactions();
      await container.read(budgetsProvider.notifier).loadBudgetsForCurrentMonth();
      await container.read(planningStateProvider.notifier).loadPlanningMeta();
      expect(container.read(monthlyBudgetSummaryProvider(null)).remainingMinor, left);
      await Future<void>.delayed(const Duration(milliseconds: 100)); // loads still in flight
      container.dispose();
    });

    test('nothing is asked without a budget or when it is all spent', () async {
      expect(await BudgetLeftover.due(now), isNull);
      await plan();
      await ledger.entry(bank, food, 'expense', 1400000, date: '2026-03-10');
      expect(await BudgetLeftover.due(now), isNull);
    });

    test('Not now asks again the next day; an answer ends it for that month', () async {
      await plan();
      expect(await BudgetLeftover.due(now), (month: '2026-03', minor: 1400000));
      await BudgetLeftover.markAsked('2026-03', now);
      expect(await BudgetLeftover.due(now.add(const Duration(hours: 5))), isNull);
      final tomorrow = now.add(const Duration(days: 1));
      expect(await BudgetLeftover.due(tomorrow), isNotNull);
      await BudgetLeftover.markAnswered('2026-03');
      expect(await BudgetLeftover.due(tomorrow), isNull);
    });
  });

  test('the emergency fund comes first and a card never; the money comes from the fullest everyday account', () {
    Account account(int id, String name, String type, double balance) => Account(
        id: id, name: name, type: type, balance: balance, icon: 'x', color: '#000000',
        isShared: false, createdAt: DateTime(2026));
    final all = [
      account(1, 'Wallet', 'Cash', 500),
      account(2, 'Card', 'Credit Card', 0),
      account(3, 'Stocks', 'Investment', 90000),
      account(4, 'HDFC', 'Bank', 20000),
      account(5, 'Deposit', 'Savings', 70000),
      account(6, 'My Emergency Fund', 'Bank', 80000),
    ];
    expect(BudgetLeftover.destinations(all).map((a) => a.id), [6, 5, 3, 1, 4]);
    expect(BudgetLeftover.suggestedSource(all)?.id, 4);
    expect(BudgetLeftover.suggestedSource([all[1]]), isNull);
  });
}
