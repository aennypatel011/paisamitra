import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'data.dart';

const incomeColor = Color(0xFF16A34A);
const expenseColor = Color(0xFFEF4444);

/// Data badalte hi screen apne aap refresh hoti hai.
class Reloading<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext, T) builder;
  const Reloading({super.key, required this.load, required this.builder});
  @override
  State<Reloading<T>> createState() => _ReloadingState<T>();
}

class _ReloadingState<T> extends State<Reloading<T>> {
  late Future<T> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.load();
    dataChanged.addListener(_reload);
  }

  void _reload() => setState(() => _future = widget.load());

  @override
  void dispose() {
    dataChanged.removeListener(_reload);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Data load nahi hua. Dobara koshish karein.\n${snap.error}',
                  textAlign: TextAlign.center),
            ),
          );
        }
        if (snap.hasData) return widget.builder(context, snap.data as T);
        return const Center(child: CircularProgressIndicator());
      },
    );
  }
}

class _Empty extends StatelessWidget {
  final String text;
  const _Empty(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.outline)),
        ),
      );
}

// ---------------- Shell ----------------

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _tab, children: const [
        DashboardScreen(),
        TransactionsScreen(),
        AccountsScreen(),
      ]),
      floatingActionButton: _tab == 2
          ? null
          : FloatingActionButton.extended(
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const TxnFormScreen())),
              icon: const Icon(Icons.add),
              label: const Text('Add'),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard),
              label: 'Dashboard'),
          NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Transactions'),
          NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet),
              label: 'Accounts'),
        ],
      ),
    );
  }
}

// ---------------- Dashboard ----------------

class _DashData {
  final List<Account> accounts;
  final MonthSummary summary;
  final List<Txn> recent;
  _DashData(this.accounts, this.summary, this.recent);
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _hidden = false;

  String _amt(int p) => _hidden ? '₹ ••••' : rupees(p);

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(
        title: const Text('PaisaMitra'),
        actions: [
          IconButton(
            tooltip: _hidden ? 'Balance dikhayein' : 'Balance chhupayein',
            icon: Icon(_hidden ? Icons.visibility_off : Icons.visibility),
            onPressed: () => setState(() => _hidden = !_hidden),
          ),
        ],
      ),
      body: Reloading<_DashData>(
        key: ValueKey(_month),
        load: () async => _DashData(await Db.accounts(),
            await Db.monthSummary(_month), await Db.txns(limit: 5)),
        builder: (context, d) {
          final balance = d.accounts
              .where((a) => !a.isCredit)
              .fold<int>(0, (s, a) => s + a.balancePaise);
          final creditDue = d.accounts
              .where((a) => a.isCredit)
              .fold<int>(0, (s, a) => s - a.balancePaise);
          final s = d.summary;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              Card(
                color: const Color(0xFF101828),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Total Balance',
                          style: TextStyle(color: Colors.white70)),
                      const SizedBox(height: 6),
                      Text(_amt(balance),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.bold)),
                      if (creditDue > 0) ...[
                        const SizedBox(height: 6),
                        Text('Credit card due: ${_amt(creditDue)}',
                            style: const TextStyle(color: Color(0xFFF59E0B))),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => setState(() =>
                      _month = DateTime(_month.year, _month.month - 1)),
                ),
                Expanded(
                  child: Text(DateFormat('MMMM yyyy').format(_month),
                      textAlign: TextAlign.center, style: titleStyle),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => setState(() =>
                      _month = DateTime(_month.year, _month.month + 1)),
                ),
              ]),
              Row(children: [
                Expanded(
                    child: _StatCard('Income', _amt(s.incomePaise), incomeColor)),
                const SizedBox(width: 8),
                Expanded(
                    child: _StatCard('Expense', _amt(s.expensePaise), expenseColor)),
                const SizedBox(width: 8),
                Expanded(
                    child: _StatCard(
                        'Savings',
                        _amt(s.incomePaise - s.expensePaise),
                        Theme.of(context).colorScheme.primary)),
              ]),
              const SizedBox(height: 20),
              Text('Category-wise kharcha', style: titleStyle),
              const SizedBox(height: 8),
              if (s.byCategory.isEmpty)
                const _Empty('Is mahine koi expense nahi hai')
              else
                ...s.byCategory.map((e) => _CategoryBar(
                    e.key, e.value, s.expensePaise, _amt(e.value))),
              const SizedBox(height: 20),
              Text('Recent transactions', style: titleStyle),
              if (d.recent.isEmpty)
                const _Empty('Abhi tak koi transaction nahi.\n"Add" dabakar shuru karein.')
              else
                ...d.recent.map((t) => TxnTile(t)),
            ],
          );
        },
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label, value;
  final Color color;
  const _StatCard(this.label, this.value, this.color);
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelMedium),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value,
                    style: TextStyle(
                        color: color, fontWeight: FontWeight.w700, fontSize: 16)),
              ),
            ],
          ),
        ),
      );
}

