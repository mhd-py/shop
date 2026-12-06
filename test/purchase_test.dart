import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop/data/database.dart';
import 'package:shop/data/product_repository.dart';
import 'package:shop/data/purchase_repository.dart';

late AppDatabase db;
late PurchaseRepository repo;

Future<Product> addProduct(String name,
    {int pack = 1, int cost = 1000, int sell = 1500, int stock = 0}) async {
  final id = await db.into(db.products).insert(ProductsCompanion.insert(
        name: name,
        nameKey: ProductRepository.keyOf(name),
        costPaise: cost,
        sellPiecePaise: sell,
        packSize: Value(pack),
        stock: Value(stock),
      ));
  return (db.select(db.products)..where((t) => t.id.equals(id))).getSingle();
}

Future<Product?> find(String name) => (db.select(db.products)
      ..where((t) => t.nameKey.equals(ProductRepository.keyOf(name))))
    .getSingleOrNull();

PurchaseInput input({
  List<PurchaseLine>? lines,
  String? invoice = 'A4048/24-25',
  String? hash = 'h1',
  String? gstin = '32AARFT4615P1ZL',
  DateTime? date,
}) =>
    PurchaseInput(
      lines: lines ??
          const [
            PurchaseLine(
                name: 'New Item', qty: 10, costPiecePaise: 3375, mrpPaise: 3800)
          ],
      supplierGstin: gstin,
      supplierName: 'Trends',
      invoiceNo: invoice,
      billDate: date ?? DateTime(2026, 11, 23),
      photoHash: hash,
    );

Future<PurchaseDuplicate> dupOf(Future<Object?> f) async {
  try {
    await f;
  } on PurchaseDuplicate catch (e) {
    return e;
  }
  fail('expected a duplicate error');
}

