import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../data/database.dart';
import '../../data/product_extensions.dart';
import '../../data/product_repository.dart';
import '../../data/tables/bill_items.dart';
import 'cart.dart';

class ProductPickerPage extends StatefulWidget {
  const ProductPickerPage({super.key, required this.repo, required this.cart});
  final ProductRepository repo;
  final CartController cart;

  @override
  State<ProductPickerPage> createState() => _ProductPickerPageState();
}

class _ProductPickerPageState extends State<ProductPickerPage> {
  late final Stream<List<Product>> _products = widget.repo.watchAll();
  final _search = TextEditingController();
  Map<int, int> _sold = {};

  @override
  void initState() {
    super.initState();
    widget.repo.soldCounts().then((m) {
      if (mounted) setState(() => _sold = m);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _add(Product p, SaleUnit unit) {
    final error = widget.cart.add(p, unit);
    if (error != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error)));
    }
  }

  int _score(Product p, String q) {
    final k = p.nameKey;
    if (k.startsWith(q)) return 0;
    if (k.contains(' $q')) return 1;
    return k.contains(q) ? 2 : -1;
  }

  /// Rows are Products or String headings.
  List<Object> _rows(List<Product> all) {
    int sold(Product p) => _sold[p.id] ?? 0;
    final q = ProductRepository.keyOf(_search.text);
    if (q.isEmpty) {
      final top = all.where((p) => !p.isOut && sold(p) > 0).toList()
        ..sort((a, b) => sold(b).compareTo(sold(a)));
      final freq = top.take(5).toList();
      final ids = freq.map((p) => p.id).toSet();
      final rest = all.where((p) => !ids.contains(p.id));
      return [
        if (freq.isNotEmpty) 'Frequently sold',
        ...freq,
        if (freq.isNotEmpty) 'All products',
        ...rest,
      ];
    }
    final hits = all.where((p) => _score(p, q) >= 0).toList()
      ..sort((a, b) {
        final o = (a.isOut ? 1 : 0).compareTo(b.isOut ? 1 : 0);
        if (o != 0) return o;
        final s = _score(a, q).compareTo(_score(b, q));
        if (s != 0) return s;
        final f = sold(b).compareTo(sold(a));
        return f != 0 ? f : a.nameKey.compareTo(b.nameKey);
      });
    return hits;
  }

  Widget _heading(String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(text,
          style: theme.textTheme.titleSmall
              ?.copyWith(color: theme.colorScheme.primary)),
    );
  }

  Widget _tile(Product p) {
    final theme = Theme.of(context);
    final inCart = widget.cart.piecesInCart(p.id);
    final price = CartController.canSellPack(p)
        ? 'Piece ${formatRupees(p.sellPiecePaise)}  ·  Pack ${formatRupees(p.sellPackPaise!)}'
        : formatRupees(p.sellPiecePaise);
    const compact = VisualDensity(horizontal: -2, vertical: -2);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(price, style: theme.textTheme.bodySmall),
                  Text(p.isOut ? 'Out of stock' : p.stockText,
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: p.isOut ? theme.colorScheme.error : null)),
                  if (inCart > 0)
                    Text('In cart: ${formatStock(inCart, p.packSize)}',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: theme.colorScheme.primary)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FilledButton.tonal(
                  style: FilledButton.styleFrom(visualDensity: compact),
                  onPressed: p.isOut ? null : () => _add(p, SaleUnit.piece),
                  child: const Text('+ Piece'),
                ),
                if (CartController.canSellPack(p)) ...[
                  const SizedBox(height: 6),
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(visualDensity: compact),
                    onPressed: p.isOut ? null : () => _add(p, SaleUnit.pack),
                    child: const Text('+ Pack'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Add products'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done')),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  controller: _search,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search products',
                    isDense: true,
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _search.clear();
                              setState(() {});
                            },
                          ),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              Expanded(
                child: StreamBuilder<List<Product>>(
                  stream: _products,
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return Center(child: Text('Error: ${snap.error}'));
                    }
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final rows = _rows(snap.data!);
                    if (rows.isEmpty) {
                      return const Center(child: Text('No matching products.'));
                    }
                    return ListenableBuilder(
                      listenable: widget.cart,
                      builder: (context, _) => ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: rows.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final r = rows[index];
                          return r is Product ? _tile(r) : _heading('$r');
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