class _CategoryBar extends StatelessWidget {
  final String name, label;
  final int value, total;
  const _CategoryBar(this.name, this.value, this.total, this.label);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text(name, overflow: TextOverflow.ellipsis)),
            Text(label),
          ]),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: total == 0 ? 0 : value / total,
            color: expenseColor,
            minHeight: 6,
            borderRadius: BorderRadius.circular(4),
          ),
        ]),
      );
}

class TxnTile extends StatelessWidget {
  final Txn t;
  const TxnTile(this.t, {super.key});

  @override
  Widget build(BuildContext context) {
    final (icon, color, sign) = switch (t.type) {
      'income' => (Icons.south_west, incomeColor, '+'),
      'expense' => (Icons.north_east, expenseColor, '−'),
      _ => (Icons.swap_horiz, Colors.blueGrey, ''),
    };
    final title =
        t.type == 'transfer' ? 'Transfer' : (t.categoryName ?? 'Uncategorized');
    final from = t.type == 'transfer'
        ? '${t.accountName} → ${t.toAccountName}'
        : (t.accountName ?? '');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.12),
        child: Icon(icon, color: color),
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [from, DateFormat('d MMM, h:mm a').format(t.date), if (t.note.isNotEmpty) t.note]
            .join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text('$sign${rupees(t.amountPaise)}',
          style: TextStyle(color: color, fontWeight: FontWeight.w600)),
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => TxnFormScreen(existing: t))),
    );
  }
}

// ---------------- Transactions ----------------

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});
  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Transactions'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search: note, category, account, amount',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onSubmitted: (v) => setState(() => _q = v),
              onChanged: (v) {
                if (v.isEmpty) setState(() => _q = '');
              },
            ),
          ),
        ),
      ),
      body: Reloading<List<Txn>>(
        key: ValueKey(_q),
        load: () => Db.txns(query: _q, limit: 500),
        builder: (context, list) {
          if (list.isEmpty) {
            return _Empty(_q.isEmpty ? 'Koi transaction nahi' : 'Kuch nahi mila');
          }
          final items = <Widget>[];
          String? lastDay;
          for (final t in list) {
            final day = DateFormat('EEE, d MMM yyyy').format(t.date);
            if (day != lastDay) {
              items.add(Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 4),
                child: Text(day, style: Theme.of(context).textTheme.labelLarge),
              ));
              lastDay = day;
            }
            items.add(TxnTile(t));
          }
          return ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96), children: items);
        },
      ),
    );
  }
}

// ---------------- Accounts ----------------

