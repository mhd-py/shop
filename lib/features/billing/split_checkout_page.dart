import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../data/bill_repository.dart';
import '../../data/database.dart';
import '../../data/settings_repository.dart';
import '../../data/tables/bills.dart';
import 'cart.dart';
import 'payment_panels.dart';

/// Pay one bill part in cash and the rest by UPI.
class SplitCheckoutPage extends StatefulWidget {
  const SplitCheckoutPage({
    super.key,
    required this.bills,
    required this.cart,
    required this.settings,
  });
  final BillRepository bills;
  final CartController cart;
  final SettingsRepository settings;

  @override
  State<SplitCheckoutPage> createState() => _SplitCheckoutPageState();
}

class _SplitCheckoutPageState extends State<SplitCheckoutPage> {
  final _cashCtl = TextEditingController();
  final _discountCtl = TextEditingController();
  late final int _subtotal = widget.cart.total;
  late final List<CartLine> _lines = widget.cart.toLines();
  bool _busy = false;
  String? _error;
  Bill? _saved;

  @override
  void dispose() {
    _cashCtl.dispose();
    _discountCtl.dispose();
    super.dispose();
  }

  int get _discount => parseRupees(_discountCtl.text) ?? 0;
  bool get _discountOk => _discount >= 0 && _discount < _subtotal;
  int get _total => _discountOk ? _subtotal - _discount : _subtotal;
  int get _cash => parseRupees(_cashCtl.text) ?? 0;
  int get _upi => _total - _cash;
  bool get _canConfirm => !_busy && _discountOk && _cash > 0 && _upi > 0;

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bill = await widget.bills.checkout(
        method: PaymentMethod.split,
        lines: _lines,
        discountPaise: _discountOk ? _discount : 0,
        cashPaise: _cash,
        upiPaise: _upi,
      );
      widget.cart.clear();
      if (mounted) setState(() => _saved = bill);
    } on BillException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _row(String label, String value, {bool big = false}) {
    final t = Theme.of(context).textTheme;
    final style = big
        ? t.titleLarge?.copyWith(fontWeight: FontWeight.w700)
        : t.titleMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(child: Text(label, style: style)),
        Text(value, style: style),
      ]),
    );
  }

  Widget _savedView() {
    final theme = Theme.of(context);
    final b = _saved!;
    return ListView(children: [
      Center(
          child: Icon(Icons.check_circle,
              size: 72, color: theme.colorScheme.primary)),
      const SizedBox(height: 12),
      Center(child: Text('Bill saved', style: theme.textTheme.headlineSmall)),
      Center(child: Text('Bill ${b.billNumber}')),
      const SizedBox(height: 24),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            if (b.discountPaise > 0) ...[
              _row('Subtotal', formatRupees(b.totalPaise + b.discountPaise)),
              _row('Discount', '- ${formatRupees(b.discountPaise)}'),
            ],
            _row('Total', formatRupees(b.totalPaise)),
            _row('Cash', formatRupees(b.cashPaise)),
            _row('UPI', formatRupees(b.upiPaise), big: true),
          ]),
        ),
      ),
      const SizedBox(height: 24),
      FilledButton(
        onPressed: () => Navigator.pop(context, true),
        child: const Text('Done'),
      ),
    ]);
  }

  Widget _payView() {
    final theme = Theme.of(context);
    final showUpi = _cash > 0 && _upi > 0;
    return ListView(children: [
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            if (_discountOk && _discount > 0) ...[
              _row('Subtotal', formatRupees(_subtotal)),
              _row('Discount', '- ${formatRupees(_discount)}'),
            ],
            _row('Total payable', formatRupees(_total), big: true),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _discountCtl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: 'Discount (optional)',
          prefixText: '₹ ',
          border: const OutlineInputBorder(),
          errorText: _discountOk
              ? null
              : 'Must be less than ${formatRupees(_subtotal)}',
        ),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _cashCtl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
          labelText: 'Cash part',
          prefixText: '₹ ',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: _cash <= 0
              ? _row('UPI part', '—', big: true)
              : _upi > 0
                  ? _row('UPI part', formatRupees(_upi), big: true)
                  : _row('Cash is too high', 'Max ${formatRupees(_total - 1)}',
                      big: true),
        ),
      ),
      if (showUpi) ...[
        const SizedBox(height: 16),
        UpiPanel(settings: widget.settings, totalPaise: _upi),
      ],
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child:
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _canConfirm ? _confirm : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(_busy ? 'Saving...' : 'Cash received, UPI received'),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _saved == null,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_saved == null ? 'Split payment' : 'Done'),
          automaticallyImplyLeading: _saved == null,
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _saved == null ? _payView() : _savedView(),
            ),
          ),
        ),
      ),
    );
  }
}
