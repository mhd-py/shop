import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart'
    as picker;
import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../data/bill_repository.dart';
import '../../data/customer_repository.dart';
import '../../data/database.dart';
import '../../data/ledger_repository.dart';
import '../../data/overdue_repository.dart';
import '../../data/settings_repository.dart';
import 'customer_detail_page.dart';
import 'remind_sheet.dart';

class KhataScreen extends StatefulWidget {
  const KhataScreen(
      {super.key,
      required this.repo,
      required this.ledger,
      required this.bills,
      required this.settings,
      required this.overdue});
  final CustomerRepository repo;
  final LedgerRepository ledger;
  final BillRepository bills;
  final SettingsRepository settings;
  final OverdueRepository overdue;

  @override
  State<KhataScreen> createState() => _KhataScreenState();
}

class _KhataScreenState extends State<KhataScreen> {
  late final Stream<List<Customer>> _customers = widget.repo.watchAll();
  final _search = TextEditingController();
  late final Stream<List<OverdueItem>> _overdue = widget.overdue.watch();
  bool _overdueView = false;
  String _filter = 'all';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openForm({Customer? customer}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _CustomerDialog(
        customer: customer,
        onSave: (name, phone) async {
          try {
            if (customer == null) {
              await widget.repo.add(name, phone);
            } else {
              await widget.repo.update(customer.id, name, phone);
            }
            return null;
          } on CustomerException catch (e) {
            return e.message;
          }
        },
      ),
    );
    if (saved == true && mounted) {
      _toast(customer == null ? 'Customer added' : 'Customer updated');
    }
  }

  void _openDetail(Customer c) => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CustomerDetailPage(
            customerId: c.id,
            ledger: widget.ledger,
            bills: widget.bills,
            settings: widget.settings,
            overdue: widget.overdue,
          ),
        ),
      );

  Future<void> _remind(Customer c) => showReminder(
        context,
        customer: c,
        settings: widget.settings,
        overdue: widget.overdue,
      );

  Widget _viewToggle() {
    const steps = [
      ('all', 'All overdue'),
      ('days', '7+ days'),
      ('amount', 'Above ₹650'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment<bool>(
                    value: false, label: Text('All customers')),
                ButtonSegment<bool>(
                    value: true,
                    icon: Icon(Icons.notifications_active_outlined),
                    label: Text('Overdue')),
              ],
              selected: {_overdueView},
              onSelectionChanged: (s) =>
                  setState(() => _overdueView = s.first),
            ),
          ),
          if (_overdueView)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final s in steps)
                    ChoiceChip(
                      label: Text(s.$2),
                      selected: _filter == s.$1,
                      onSelected: (_) => setState(() => _filter = s.$1),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _overdueList() {
    return StreamBuilder<List<OverdueItem>>(
      stream: _overdue,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final q = _search.text.trim().toLowerCase();
        final all = snap.data!;
        final list = all
            .where((o) =>
                o.isOverdue &&
                (_filter != 'days' || o.isLate) &&
                (_filter != 'amount' || o.isBig) &&
                (q.isEmpty ||
                    o.customer.name.toLowerCase().contains(q) ||
                    o.customer.phone.contains(q)))
            .toList();
        if (list.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                all.any((o) => o.isOverdue)
                    ? 'No one matches this filter'
                    : 'Nobody is overdue right now',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
          itemCount: list.length,
          itemBuilder: (_, i) => _OverdueTile(
            item: list[i],
            onTap: () => _openDetail(list[i].customer),
            onRemind: () => _remind(list[i].customer),
          ),
        );
      },
    );
  }

  Future<void> _delete(Customer c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete customer?'),
        content: Text('Delete ${c.name} (${c.phone})? This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.repo.delete(c.id);
      if (mounted) _toast('Customer deleted');
    } on CustomerException catch (e) {
      if (mounted) _toast(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.person_add),
        label: const Text('Add customer'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search name or phone',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          _viewToggle(),
          Expanded(
            child: _overdueView
                ? _overdueList()
                : StreamBuilder<List<Customer>>(
              stream: _customers,
              builder: (context, snap) {
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final q = _search.text.trim().toLowerCase();
                final list = snap.data!
                    .where((c) =>
                        q.isEmpty ||
                        c.name.toLowerCase().contains(q) ||
                        c.phone.contains(q))
                    .toList();
                if (list.isEmpty) {
                  return Center(
                    child: Text(snap.data!.isEmpty
                        ? 'No customers yet'
                        : 'No matching customers'),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                  itemCount: list.length,
                  itemBuilder: (_, i) => _CustomerTile(
                    customer: list[i],
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CustomerDetailPage(
                          customerId: list[i].id,
                          ledger: widget.ledger,
                          bills: widget.bills,
                          settings: widget.settings,
                          overdue: widget.overdue,
                        ),
                      ),
                    ),
                    onEdit: () => _openForm(customer: list[i]),
                    onDelete: () => _delete(list[i]),
                    onRemind: () => _remind(list[i]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CustomerTile extends StatelessWidget {
  const _CustomerTile({
    required this.customer,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    required this.onRemind,
  });
  final Customer customer;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onRemind;

  @override
  Widget build(BuildContext context) {
    final owes = customer.balancePaise > 0;
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          child: Text(customer.name.trim()[0].toUpperCase()),
        ),
        title: Text(customer.name),
        subtitle: Text(customer.phone),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatRupees(customer.balancePaise),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: owes ? Colors.red.shade700 : Colors.green.shade700,
                  ),
                ),
                Text(owes ? 'Due' : 'Settled',
                    style: const TextStyle(fontSize: 12)),
              ],
            ),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'edit') onEdit();
                if (v == 'remind') onRemind();
                if (v == 'delete') onDelete();
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('Edit')),
                if (owes)
                  const PopupMenuItem(
                      value: 'remind', child: Text('Send reminder')),
                const PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomerDialog extends StatefulWidget {
  const _CustomerDialog({this.customer, required this.onSave});
  final Customer? customer;

  /// Returns an error message, or null when saved.
  final Future<String?> Function(String name, String phone) onSave;

  @override
  State<_CustomerDialog> createState() => _CustomerDialogState();
}

class _CustomerDialogState extends State<_CustomerDialog> {
  late final _name = TextEditingController(text: widget.customer?.name);
  late final _phone = TextEditingController(text: widget.customer?.phone);
  final _formKey = GlobalKey<FormState>();
  String? _serverError;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _pickContact() async {
    try {
      final c = await picker.FlutterNativeContactPicker().selectPhoneNumber();
      if (c == null || !mounted) return;
      final numbers = c.phoneNumbers ?? const <String>[];
      final raw = c.selectedPhoneNumber ??
          (numbers.isEmpty ? null : numbers.first);
      if (raw == null) {
        setState(() => _serverError = 'That contact has no phone number');
        return;
      }
      setState(() {
        _serverError = null;
        _phone.text = CustomerRepository.normalizePhone(raw);
        final n = c.fullName?.trim();
        if (n != null && n.isNotEmpty) _name.text = n;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _serverError = 'Could not open your contacts');
      }
    }
  }

  Future<void> _submit() async {
    setState(() => _serverError = null);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final error = await widget.onSave(_name.text, _phone.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _serverError = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.customer == null ? 'Add customer' : 'Edit customer'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.customer == null && !kIsWeb) ...[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : _pickContact,
                  icon: const Icon(Icons.contacts_outlined),
                  label: const Text('Choose from contacts'),
                ),
              ),
              const SizedBox(height: 8),
            ],
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Name'),
              validator: (v) => CustomerRepository.validateName(v ?? ''),
            ),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone (10 digits)',
                prefixText: '+91 ',
              ),
              validator: (v) => CustomerRepository.validatePhone(v ?? ''),
            ),
            if (_serverError != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_serverError!,
                    style: TextStyle(color: Colors.red.shade700)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _OverdueTile extends StatelessWidget {
  const _OverdueTile({
    required this.item,
    required this.onTap,
    required this.onRemind,
  });
  final OverdueItem item;
  final VoidCallback onTap;
  final VoidCallback onRemind;

  String get _since {
    final d = item.days;
    if (d == 0) return item.neverPaid ? 'Credit given today' : 'Paid today';
    final n = d == 1 ? '1 day' : '$d days';
    return item.neverPaid ? '$n since first credit' : '$n since last payment';
  }

  String get _reminded {
    final r = item.lastReminded;
    if (r == null) return 'Not reminded yet';
    final d = OverdueRepository.daysBetween(r, DateTime.now());
    if (d <= 0) return 'Reminded today';
    if (d == 1) return 'Reminded yesterday';
    return 'Reminded $d days ago';
  }

  @override
  Widget build(BuildContext context) {
    final c = item.customer;
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Row(
                children: [
                  CircleAvatar(child: Text(c.name.trim()[0].toUpperCase())),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.name, style: theme.textTheme.titleMedium),
                        Text(c.phone),
                      ],
                    ),
                  ),
                  Text(
                    formatRupees(c.balancePaise),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Colors.red.shade700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_since,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        if (item.isBig)
                          Text('Above ₹650',
                              style: TextStyle(color: Colors.red.shade700)),
                        Text(_reminded, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: onRemind,
                    icon: const Icon(Icons.chat_outlined, size: 18),
                    label: const Text('Remind'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
