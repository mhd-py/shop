import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../data/customer_repository.dart';
import '../../data/database.dart';
import '../../data/ledger_repository.dart';
import '../../data/settings_repository.dart';
import '../../data/tables/ledger_entries.dart';
import '../billing/payment_panels.dart';

enum SettleMode { partial, full }

String _methodName(LedgerMethod m) => m == LedgerMethod.cash ? 'Cash' : 'UPI';

/// Receive a payment (any amount up to the balance) or settle in full,
/// paid by Cash or UPI.
class SettlePage extends StatefulWidget {
  const SettlePage({
    super.key,
    required this.mode,
    required this.customer,
    required this.ledger,
    required this.settings,
  });
  final SettleMode mode;
  final Customer customer;
  final LedgerRepository ledger;
  final SettingsRepository settings;

  @override
  State<SettlePage> createState() => _SettlePageState();
}

class _SettlePageState extends State<SettlePage> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _received = TextEditingController();
  LedgerMethod _method = LedgerMethod.cash;
  bool _busy = false;
  bool _saved = false;
  String? _error;
  int _paidPaise = 0;
  int _receivedAtSave = 0;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _received.dispose();
    super.dispose();
  }

  bool get _full => widget.mode == SettleMode.full;
  int get _before => widget.customer.balancePaise;
  int get _pay => _full ? _before : (parseRupees(_amount.text) ?? 0);
  bool get _amountOk => _pay > 0 && _pay <= _before;
  int get _receivedPaise => parseRupees(_received.text) ?? 0;

  bool get _canConfirm =>
      !_busy &&
      _amountOk &&
      (_method == LedgerMethod.upi || _receivedPaise >= _pay);

  String get _confirmLabel => _busy
      ? 'Saving...'
      : _method == LedgerMethod.cash
          ? 'Confirm payment'
          : 'Payment received';

  String? get _amountError {
    if (_full || _amount.text.trim().isEmpty) return null;
    final p = parseRupees(_amount.text);
    if (p == null || p <= 0) return 'Enter an amount above zero';
    if (p > _before) return 'More than the ${formatRupees(_before)} owed';
    return null;
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final pay = _pay;
    final received = _receivedPaise;
    try {
      if (_full) {
        await widget.ledger.settleFull(widget.customer.id,
            note: _note.text, method: _method);
      } else {
        await widget.ledger.receivePayment(widget.customer.id, pay,
            note: _note.text, method: _method);
      }
      if (mounted) {
        setState(() {
          _saved = true;
          _paidPaise = pay;
          _receivedAtSave = received;
        });
      }
    } on CustomerException catch (e) {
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

  Widget _summary() {
    final ok = _amountOk;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          _row('Balance before', formatRupees(_before)),
          _row('Paying now', ok ? formatRupees(_pay) : '—'),
          _row('Balance remaining', formatRupees(ok ? _before - _pay : _before),
              big: true),
        ]),
      ),
    );
  }

  Widget _methodPanel() {
    if (!_amountOk) {
      return Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('Enter the amount to continue.',
              style: Theme.of(context).textTheme.bodyMedium),
        ),
      );
    }
    return _method == LedgerMethod.cash
        ? CashPanel(
            controller: _received,
            totalPaise: _pay,
            autofocus: _full,
            onChanged: () => setState(() {}),
          )
        : UpiPanel(settings: widget.settings, totalPaise: _pay);
  }

  Widget _formView() {
    final theme = Theme.of(context);
    return ListView(
      children: [
        _summary(),
        const SizedBox(height: 16),
        if (!_full) ...[
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Amount',
              prefixText: '₹ ',
              border: const OutlineInputBorder(),
              errorText: _amountError,
            ),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _note,
          decoration: const InputDecoration(
            labelText: 'Note (optional)',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        SegmentedButton<LedgerMethod>(
          segments: const [
            ButtonSegment(
                value: LedgerMethod.cash,
                icon: Icon(Icons.payments_outlined),
                label: Text('Cash')),
            ButtonSegment(
                value: LedgerMethod.upi,
                icon: Icon(Icons.qr_code_2),
                label: Text('UPI')),
          ],
          selected: {_method},
          onSelectionChanged: (s) => setState(() {
            _method = s.first;
            _error = null;
          }),
        ),
        const SizedBox(height: 16),
        _methodPanel(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_error!,
                style: TextStyle(color: theme.colorScheme.error)),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _canConfirm ? _confirm : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(_confirmLabel),
          ),
        ),
      ],
    );
  }

  Widget _savedView() {
    final theme = Theme.of(context);
    final after = _before - _paidPaise;
    final change = _receivedAtSave - _paidPaise;
    return ListView(
      children: [
        Center(
          child: Icon(Icons.check_circle,
              size: 72, color: theme.colorScheme.primary),
        ),
        const SizedBox(height: 12),
        Center(
            child: Text('Payment saved', style: theme.textTheme.headlineSmall)),
        Center(child: Text(widget.customer.name)),
        const SizedBox(height: 24),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              _row('Balance before', formatRupees(_before)),
              _row('Paid now', formatRupees(_paidPaise)),
              _row('Paid by', _methodName(_method)),
              if (_method == LedgerMethod.cash) ...[
                _row('Received', formatRupees(_receivedAtSave)),
                _row('Change to return',
                    formatRupees(change < 0 ? 0 : change)),
              ],
              _row('Balance remaining', formatRupees(after), big: true),
            ]),
          ),
        ),
        if (after == 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Center(
                child: Text('Fully settled',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(color: Colors.green.shade700))),
          ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Done'),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_saved
            ? 'Done'
            : _full
                ? 'Settle in full'
                : 'Receive payment'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _saved ? _savedView() : _formView(),
          ),
        ),
      ),
    );
  }
}
