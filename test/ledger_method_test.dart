import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop/data/customer_repository.dart';
import 'package:shop/data/database.dart';
import 'package:shop/data/ledger_repository.dart';
import 'package:shop/data/tables/ledger_entries.dart';

void main() {
  late AppDatabase db;
  late LedgerRepository ledger;
  late int cid;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    ledger = LedgerRepository(db);
    await CustomerRepository(db).add('Amal', '7785236949');
    cid = (await db.select(db.customers).getSingle()).id;
    await ledger.addCredit(cid, 10000);
  });

  tearDown(() => db.close());

  test('partial payment keeps its method', () async {
    await ledger.receivePayment(cid, 4000, method: LedgerMethod.upi);
    final e = (await ledger.watchHistory(cid).first).first;
    expect(e.type, LedgerType.partialPayment);
    expect(e.method, LedgerMethod.upi);
    expect(e.balanceAfterPaise, 6000);
  });

  test('full settlement keeps its method', () async {
    await ledger.settleFull(cid, method: LedgerMethod.cash);
    final e = (await ledger.watchHistory(cid).first).first;
    expect(e.type, LedgerType.fullPayment);
    expect(e.method, LedgerMethod.cash);
    final c = await db.select(db.customers).getSingle();
    expect(c.balancePaise, 0);
  });

  test('credits and old-style payments have no method', () async {
    final credit = (await ledger.watchHistory(cid).first).first;
    expect(credit.method, isNull);
    await ledger.receivePayment(cid, 1000);
    final pay = (await ledger.watchHistory(cid).first).first;
    expect(pay.method, isNull);
  });
}
