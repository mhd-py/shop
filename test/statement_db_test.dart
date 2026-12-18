import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop/data/bill_repository.dart';
import 'package:shop/data/customer_repository.dart';
import 'package:shop/data/database.dart';
import 'package:shop/data/ledger_repository.dart';
import 'package:shop/data/statement_repository.dart';
import 'package:shop/data/tables/bill_items.dart';
import 'package:shop/data/tables/bills.dart';

void main() {
  late AppDatabase db;
  late BillRepository bills;
  late LedgerRepository ledger;
  late StatementRepository statements;
  late int customerId;
  late int productId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    bills = BillRepository(db);
    ledger = LedgerRepository(db);
    statements = StatementRepository(db);
    final customers = CustomerRepository(db);
    await customers.add('Ravi', '9876543210');
    customerId = (await customers.watchAll().first).single.id;
    productId = await db.into(db.products).insert(ProductsCompanion.insert(
          name: 'Soap',
          nameKey: 'soap',
          costPaise: 50,
          sellPiecePaise: 100,
          stock: const Value(100),
        ));
  });
  tearDown(() => db.close());

  Future<Bill> khataBill(int qty) => bills.checkout(
        lines: [CartLine(productId, SaleUnit.piece, qty)],
        method: PaymentMethod.khata,
        customerId: customerId,
      );

  test('statement follows bills, payment and cancel', () async {
    await khataBill(2); // 200
    final second = await khataBill(3); // 300
    await ledger.receivePayment(customerId, 50);

    var s = (await statements.build(customerId))!;
    expect(s.balancePaise, 450);
    expect(s.lines.map((l) => l.pendingPaise), [150, 300]);
    expect(s.lines.fold<int>(0, (a, l) => a + l.pendingPaise), 450);
    expect(s.lines.first.label.startsWith('Bill '), isTrue);

    await bills.cancelBill(second.id);
    s = (await statements.build(customerId))!;
    expect(s.balancePaise, 150);
    expect(s.lines.length, 1);
    expect(s.lines.single.pendingPaise, 150);
  });

  test('unknown customer gives null', () async {
    expect(await statements.build(9999), isNull);
  });
}
