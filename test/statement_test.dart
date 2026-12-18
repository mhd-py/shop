import 'package:flutter_test/flutter_test.dart';
import 'package:shop/data/database.dart';
import 'package:shop/data/statement_repository.dart';
import 'package:shop/data/tables/ledger_entries.dart';

LedgerEntry _e(int id, LedgerType type, int amount,
        {int? billId, String? note, DateTime? at}) =>
    LedgerEntry(
      id: id,
      customerId: 1,
      type: type,
      amountPaise: amount,
      balanceAfterPaise: 0,
      note: note,
      method: null,
      billId: billId,
      createdAt: at ?? DateTime(2026, 12, 1),
    );

int _sum(List<PendingLine> l) => l.fold(0, (s, x) => s + x.pendingPaise);
final _now = DateTime(2026, 12, 18, 15);
const _nums = {10: '20261201-001', 11: '20261205-001'};

List<PendingLine> _run(int balance, List<LedgerEntry> entries) =>
    computePending(
        balancePaise: balance,
        entries: entries,
        billNumbers: _nums,
        now: _now);

void main() {
  test('no payments: every bill is fully pending', () {
    final l = _run(300, [
      _e(1, LedgerType.credit, 100, billId: 10),
      _e(2, LedgerType.credit, 200, billId: 11),
    ]);
    expect(l.map((x) => x.pendingPaise), [100, 200]);
    expect(l.first.label, 'Bill 20261201-001');
    expect(_sum(l), 300);
  });

  test('partial payment trims the oldest bill', () {
    final l = _run(250, [
      _e(1, LedgerType.credit, 100, billId: 10),
      _e(2, LedgerType.credit, 200, billId: 11),
      _e(3, LedgerType.partialPayment, 50),
    ]);
    expect(l.map((x) => x.pendingPaise), [50, 200]);
    expect(l.first.billAmountPaise, 100);
    expect(_sum(l), 250);
  });

  test('payment clears the oldest bill and part of the next', () {
    final l = _run(150, [
      _e(1, LedgerType.credit, 100, billId: 10),
      _e(2, LedgerType.credit, 200, billId: 11),
      _e(3, LedgerType.partialPayment, 150),
    ]);
    expect(l.length, 1);
    expect(l.single.label, 'Bill 20261205-001');
    expect(l.single.pendingPaise, 150);
  });

  test('cancelled bill disappears', () {
    final l = _run(200, [
      _e(1, LedgerType.credit, 100, billId: 10),
      _e(2, LedgerType.billReturn, 100, billId: 10),
      _e(3, LedgerType.credit, 200, billId: 11),
    ]);
    expect(l.length, 1);
    expect(l.single.label, 'Bill 20261205-001');
    expect(_sum(l), 200);
  });

  test('part return lowers the bill amount', () {
    final l = _run(70, [
      _e(1, LedgerType.credit, 100, billId: 10),
      _e(2, LedgerType.billReturn, 30, billId: 10),
    ]);
    expect(l.single.billAmountPaise, 70);
    expect(l.single.pendingPaise, 70);
  });

  test('manual credit and cleared bill have plain labels', () {
    final l = _run(300, [
      _e(1, LedgerType.credit, 100, note: 'Advance'),
      _e(2, LedgerType.credit, 200, billId: 99),
    ]);
    expect(l[0].label, 'Credit: Advance');
    expect(l[1].label, 'Earlier bill');
  });

  test('balance larger than entries adds Earlier balance first', () {
    final l = _run(150, [_e(1, LedgerType.credit, 100, billId: 10)]);
    expect(l.first.label, 'Earlier balance');
    expect(l.first.pendingPaise, 50);
    expect(l.first.date, isNull);
    expect(_sum(l), 150);
  });

  test('settled customer has no lines', () {
    final l = _run(0, [
      _e(1, LedgerType.credit, 100, billId: 10),
      _e(2, LedgerType.fullPayment, 100),
    ]);
    expect(l, isEmpty);
  });

  test('days old counts calendar days', () {
    final l = _run(100, [
      _e(1, LedgerType.credit, 100,
          billId: 10, at: DateTime(2026, 12, 8, 23, 50)),
    ]);
    expect(l.single.daysOld, 10);
  });
}
