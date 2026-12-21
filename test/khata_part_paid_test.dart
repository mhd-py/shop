import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop/data/bill_repository.dart';
import 'package:shop/data/database.dart';
import 'package:shop/data/report_repository.dart';
import 'package:shop/data/tables/bill_items.dart';
import 'package:shop/data/tables/bills.dart';

void main() {
  test('part paid now, rest to Khata, then a return', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final pid = await db.into(db.products).insert(ProductsCompanion.insert(
        name: 'Rice',
        nameKey: 'rice',
        costPaise: 8000,
        sellPiecePaise: 10000,
        stock: const Value(10)));
    final cid = await db.into(db.customers).insert(
        CustomersCompanion.insert(name: 'Anu', phone: '9876543210'));
    final bills = BillRepository(db);
    final unit = SaleUnit.values.firstWhere((u) => u != SaleUnit.pack);
    Future<Bill> sell(int paid) => bills.checkout(
        lines: [CartLine(pid, unit, 2)],
        method: PaymentMethod.khata,
        customerId: cid,
        cashPaise: paid);

    await expectLater(sell(20000), throwsA(isA<BillException>()));
    final bill = await sell(5000);
    Future<int> owed() async =>
        (await db.select(db.customers).getSingle()).balancePaise;
    expect(await owed(), 15000);

    final item = await db.select(db.billItems).getSingle();
    final r = await bills.returnItems(bill.id, {item.id: 1});
    expect(r.toKhataPaise, 10000);
    expect(await owed(), 5000);

    final s = await ReportRepository(db).summary(DateRange.today(DateTime.now()));
    expect([s.totalPaise, s.cashPaise, s.khataPaise], [10000, 5000, 5000]);
  });
}