void main() {
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = PurchaseRepository(db);
  });
  tearDown(() => db.close());

  test('a new product is created with the MRP as its selling price', () async {
    final r = await repo.save(input());
    expect([r.added, r.updated], [1, 0]);
    final p = (await find('New Item'))!;
    expect([p.stock, p.costPaise, p.sellPiecePaise, p.packSize],
        [10, 3375, 3800, 1]);
    final items = await db.select(db.purchaseItems).get();
    expect(items.single.createdProduct, true);
    expect(items.single.prevCostPaise, null);
    final bill = (await db.select(db.purchaseBills).get()).single;
    expect(bill.sumPaise, 33750);
    expect(bill.dedupeKey, isNotNull);
  });

  test('an existing product gets the stock and the new cost', () async {
    final tea = await addProduct('Tea', cost: 100, sell: 150, stock: 5);
    await repo.save(input(lines: [
      PurchaseLine(productId: tea.id, name: 'Tea', qty: 10, costPiecePaise: 120)
    ]));
    final p = (await find('Tea'))!;
    expect([p.stock, p.costPaise, p.sellPiecePaise], [15, 120, 150]);
    final it = (await db.select(db.purchaseItems).get()).single;
    expect([it.createdProduct, it.prevCostPaise], [false, 100]);
  });

  test('a pack product gets cost per piece times pack size', () async {
    final s = await addProduct('Smokes', pack: 10, cost: 5000, stock: 20);
    await repo.save(input(lines: [
      PurchaseLine(
          productId: s.id, name: 'Smokes', qty: 30, costPiecePaise: 520)
    ]));
    final p = (await find('Smokes'))!;
    expect([p.stock, p.costPaise], [50, 5200]);
  });

  test('a new product without an MRP is refused and nothing is saved',
      () async {
    await expectLater(
        repo.save(input(lines: const [
          PurchaseLine(name: 'New Item', qty: 10, costPiecePaise: 3375)
        ])),
        throwsA(isA<PurchaseException>()));
    expect(await db.select(db.products).get(), isEmpty);
    expect(await db.select(db.purchaseBills).get(), isEmpty);
    expect(await db.select(db.suppliers).get(), isEmpty);
  });

  test('the selling price must be more than the cost', () async {
    for (final mrp in [3374, 3375]) {
      await expectLater(
          repo.save(input(lines: [
            PurchaseLine(
                name: 'New Item', qty: 10, costPiecePaise: 3375, mrpPaise: mrp)
          ])),
          throwsA(isA<PurchaseException>()),
          reason: 'mrp $mrp');
    }
    await repo.save(input(lines: const [
      PurchaseLine(name: 'New Item', qty: 10, costPiecePaise: 3375, mrpPaise: 3376)
    ]));
    expect((await find('New Item'))!.sellPiecePaise, 3376);
  });

  test('one bad line stops the whole bill', () async {
    final tea = await addProduct('Tea', cost: 100, stock: 5);
    await expectLater(
        repo.save(input(lines: [
          PurchaseLine(
              productId: tea.id, name: 'Tea', qty: 10, costPiecePaise: 120),
          const PurchaseLine(
              name: 'New Item', qty: 0, costPiecePaise: 3375, mrpPaise: 3800),
        ])),
        throwsA(isA<PurchaseException>()));
    expect((await find('Tea'))!.stock, 5);
    expect(await find('New Item'), isNull);
    expect(await db.select(db.purchaseBills).get(), isEmpty);
  });

  test('the same product twice on one bill is refused', () async {
    await expectLater(
        repo.save(input(lines: const [
          PurchaseLine(
              name: 'New Item', qty: 1, costPiecePaise: 100, mrpPaise: 200),
          PurchaseLine(
              name: ' new   item ', qty: 2, costPiecePaise: 100, mrpPaise: 200),
        ])),
        throwsA(isA<PurchaseException>()));
    expect(await db.select(db.products).get(), isEmpty);
  });

  test('the same invoice is an exact duplicate, however it is typed',
      () async {
    await repo.save(input());
    final d = await dupOf(
        repo.save(input(hash: 'h2', invoice: ' a4048/24-25 '), allowSoft: true));
    expect(d.info.kind, DuplicateKind.exact);
    expect(d.info.reason, 'same invoice');
    expect((await find('New Item'))!.stock, 10);
  });

  test('the same photo is an exact duplicate', () async {
    await repo.save(input());
    final d = await dupOf(
        repo.save(input(invoice: 'B1', date: DateTime(2026, 12, 1))));
    expect(d.info.kind, DuplicateKind.exact);
    expect(d.info.reason, 'same photo');
    expect(d.info.lineCount, 1);
    expect(d.info.message, startsWith('Already added on'));
  });

  test('a soft match warns, and saves only when allowed', () async {
    await repo.save(input());
    final again = input(invoice: 'B7', hash: 'h2');
    final d = await dupOf(repo.save(again));
    expect(d.info.kind, DuplicateKind.soft);
    expect(d.info.message, startsWith('Looks like a bill'));
    expect((await find('New Item'))!.stock, 10);
    await repo.save(again, allowSoft: true);
    expect((await find('New Item'))!.stock, 20);
  });

  test('a different total is not a soft match', () async {
    await repo.save(input());
    await repo.save(input(invoice: 'B7', hash: 'h2', lines: const [
      PurchaseLine(name: 'New Item', qty: 11, costPiecePaise: 3375, mrpPaise: 3800)
    ]));
    expect((await find('New Item'))!.stock, 21);
  });

  test('findDuplicate looks without saving', () async {
    expect(await repo.findDuplicate(input()), isNull);
    await repo.save(input());
    final d = await repo.findDuplicate(input(hash: 'h2'));
    expect(d!.kind, DuplicateKind.exact);
    expect((await db.select(db.purchaseBills).get()), hasLength(1));
  });

  test('a bill without a supplier GSTIN still saves', () async {
    await repo.save(input(gstin: null, invoice: null));
    final bill = (await db.select(db.purchaseBills).get()).single;
    expect([bill.supplierId, bill.dedupeKey], [null, null]);
  });

  test('two saves at the same moment add the stock only once', () async {
    final results = await Future.wait([
      for (var i = 0; i < 2; i++)
        repo.save(input()).then((_) => 'ok', onError: (_) => 'blocked')
    ]);
    expect(results..sort(), ['blocked', 'ok']);
    expect((await find('New Item'))!.stock, 10);
    expect(await db.select(db.purchaseBills).get(), hasLength(1));
  });

  test('undo puts everything back and frees the bill for scanning again',
      () async {
    final tea = await addProduct('Tea', cost: 100, sell: 150, stock: 5);
    final lines = [
      PurchaseLine(productId: tea.id, name: 'Tea', qty: 10, costPiecePaise: 120),
      const PurchaseLine(
          name: 'New Item', qty: 10, costPiecePaise: 3375, mrpPaise: 3800),
    ];
    final r = await repo.save(input(lines: lines));
    await repo.undo(r.billId);
    final p = (await find('Tea'))!;
    expect([p.stock, p.costPaise], [5, 100]);
    expect(await find('New Item'), isNull);
    final bill = (await db.select(db.purchaseBills).get()).single;
    expect(bill.undoneAt, isNotNull);
    expect(bill.dedupeKey, isNull);
    await repo.save(input(lines: lines));
    expect((await find('Tea'))!.stock, 15);
    expect(await db.select(db.purchaseBills).get(), hasLength(2));
  });

  test('undo is refused when some of the stock was sold', () async {
    final r = await repo.save(input());
    await (db.update(db.products)..where((t) => t.nameKey.equals('new item')))
        .write(const ProductsCompanion(stock: Value(4)));
    await expectLater(repo.undo(r.billId), throwsA(isA<PurchaseException>()));
    expect((await find('New Item'))!.stock, 4);
    final bill = (await db.select(db.purchaseBills).get()).single;
    expect(bill.undoneAt, isNull);
  });

  test('undo keeps a cost that was changed after the bill', () async {
    final tea = await addProduct('Tea', cost: 100, stock: 5);
    final r = await repo.save(input(lines: [
      PurchaseLine(productId: tea.id, name: 'Tea', qty: 10, costPiecePaise: 120)
    ]));
    await (db.update(db.products)..where((t) => t.id.equals(tea.id)))
        .write(const ProductsCompanion(costPaise: Value(999)));
    await repo.undo(r.billId);
    final p = (await find('Tea'))!;
    expect([p.stock, p.costPaise], [5, 999]);
  });

  test('undo twice is refused', () async {
    final r = await repo.save(input());
    await repo.undo(r.billId);
    await expectLater(repo.undo(r.billId), throwsA(isA<PurchaseException>()));
  });
}
