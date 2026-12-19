import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../data/customer_repository.dart';
import '../../data/database.dart';
import '../../data/bill_repository.dart';
import '../../data/ledger_repository.dart';
import '../../data/overdue_repository.dart';
import '../../data/settings_repository.dart';
import '../../data/statement_repository.dart';
import '../../data/tables/ledger_entries.dart';
import '../billing/bill_view_page.dart';
import 'remind_sheet.dart';
import 'settle_page.dart';
import 'statement_sheet.dart';

class _AmountResult {
  const _AmountResult(this.paise, this.note);
  final int paise;
  final String? note;
}

String _formatDate(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  final ap = d.hour >= 12 ? 'PM' : 'AM';
  return '${d.day}/${d.month}/${d.year}  $h:$m $ap';
}

class CustomerDetailPage extends StatefulWidget {
  const CustomerDetailPage({
    super.key,
    required this.customerId,
    required this.ledger,
    required this.bills,
    required this.settings,
    required this.overdue,
  });
  final int customerId;
  final LedgerRepository ledger;
  final BillRepository bills;
  final SettingsRepository settings;
  final OverdueRepository overdue;

  @override
  State<CustomerDetailPage> createState() => _CustomerDetailPageState();
}

class _CustomerDetailPageState extends State<CustomerDetailPage> {
  late final Stream<Customer?> _customer =
      widget.ledger.watchCustomer(widget.customerId);
  late final Stream<List<LedgerEntry>> _history =
      widget.ledger.watchHistory(widget.customerId);

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) _toast(done);
    } on CustomerException catch (e) {
      if (mounted) _toast(e.message);
    }
  }

  Future<_AmountResult?> _askAmount(String title, {int? maxPaise}) =>
      showDialog<_AmountResult>(
        context: context,
        builder: (_) => _AmountDialog(title: title, maxPaise: maxPaise),
      );

  Future<void> _addCredit() async {
    final r = await _askAmount('Add credit');
    if (r == null) return;
    await _run(
      () => widget.ledger.addCredit(widget.customerId, r.paise, note: r.note),
      'Credit added',
    );
  }

  Future<void> _openSettle(Customer c, SettleMode mode) async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => SettlePage(
          mode: mode,
          customer: c,
          ledger: widget.ledger,
          settings: widget.settings,
        ),
      ),
    );
  }

  Future<void> _receivePayment(Customer c) =>
      _openSettle(c, SettleMode.partial);

  Future<void> _settle(Customer c) => _openSettle(c, SettleMode.full);

  Future<void> _remind(Customer c) => showReminder(
        context,
        customer: c,
        settings: widget.settings,
        overdue: widget.overdue,
      );

  Future<void> _statement(Customer c) => showStatementSheet(
        context,
        customer: c,
        statements: StatementRepository(widget.settings.database),
        settings: widget.settings,
        overdue: widget.overdue,
      );

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Customer?>(
      stream: _customer,
      builder: (context, snap) {
        final c = snap.data;
        return Scaffold(
          appBar: AppBar(title: Text(c?.name ?? 'Customer')),
          body: c == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    _Header(
                      customer: c,
                      onCredit: _addCredit,
                      onPayment: () => _receivePayment(c),
                      onSettle: () => _settle(c),
                      onRemind: () => _remind(c),
                      onStatement: () => _statement(c),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('History',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ),
                    Expanded(
                      child: StreamBuilder<List<LedgerEntry>>(
                        stream: _history,
                        builder: (context, h) {
                          final list = h.data ?? const <LedgerEntry>[];
                          if (list.isEmpty) {
                            return const Center(
                                child: Text('No transactions yet'));
                          }
                          return ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: list.length,
                            itemBuilder: (_, i) {
                              final e = list[i];
                              final billId = e.billId;
                              return _EntryTile(
                                entry: e,
                                onTap: billId == null
                                    ? null
                                    : () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => BillViewPage(
                                              bills: widget.bills,
                                              billId: billId,
                                            ),
                                          ),
                                        ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.customer,
    required this.onCredit,
    required this.onPayment,
    required this.onSettle,
    required this.onRemind,
    required this.onStatement,
  });
  final Customer customer;
  final VoidCallback onCredit;
  final VoidCallback onPayment;
  final VoidCallback onSettle;
  final VoidCallback onRemind;
  final VoidCallback onStatement;

  @override
  Widget build(BuildContext context) {
    final owes = customer.balancePaise > 0;
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text('+91 ${customer.phone}'),
            const SizedBox(height: 8),
            Text(
              formatRupees(customer.balancePaise),
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w700,
                color: owes ? Colors.red.shade700 : Colors.green.shade700,
              ),
            ),
            Text(owes ? 'Outstanding balance' : 'Settled'),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: onCredit,
                  icon: const Icon(Icons.add),
                  label: const Text('Add credit'),
                ),
                if (owes)
                  FilledButton.icon(
                    onPressed: onPayment,
                    icon: const Icon(Icons.payments_outlined),
                    label: const Text('Receive payment'),
                  ),
                if (owes)
                  FilledButton.tonalIcon(
                    onPressed: onSettle,
                    icon: const Icon(Icons.done_all),
                    label: const Text('Settle in full'),
                  ),
                if (owes)
                  OutlinedButton.icon(
                    onPressed: onRemind,
                    icon: const Icon(Icons.chat_outlined),
                    label: const Text('Send reminder'),
                  ),
                if (owes)
                  OutlinedButton.icon(
                    onPressed: onStatement,
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: const Text('Statement PDF'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, this.onTap});
  final LedgerEntry entry;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final credit = entry.type == LedgerType.credit;
    final label = switch (entry.type) {
      LedgerType.credit => 'Credit given',
      LedgerType.partialPayment => 'Partial payment',
      LedgerType.fullPayment => 'Full payment',
      LedgerType.billReturn => 'Bill cancelled / returned',
    };
    final color = credit ? Colors.red.shade700 : Colors.green.shade700;
    final note = entry.note;
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: onTap,
        leading: Icon(credit ? Icons.arrow_upward : Icons.arrow_downward,
            color: color),
        title: Row(children: [
          Text(entry.method == null
              ? label
              : '$label · ${entry.method == LedgerMethod.cash ? 'Cash' : 'UPI'}'),
          if (onTap != null) ...[
            const SizedBox(width: 6),
            const Icon(Icons.receipt_long_outlined, size: 16),
          ],
        ]),
        subtitle: Text([
          _formatDate(entry.createdAt),
          ?note,
        ].join('\n')),
        isThreeLine: note != null,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${credit ? '+' : '−'}${formatRupees(entry.amountPaise)}',
              style: TextStyle(fontWeight: FontWeight.w600, color: color),
            ),
            Text('Bal ${formatRupees(entry.balanceAfterPaise)}',
                style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _AmountDialog extends StatefulWidget {
  const _AmountDialog({required this.title, this.maxPaise});
  final String title;
  final int? maxPaise;

  @override
  State<_AmountDialog> createState() => _AmountDialogState();
}

class _AmountDialogState extends State<_AmountDialog> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  String? _validate(String? v) {
    final p = parseRupees(v ?? '');
    if (p == null || p <= 0) return 'Enter an amount above zero';
    if (widget.maxPaise != null && p > widget.maxPaise!) {
      return 'More than the ${formatRupees(widget.maxPaise!)} owed';
    }
    return null;
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
        context, _AmountResult(parseRupees(_amount.text)!, _note.text));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _amount,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration:
                  const InputDecoration(labelText: 'Amount', prefixText: '₹ '),
              validator: _validate,
            ),
            TextFormField(
              controller: _note,
              decoration:
                  const InputDecoration(labelText: 'Note (optional)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}