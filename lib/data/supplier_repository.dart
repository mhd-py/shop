import 'package:drift/drift.dart';

import 'database.dart';

const layoutRoles = {'ignore', 'qty', 'rate', 'gross', 'total', 'mrp'};

String encodeLayout(List<String> roles) => roles.join(',');

/// Null when the text is empty or holds an unknown role.
List<String>? decodeLayout(String? text) {
  if (text == null || text.isEmpty) return null;
  final p = text.split(',');
  return p.every(layoutRoles.contains) ? p : null;
}

class SupplierRepository {
  SupplierRepository(this._db);
  final AppDatabase _db;

  Future<Supplier?> findByGstin(String gstin) => (_db.select(_db.suppliers)
        ..where((t) => t.gstin.equals(gstin)))
      .getSingleOrNull();

  Future<List<String>?> layoutFor(String gstin) async =>
      decodeLayout((await findByGstin(gstin))?.layout);

  /// Creates the supplier if new, and stores its column layout.
  Future<void> saveLayout({
    required String gstin,
    required String name,
    required List<String> roles,
  }) =>
      _db.transaction(() async {
        final layout = encodeLayout(roles);
        final clean = name.trim();
        final existing = await findByGstin(gstin);
        if (existing == null) {
          await _db.into(_db.suppliers).insert(SuppliersCompanion.insert(
                gstin: gstin,
                name: Value(clean),
                layout: Value(layout),
              ));
        } else {
          await (_db.update(_db.suppliers)
                ..where((t) => t.id.equals(existing.id)))
              .write(SuppliersCompanion(
            name: clean.isEmpty ? const Value.absent() : Value(clean),
            layout: Value(layout),
          ));
        }
      });
}
