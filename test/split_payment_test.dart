import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop/data/bill_repository.dart';
import 'package:shop/data/database.dart';
import 'package:shop/data/tables/bill_items.dart';
import 'package:shop/data/tables/bills.dart';

void main() {
  late AppDatabase db;
  late BillRepository repo;
  late int pid;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = BillRepository(db);
    pid = await db.into(db.products).insert(ProductsCompanion.insert(
          name: 'Soap',
          nameKey: 'soap',
          costPaise: 500,
          sellPiecePaise: 1000,
          stock: const Value(10),
        ));
  });
  tearDown(() => db.close());

  List<CartLine> two() => [CartLine(pid, SaleUnit.piece, 2)]; // total 2000

  Future<int> stock() async =>
      (await (db.select(db.products)..where((t) => t.id.equals(pid)))
              .getSingle())
          .stock;

  test('split bill stores both parts and deducts stock', () async {
    final b = await repo.checkout(
        lines: two(),
        method: PaymentMethod.split,
        cashPaise: 1200,
        upiPaise: 800);
    expect(b.paymentMethod, PaymentMethod.split);
    expect(b.cashPaise, 1200);
    expect(b.upiPaise, 800);
    expect(b.totalPaise, 2000);
    expect(await stock(), 8);
  });

  test('parts that do not add up are refused, nothing saved', () async {
    await expectLater(
        repo.checkout(
            lines: two(),
            method: PaymentMethod.split,
            cashPaise: 1000,
            upiPaise: 500),
        throwsA(isA<BillException>()));
    expect(await repo.billCount(), 0);
    expect(await stock(), 10);
  });

  test('a split needs both parts above zero', () async {
    await expectLater(
        repo.checkout(
            lines: two(),
            method: PaymentMethod.split,
            cashPaise: 2000,
            upiPaise: 0),
        throwsA(isA<BillException>()));
    expect(await repo.billCount(), 0);
  });

  test('discount comes off first, parts must match the new total', () async {
    final b = await repo.checkout(
        lines: two(),
        method: PaymentMethod.split,
        discountPaise: 200,
        cashPaise: 1000,
        upiPaise: 800);
    expect(b.totalPaise, 1800);
    expect(b.cashPaise + b.upiPaise, 1800);
  });

  test('normal cash bill keeps cash/upi parts at 0', () async {
    final b = await repo.checkout(
        lines: two(), method: PaymentMethod.cash, receivedPaise: 2000);
    expect(b.cashPaise, 0);
    expect(b.upiPaise, 0);
  });
}
