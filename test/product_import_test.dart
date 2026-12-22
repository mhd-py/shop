import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop/data/database.dart';
import 'package:shop/data/product_import.dart';
import 'package:shop/data/product_repository.dart';

void main() {
  late AppDatabase db;
  late ProductRepository repo;
  late ProductImporter importer;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = ProductRepository(db);
    importer = ProductImporter(repo);
  });
  tearDown(() => db.close());

  String file(List<String> lines) =>
      '${importHeader.join(',')}\r\n${lines.join('\r\n')}\r\n';

  test('adds single and pack products', () async {
    final rows = await importer.preview(file([
      'Soap,,28,35,,,24',
      '"Gold, Flake",10,150,18,170,5,3',
    ]));
    expect(await importer.apply(rows), 2);
    final pack = (await repo.findByName('gold, flake'))!;
    expect(pack.stock, 53);
    expect(pack.sellPackPaise, 17000);
  });

  test('existing product gains stock and keeps or takes prices', () async {
    final text = file(['Soap,1,30,40,,,10']);
    await importer.apply(await importer.preview(file(['Soap,1,28,35,,,5'])));
    await importer.apply(await importer.preview(text));
    var p = (await repo.findByName('soap'))!;
    expect([p.stock, p.sellPiecePaise], [15, 3500]);

    await importer.apply(await importer.preview(text), useNewPrices: true);
    p = (await repo.findByName('soap'))!;
    expect([p.stock, p.sellPiecePaise], [25, 4000]);
  });

  test('bad rows are flagged and not saved', () async {
    await importer.apply(await importer.preview(file(['Soap,1,28,35,,,5'])));
    final rows = await importer.preview(file([
      'Soap,10,28,35,300,,',
      'Rice,1,"32,86",40,,,',
      'Tea,1,10,12,,,',
      'tea,1,10,12,,,',
      'Salt,1,"1,250",1300,,,',
    ]));
    expect(rows.map((r) => r.isValid), [false, false, false, false, true]);
    expect(await importer.apply(rows), 1);
  });

  test('wrong header is rejected', () {
    expect(importer.preview('a,b\n1,2'), throwsFormatException);
  });
}
