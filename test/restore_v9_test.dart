import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop/data/backup_service.dart';
import 'package:shop/data/database.dart';
import 'package:shop/data/supplier_repository.dart';

void main() {
  test('restoring a v9 backup upgrades it to v10 and keeps its data', () async {
    final tmp = await Directory.systemTemp.createTemp('rs9');
    final livePath = '${tmp.path}/live.db';
    final oldPath = '${tmp.path}/old.db';
    AppDatabase openLive() => AppDatabase(NativeDatabase(File(livePath)));
    try {
      // A v9 backup: current schema minus the v10 tables, version set to 9.
      var old = AppDatabase(NativeDatabase(File(oldPath)));
      await old.into(old.products).insert(ProductsCompanion.insert(
            name: 'Tea',
            nameKey: 'tea',
            costPaise: 100,
            sellPiecePaise: 150,
            stock: const Value(7),
          ));
      await old.customStatement('DROP TABLE purchase_items');
      await old.customStatement('DROP TABLE purchase_bills');
      await old.customStatement('DROP TABLE suppliers');
      await old.customStatement('ALTER TABLE bills DROP COLUMN cash_paise');
      await old.customStatement('ALTER TABLE bills DROP COLUMN upi_paise');
      await old.customStatement('PRAGMA user_version = 9');
      await old.close();

      final live = openLive();
      final r = await BackupService(live)
          .restore(oldPath, openDb: openLive, safetyDir: tmp);
      expect(r.restored, isTrue, reason: r.error);

      final products = await r.db.select(r.db.products).get();
      expect(products.single.name, 'Tea');
      expect(products.single.stock, 7);

      final v = await r.db.customSelect('PRAGMA user_version').getSingle();
      expect(v.read<int>('user_version'), 11);

      final repo = SupplierRepository(r.db);
      await repo.saveLayout(
          gstin: 'G1', name: 'Co', roles: ['qty', 'rate', 'total']);
      expect(await repo.layoutFor('G1'), ['qty', 'rate', 'total']);
      await r.db.close();
    } finally {
      await tmp.delete(recursive: true);
    }
  });
}
