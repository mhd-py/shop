import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop/data/bill_repository.dart';
import 'package:shop/data/database.dart';
import 'package:shop/data/report_repository.dart';
import 'package:shop/data/tables/bill_items.dart';
import 'package:shop/data/tables/bills.dart';

void main() {
  late AppDatabase db;
  late BillRepository repo;
  late ReportRepository reports;
  late int pid;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = BillRepository(db);
    reports = ReportRepository(db);
    pid = await db.into(db.products).insert(ProductsCompanion.insert(
          name: 'Soap',
          nameKey: 'soap',
          costPaise: 500,
          sellPiecePaise: 1000,
          stock: const Value(10),
        ));
  });
  tearDown(() => db.close());

  DateRange today() => DateRange.today(DateTime.now());

  test('split bill counts in cash and UPI totals', () async {
    await repo.checkout(
        lines: [CartLine(pid, SaleUnit.piece, 2)],
        method: PaymentMethod.split,
        cashPaise: 1200,
        upiPaise: 800);
    final s = await reports.summary(today());
    expect(s.totalPaise, 2000);
    expect(s.cashPaise, 1200);
    expect(s.upiPaise, 800);
    expect(s.khataPaise, 0);
  });

  test('after a part return the parts still add up', () async {
    final b = await repo.checkout(
        lines: [CartLine(pid, SaleUnit.piece, 2)],
        method: PaymentMethod.split,
        cashPaise: 1200,
        upiPaise: 800);
    final item = await db.select(db.billItems).getSingle();
    await repo.returnItems(b.id, {item.id: 1});
    final s = await reports.summary(today());
    expect(s.totalPaise, 1000);
    expect(s.cashPaise + s.upiPaise, 1000);
    expect(s.cashPaise, 600);
    expect(s.upiPaise, 400);
  });

  test('split mixed with cash, UPI and Khata-free bills adds up', () async {
    await repo.checkout(
        lines: [CartLine(pid, SaleUnit.piece, 1)],
        method: PaymentMethod.cash,
        receivedPaise: 1000);
    await repo.checkout(
        lines: [CartLine(pid, SaleUnit.piece, 2)],
        method: PaymentMethod.split,
        cashPaise: 500,
        upiPaise: 1500);
    final s = await reports.summary(today());
    expect(s.totalPaise, 3000);
    expect(s.cashPaise, 1500);
    expect(s.upiPaise, 1500);
  });

  test('CSV has the split parts only for split bills', () async {
    await repo.checkout(
        lines: [CartLine(pid, SaleUnit.piece, 2)],
        method: PaymentMethod.split,
        cashPaise: 1200,
        upiPaise: 800);
    final csv = (await repo.buildCsv())!;
    expect(csv, contains('Cash Part'));
    expect(csv, contains('12.00'));
    expect(csv, contains('8.00'));
  });
}