IconData _accIcon(String type) => switch (type) {
      'cash' => Icons.payments_outlined,
      'credit_card' => Icons.credit_card,
      'wallet' => Icons.account_balance_wallet_outlined,
      _ => Icons.account_balance_outlined,
    };

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  Future<void> _delete(BuildContext context, Account a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('"${a.name}" delete karein?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    final done = await Db.deleteAccount(a.id);
    if (!done && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Is account mein transactions hain. Pehle unhe delete karein.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Accounts'), actions: [
        IconButton(
          tooltip: 'Account jodein',
          icon: const Icon(Icons.add),
          onPressed: () => showDialog(
              context: context, builder: (_) => const _AddAccountDialog()),
        ),
      ]),
      body: Reloading<List<Account>>(
        load: Db.accounts,
        builder: (context, accs) {
          if (accs.isEmpty) return const _Empty('Koi account nahi. + dabakar jodein.');
          return ListView(
            children: [
              for (final a in accs)
                ListTile(
                  leading: Icon(_accIcon(a.type)),
                  title: Text(a.name),
                  subtitle: Text(accountTypes[a.type] ?? a.type),
                  trailing: Text(
                    a.isCredit ? 'Due ${rupees(-a.balancePaise)}' : rupees(a.balancePaise),
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: a.balancePaise < 0 ? expenseColor : null),
                  ),
                  onLongPress: () => _delete(context, a),
                ),
              const _Empty('Delete karne ke liye account par long-press karein'),
            ],
          );
        },
      ),
    );
  }
}

class _AddAccountDialog extends StatefulWidget {
  const _AddAccountDialog();
  @override
  State<_AddAccountDialog> createState() => _AddAccountDialogState();
}

class _AddAccountDialogState extends State<_AddAccountDialog> {
  final _name = TextEditingController();
  final _opening = TextEditingController();
  String _type = 'savings';
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _opening.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final opening = _opening.text.trim().isEmpty ? 0 : parsePaise(_opening.text);
    if (name.isEmpty) return setState(() => _error = 'Account ka naam likhiye');
    if (opening == null) return setState(() => _error = 'Amount sahi nahi hai');
    setState(() => _saving = true);
    // Credit card ka outstanding negative balance ke roop mein store hota hai.
    await Db.addAccount(name, _type, _type == 'credit_card' ? -opening : opening);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Naya account'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Naam (jaise SBI Savings)'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _type,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Type'),
            items: accountTypes.entries
                .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                .toList(),
            onChanged: (v) => setState(() => _type = v ?? 'savings'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _opening,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: _type == 'credit_card' ? 'Abhi ka outstanding due' : 'Opening balance',
              prefixText: '₹ ',
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: const TextStyle(color: expenseColor)),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Save')),
      ],
    );
  }
}

// ---------------- Add / Edit Transaction ----------------

class TxnFormScreen extends StatefulWidget {
  final Txn? existing;
  const TxnFormScreen({super.key, this.existing});
  @override
  State<TxnFormScreen> createState() => _TxnFormScreenState();
}

