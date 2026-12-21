import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../data/product_repository.dart';
import '../../data/tables/bill_items.dart';
import '../../data/bill_repository.dart';
import '../../data/customer_repository.dart';
import '../../data/settings_repository.dart';
import 'cart.dart';
import 'checkout_page.dart';
import 'open_bills.dart';
import 'product_picker_page.dart';

class BillingScreen extends StatefulWidget {
  const BillingScreen({
    super.key,
    required this.products,
    required this.bills,
    required this.settings,
    required this.customers,
  });
  final ProductRepository products;
  final BillRepository bills;
  final SettingsRepository settings;
  final CustomerRepository customers;

  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen> {
  final _open = OpenBills();
  CartController get _cart => _open.current.cart;

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openPicker() => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ProductPickerPage(repo: widget.products, cart: _cart),
    ),
  );

  Future<void> _checkout() async {
    final bill = _open.current;
    final done = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CheckoutPage(
          bills: widget.bills,
          cart: bill.cart,
          settings: widget.settings,
          customers: widget.customers,
        ),
      ),
    );
    // A paid cart is emptied by checkout, so its bill can be closed.
    if (bill.cart.isEmpty) _open.close(bill);
    if (done == true) _toast('Bill saved');
  }

  Future<void> _confirmClear() async {
    final bill = _open.current;
    if (bill.cart.isEmpty) return _open.close(bill);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel this bill?'),
        content: const Text('All its items will be removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok == true) _open.close(bill);
  }

  void _change(String? error) {
    if (error != null) _toast(error);
  }

  Widget _line(CartItem item) {
    final theme = Theme.of(context);
    final unitName = item.unit == SaleUnit.pack ? 'Pack' : 'Piece';
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.product.name,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _cart.remove(item),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$unitName  ·  ${formatRupees(item.unitPrice)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: item.quantity > 1
                      ? () => _cart.decrease(item)
                      : null,
                ),
                SizedBox(
                  width: 28,
                  child: Text(
                    '${item.quantity}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: () => _change(_cart.increase(item)),
                ),
                SizedBox(
                  width: 80,
                  child: Text(
                    formatRupees(item.lineTotal),
                    textAlign: TextAlign.right,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _billRow() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          for (final b in _open.bills)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text('${b.number} · ${formatRupees(b.cart.total)}'),
                selected: b == _open.current,
                onSelected: (_) => _open.select(b),
              ),
            ),
          IconButton.filledTonal(
            tooltip: 'New bill',
            icon: const Icon(Icons.add),
            onPressed: _open.canAdd ? _open.add : null,
          ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.shopping_cart_outlined,
            size: 64,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 12),
          Text('Cart is empty', style: theme.textTheme.titleLarge),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _openPicker,
            icon: const Icon(Icons.add),
            label: const Text('Add products'),
          ),
        ],
      ),
    );
  }

  Widget _bottomBar() {
    final theme = Theme.of(context);
    return Material(
      elevation: 3,
      color: theme.colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Total', style: theme.textTheme.bodySmall),
                Text(
                  formatRupees(_cart.total),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const Spacer(),
            OutlinedButton(
              onPressed: _openPicker,
              child: const Text('Add more'),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: _checkout, child: const Text('Checkout')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _open,
      // Built again on every switch, so it follows the selected cart.
      builder: (context, _) => ListenableBuilder(
        listenable: _cart,
        builder: (context, _) {
          final items = _cart.items;
          return Scaffold(
            appBar: AppBar(
              title: const Text('Billing'),
              actions: [
                if (items.isNotEmpty || _open.bills.length > 1)
                  IconButton(
                    tooltip: 'Cancel bill',
                    icon: const Icon(Icons.delete_sweep_outlined),
                    onPressed: _confirmClear,
                  ),
              ],
            ),
            bottomNavigationBar: items.isEmpty ? null : _bottomBar(),
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  children: [
                    _billRow(),
                    Expanded(
                      child: items.isEmpty
                          ? _emptyState()
                          : ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: items.length,
                              separatorBuilder: (context, index) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) =>
                                  _line(items[index]),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
