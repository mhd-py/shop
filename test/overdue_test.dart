import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop/data/customer_repository.dart';
import 'package:shop/data/database.dart';
import 'package:shop/data/overdue_repository.dart';
import 'package:shop/data/tables/ledger_entries.dart';

final now = DateTime(2026, 11, 29, 12);
DateTime ago(int d) => now.subtract(Duration(days: d));

void main() {
  late AppDatabase db;
  late OverdueRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = OverdueRepository(db, clock: () => now);
  });
  tearDown(() => db.close());

  Future<int> customer(String name, String phone) async {
    await CustomerRepository(db).add(name, phone);
    final c = await (db.select(db.customers)
          ..where((t) => t.phone.equals(phone)))
        .getSingle();
    return c.id;
  }

  Future<void> entry(
          int cid, LedgerType type, int amount, int after, DateTime at) =>
      db.into(db.ledgerEntries).insert(LedgerEntriesCompanion.insert(
            customerId: cid,
            type: type,
            amountPaise: amount,
            balanceAfterPaise: after,
            createdAt: Value(at),
          ));

  Future<void> balance(int cid, int paise) =>
      (db.update(db.customers)..where((t) => t.id.equals(cid)))
          .write(CustomersCompanion(balancePaise: Value(paise)));

  test('never paid: counts from the first credit', () async {
    final id = await customer('Amal', '9876543210');
    await entry(id, LedgerType.credit, 5000, 5000, ago(10));
    await balance(id, 5000);
    final list = await repo.watch().first;
    expect(list.single.days, 10);
    expect(list.single.neverPaid, true);
  });

  test('partial payment: counts from the last payment', () async {
    final id = await customer('Amal', '9876543210');
    await entry(id, LedgerType.credit, 10000, 10000, ago(40));
    await entry(id, LedgerType.partialPayment, 4000, 6000, ago(3));
    await balance(id, 6000);
    final list = await repo.watch().first;
    expect(list.single.days, 3);
    expect(list.single.neverPaid, false);
  });

  test('settled customers are not listed', () async {
    final id = await customer('Amal', '9876543210');
    await entry(id, LedgerType.credit, 5000, 5000, ago(20));
    await entry(id, LedgerType.fullPayment, 5000, 0, ago(1));
    await balance(id, 0);
    expect(await repo.watch().first, isEmpty);
  });

  test('count restarts after a balance reached zero', () async {
    final id = await customer('Amal', '9876543210');
    await entry(id, LedgerType.credit, 5000, 5000, ago(60));
    await entry(id, LedgerType.fullPayment, 5000, 0, ago(40));
    await entry(id, LedgerType.credit, 3000, 3000, ago(2));
    await balance(id, 3000);
    final list = await repo.watch().first;
    expect(list.single.days, 2);
    expect(list.single.neverPaid, true);
  });

  test('sorted with the most days first', () async {
    final a = await customer('Amal', '9876543210');
    final b = await customer('Joy', '9876543211');
    await entry(a, LedgerType.credit, 1000, 1000, ago(5));
    await balance(a, 1000);
    await entry(b, LedgerType.credit, 2000, 2000, ago(20));
    await balance(b, 2000);
    final list = await repo.watch().first;
    expect(list.map((e) => e.customer.name).toList(), ['Joy', 'Amal']);
    expect(list.map((e) => e.days).toList(), [20, 5]);
  });

  test('markReminded saves the time', () async {
    final id = await customer('Amal', '9876543210');
    await entry(id, LedgerType.credit, 1000, 1000, ago(9));
    await balance(id, 1000);
    expect((await repo.watch().first).single.lastReminded, isNull);
    await repo.markReminded(id);
    expect((await repo.watch().first).single.lastReminded, now);
  });
}
