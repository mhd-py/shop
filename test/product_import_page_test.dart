import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shop/data/database.dart';
import 'package:shop/data/product_import.dart';
import 'package:shop/data/product_repository.dart';
import 'package:shop/features/inventory/product_import_page.dart';

void main() {
  testWidgets('previews a file, then imports it', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final repo = ProductRepository(db);
    final csv = '${importHeader.join(',')}\nSoap,1,28,35,,,5\n';

    await tester.pumpWidget(MaterialApp(
      home: ProductImportPage(
          repo: repo, readFile: () async => utf8.encode(csv)),
    ));
    await tester.tap(find.text('Choose CSV file'));
    await tester.pumpAndSettle();
    expect(find.text('Soap'), findsOneWidget);
    expect(await repo.findByName('soap'), isNull);

    await tester.tap(find.text('Import 1 products'));
    await tester.pumpAndSettle();
    expect((await repo.findByName('soap'))!.stock, 5);
    await db.close();
  });
}