class _TxnFormScreenState extends State<TxnFormScreen> {
  late final String _id = widget.existing?.id ?? newId();
  late String _type = widget.existing?.type ?? 'expense';
  late final _amount = TextEditingController(
      text: widget.existing == null
          ? ''
          : (widget.existing!.amountPaise / 100).toStringAsFixed(2));
  late final _note = TextEditingController(text: widget.existing?.note ?? '');
  late DateTime _date = widget.existing?.date ?? DateTime.now();
  String? _accountId, _toAccountId, _categoryId;
  List<Account> _accounts = [];
  Map<String, List<Category>> _cats = {};
  bool _loading = true, _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _accountId = e?.accountId;
    _toAccountId = e?.toAccountId;
    _categoryId = e?.categoryId;
    _load();
  }

  Future<void> _load() async {
    final accs = await Db.accounts();
    final inc = await Db.categories('income');
    final exp = await Db.categories('expense');
    if (!mounted) return;
    setState(() {
      _accounts = accs;
      _cats = {'income': inc, 'expense': exp};
      _accountId ??= accs.isNotEmpty ? accs.first.id : null;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(_date));
    if (!mounted) return;
    setState(() => _date = DateTime(d.year, d.month, d.day,
        t?.hour ?? _date.hour, t?.minute ?? _date.minute));
  }

  Future<void> _save() async {
    if (_saving) return;
    final paise = parsePaise(_amount.text);
    String? err;
    if (paise == null || paise == 0) {
      err = 'Sahi amount daaliye (jaise 250 ya 99.50)';
    } else if (_accountId == null) {
      err = 'Account chuniye';
    } else if (_type == 'transfer' &&
        (_toAccountId == null || _toAccountId == _accountId)) {
      err = 'Transfer ke liye alag "To" account chuniye';
    } else if (_type != 'transfer' && _categoryId == null) {
      err = 'Category chuniye';
    }
    if (err != null) return setState(() => _error = err);

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await Db.saveTxn(
        id: _id,
        isEdit: widget.existing != null,
        type: _type,
        amountPaise: paise!,
        accountId: _accountId!,
        toAccountId: _toAccountId,
        categoryId: _categoryId,
        date: _date,
        note: _note.text,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Save nahi hua: $e';
        });
      }
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Transaction delete karein?'),
        content: const Text('Yeh transaction hat jayega aur sabhi balance aur reports update ho jayenge.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await Db.deleteTxn(_id);
    if (mounted) Navigator.pop(context);
  }

  Widget _dropdown({
    required String label,
    required String? value,
    required Map<String, String> items,
    required ValueChanged<String?> onChanged,
  }) {
    final v = items.containsKey(value) ? value : null;
    return DropdownButtonFormField<String>(
      key: ValueKey('$label-$_type-$v-${items.length}'),
      initialValue: v,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      items: items.entries
          .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
          .toList(),
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? 'Edit transaction' : 'Naya transaction'),
        actions: [
          if (isEdit)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: _saving ? null : _delete,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'expense', label: Text('Expense'), icon: Icon(Icons.north_east)),
                    ButtonSegment(value: 'income', label: Text('Income'), icon: Icon(Icons.south_west)),
                    ButtonSegment(value: 'transfer', label: Text('Transfer'), icon: Icon(Icons.swap_horiz)),
                  ],
                  selected: {_type},
                  onSelectionChanged: (s) => setState(() {
                    _type = s.first;
                    _categoryId = null;
                    _toAccountId = null;
                  }),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _amount,
                  autofocus: !isEdit,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
                  decoration: const InputDecoration(
                      labelText: 'Amount', prefixText: '₹ ', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                _dropdown(
                  label: _type == 'transfer' ? 'From account' : 'Account',
                  value: _accountId,
                  items: {for (final a in _accounts) a.id: a.name},
                  onChanged: (v) => setState(() => _accountId = v),
                ),
                const SizedBox(height: 12),
                if (_type == 'transfer')
                  _dropdown(
                    label: 'To account',
                    value: _toAccountId,
                    items: {
                      for (final a in _accounts)
                        if (a.id != _accountId) a.id: a.name
                    },
                    onChanged: (v) => setState(() => _toAccountId = v),
                  )
                else
                  _dropdown(
                    label: 'Category',
                    value: _categoryId,
                    items: {
                      for (final c in _cats[_type] ?? const <Category>[]) c.id: c.name
                    },
                    onChanged: (v) => setState(() => _categoryId = v),
                  ),
                const SizedBox(height: 12),
                ListTile(
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: Theme.of(context).colorScheme.outline),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  leading: const Icon(Icons.event),
                  title: Text(DateFormat('d MMM yyyy, h:mm a').format(_date)),
                  onTap: _pickDate,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _note,
                  maxLength: 200,
                  decoration: const InputDecoration(
                      labelText: 'Note (optional)', border: OutlineInputBorder()),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_error!, style: const TextStyle(color: expenseColor)),
                  ),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  child: _saving
                      ? const SizedBox(
                          height: 20, width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(isEdit ? 'Update' : 'Save'),
                ),
              ],
            ),
    );
  }
}
