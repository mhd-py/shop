import 'package:flutter_test/flutter_test.dart';
import 'package:shop/features/billing/open_bills.dart';

void main() {
  test('allows at most 4 open bills', () {
    final open = OpenBills();
    for (var i = 0; i < 6; i++) {
      open.add();
    }
    expect(open.bills.map((b) => b.number), [1, 2, 3, 4]);
    expect(open.canAdd, isFalse);
  });

  test('closing keeps the others and reuses the free number', () {
    final open = OpenBills()
      ..add()
      ..add();
    final third = open.current;
    open.close(open.bills[1]);
    expect(open.current, third);
    open.add();
    expect(open.current.number, 2);
  });

  test('closing the only bill gives a fresh one', () {
    final open = OpenBills();
    final first = open.current;
    open.close(first);
    expect(open.bills.length, 1);
    expect(open.current, isNot(first));
  });
}
