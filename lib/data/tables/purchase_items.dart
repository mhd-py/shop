import 'package:drift/drift.dart';

import 'purchase_bills.dart';

/// One line of a supplier bill. Money is in paise, qty in pieces.
class PurchaseItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get billId => integer().references(PurchaseBills, #id)();

  /// Plain int: the product may be deleted later.
  IntColumn get productId => integer().nullable()();
  TextColumn get productName => text()();
  IntColumn get quantity => integer()();
  IntColumn get costPiecePaise => integer()();
  IntColumn get mrpPaise => integer().nullable()();

  /// Cost per stock unit before this bill. Null when this bill made the
  /// product. Used by undo.
  IntColumn get prevCostPaise => integer().nullable()();

  /// Cost per stock unit this bill set (per pack for pack products).
  IntColumn get costUnitPaise => integer()();

  /// This bill created the product.
  BoolColumn get createdProduct =>
      boolean().withDefault(const Constant(false))();
}
