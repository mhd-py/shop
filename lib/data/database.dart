import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables/app_settings.dart';
import 'tables/bill_items.dart';
import 'tables/bills.dart';
import 'tables/customers.dart';
import 'tables/ledger_entries.dart';
import 'tables/products.dart';
import 'tables/purchase_bills.dart';
import 'tables/purchase_items.dart';
import 'tables/suppliers.dart';

part 'database.g.dart';

@DriftDatabase(tables: [
  Products,
  AppSettings,
  Customers,
  LedgerEntries,
  Bills,
  BillItems,
  Suppliers,
  PurchaseBills,
  PurchaseItems,
])
class AppDatabase extends _$AppDatabase {
  /// Pass an in-memory executor in tests; the app uses the default.
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _open());

  @override
  int get schemaVersion => 11;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            // Version 1 only held test products: rebuild with the new layout.
            await m.drop(products);
            await m.createTable(products);
            await m.createTable(appSettings);
          }
          if (from < 3) {
            await m.createTable(customers);
          }
          if (from < 4) {
            await m.createTable(ledgerEntries);
          }
          if (from < 5) {
            await m.createTable(bills);
            await m.createTable(billItems);
          }
          if (from < 6) {
            await m.addColumn(billItems, billItems.costPaise);
          }
          if (from < 7) {
            await m.addColumn(bills, bills.discountPaise);
            await m.addColumn(bills, bills.returnedPaise);
            await m.addColumn(bills, bills.cancelledAt);
            await m.addColumn(billItems, billItems.returnedQty);
          }
          if (from < 8) {
            await m.addColumn(ledgerEntries, ledgerEntries.method);
          }
          if (from < 9) {
            await m.addColumn(customers, customers.lastRemindedAt);
          }
          if (from < 10) {
            await m.createTable(suppliers);
            await m.createTable(purchaseBills);
            await m.createTable(purchaseItems);
          }
          if (from < 11) {
            await m.addColumn(bills, bills.cashPaise);
            await m.addColumn(bills, bills.upiPaise);
          }
        },
      );

  static QueryExecutor _open() {
    return driftDatabase(
      name: 'shop_db',
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    );
  }
}
