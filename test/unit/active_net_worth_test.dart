import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/models/account.dart';
import 'package:money_manager/providers/accounts_provider.dart';

class _AccountsFixture extends AccountsNotifier {
  @override
  Future<void> loadAccounts() async {}

  void replace(List<Account> accounts) {
    state = AccountsState(accounts: accounts);
  }
}

Account _account(double balance,
    {String type = 'Bank', bool archived = false}) {
  return Account(
    name: type,
    type: type,
    balance: balance,
    icon: '',
    color: '',
    isShared: false,
    createdAt: DateTime(2026),
    isArchived: archived,
    limitAmount: type == 'Credit Card' ? 1000 : null,
  );
}

void main() {
  test('active net worth reacts to signed balances and archive changes', () {
    final fixture = _AccountsFixture();
    final container = ProviderContainer(overrides: [
      accountsProvider.overrideWith((ref) => fixture),
    ]);
    addTearDown(container.dispose);

    expect(container.read(activeNetWorthMinorProvider), 0);
    final asset = _account(100.01);
    final liability = _account(-10, type: 'Loan');
    final card = _account(-25, type: 'Credit Card');
    final archived = _account(-7.77, type: 'Credit Card', archived: true);
    fixture.replace([asset, liability, card, archived]);
    expect(container.read(activeNetWorthMinorProvider), 6501);

    fixture
        .replace([asset.copyWith(isArchived: true), liability, card, archived]);
    expect(container.read(activeNetWorthMinorProvider), -3500);

    fixture.replace([asset, liability, card.copyWith(balance: 5.03), archived]);
    expect(container.read(activeNetWorthMinorProvider), 9504);
    expect(asset.balanceMinorUnits, 10001);
    expect(card.balanceMinorUnits, -2500);
  });
}
