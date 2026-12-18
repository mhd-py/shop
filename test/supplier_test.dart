import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop/data/database.dart';
import 'package:shop/data/supplier_repository.dart';

AppDatabase memory() => AppDatabase(NativeDatabase.memory());

void main() {
  test('layout text: round trip and bad input', () {
    final roles = ['ignore', 'mrp', 'qty', 'rate', 'gross', 'total'];
    expect(decodeLayout(encodeLayout(roles)), roles);
    expect(decodeLayout(null), null);
    expect(decodeLayout(''), null);
    expect(decodeLayout('qty,colour'), null);
  });

  test('save, load, overwrite, keep the name when none is given', () async {
    final db = memory();
    final repo = SupplierRepository(db);
    expect(await repo.layoutFor('G1'), null);
    await repo.saveLayout(
        gstin: 'G1', name: ' Trends ', roles: ['qty', 'rate', 'total']);
    expect(await repo.layoutFor('G1'), ['qty', 'rate', 'total']);
    expect((await repo.findByGstin('G1'))!.name, 'Trends');
    await repo.saveLayout(
        gstin: 'G1', name: '', roles: ['ignore', 'qty', 'rate', 'total']);
    expect(await repo.layoutFor('G1'), ['ignore', 'qty', 'rate', 'total']);
    expect((await repo.findByGstin('G1'))!.name, 'Trends');
    expect(await db.select(db.suppliers).get(), hasLength(1));
    await db.close();
  });

  test('a GSTIN can only be stored once', () async {
    final db = memory();
    await db.into(db.suppliers).insert(SuppliersCompanion.insert(gstin: 'G1'));
    await expectLater(
        db.into(db.suppliers).insert(SuppliersCompanion.insert(gstin: 'G1')),
        throwsA(anything));
    await db.close();
  });

  test('an undone purchase bill frees its key', () async {
    final db = memory();
    Future<int> add(String? key) =>
        db.into(db.purchaseBills).insert(PurchaseBillsCompanion.insert(
              sumPaise: 100,
              dedupeKey: Value(key),
            ));
    await add('1|A4048|2026-11-23');
    await expectLater(add('1|A4048|2026-11-23'), throwsA(anything));
    await add(null);
    await add(null);
    await (db.update(db.purchaseBills)
          ..where((t) => t.dedupeKey.equals('1|A4048|2026-11-23')))
        .write(const PurchaseBillsCompanion(dedupeKey: Value(null)));
    await add('1|A4048|2026-11-23');
    await db.close();
  });

  test('a v9 database upgrades to v10 and keeps its data', () async {
    final dir = Directory.systemTemp.createTempSync('shop_mig');
    final file = File('${dir.path}/shop.db');
    try {
      var db = AppDatabase(NativeDatabase(file));
      await db.into(db.products).insert(ProductsCompanion.insert(
            name: 'Tea',
            nameKey: 'tea',
            costPaise: 100,
            sellPiecePaise: 150,
            stock: const Value(7),
          ));
      await db.customStatement('DROP TABLE purchase_items');
      await db.customStatement('DROP TABLE purchase_bills');
      await db.customStatement('DROP TABLE suppliers');
      await db.customStatement('ALTER TABLE bills DROP COLUMN cash_paise');
      await db.customStatement('ALTER TABLE bills DROP COLUMN upi_paise');
      await db.customStatement('PRAGMA user_version = 9');
      await db.close();

      db = AppDatabase(NativeDatabase(file));
      final products = await db.select(db.products).get();
      expect(products.single.stock, 7);
      final repo = SupplierRepository(db);
      await repo.saveLayout(
          gstin: 'G9', name: 'Old Co', roles: ['qty', 'rate', 'total']);
      expect(await repo.layoutFor('G9'), ['qty', 'rate', 'total']);
      await db.close();
    } finally {
      dir.deleteSync(recursive: true);
    }
  });
}
