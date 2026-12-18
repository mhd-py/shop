import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop/data/bill_repository.dart';
import 'package:shop/data/database.dart';
import 'package:shop/data/tables/bill_items.dart';
import 'package:shop/data/tables/bills.dart';

void main() {
  test('a v10 database upgrades to v11 and keeps its bills', () async {
    final dir = Directory.systemTemp.createTempSync('shop_v11');
    final file = File('${dir.path}/shop.db');
    try {
      var db = AppDatabase(NativeDatabase(file));
      final pid = await db.into(db.products).insert(ProductsCompanion.insert(
            name: 'Soap',
            nameKey: 'soap',
            costPaise: 500,
            sellPiecePaise: 1000,
            stock: const Value(10),
          ));
      await BillRepository(db).checkout(
          lines: [CartLine(pid, SaleUnit.piece, 1)],
          method: PaymentMethod.upi);
      await db.customStatement('ALTER TABLE bills DROP COLUMN cash_paise');
      await db.customStatement('ALTER TABLE bills DROP COLUMN upi_paise');
      await db.customStatement('PRAGMA user_version = 10');
      await db.close();

      db = AppDatabase(NativeDatabase(file));
      final bill = (await db.select(db.bills).get()).single;
      expect(bill.paymentMethod, PaymentMethod.upi);
      expect(bill.totalPaise, 1000);
      expect(bill.cashPaise, 0);
      expect(bill.upiPaise, 0);
      final v = await db.customSelect('PRAGMA user_version').getSingle();
      expect(v.read<int>('user_version'), 11);

      final split = await BillRepository(db).checkout(
          lines: [CartLine(pid, SaleUnit.piece, 2)],
          method: PaymentMethod.split,
          cashPaise: 500,
          upiPaise: 1500);
      expect(split.cashPaise + split.upiPaise, 2000);
      await db.close();
    } finally {
      dir.deleteSync(recursive: true);
    }
  });
}
