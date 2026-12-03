import 'package:material_ui/material_ui.dart';
import 'package:dead_head_cost/models/expense.dart';
import 'package:dead_head_cost/services/expense_repository.dart';
import 'package:dead_head_cost/screens/expense_form.dart';

enum ExpenseSort { dateDesc, dateAsc, amountDesc, amountAsc, titleAsc }

extension _ExpenseSortLabel on ExpenseSort {
  String get label {
    switch (this) {
      case ExpenseSort.dateDesc:
        return 'Newest first';
      case ExpenseSort.dateAsc:
        return 'Oldest first';
      case ExpenseSort.amountDesc:
        return 'Highest amount';
      case ExpenseSort.amountAsc:
        return 'Lowest amount';
      case ExpenseSort.titleAsc:
        return 'Title A–Z';
    }
  }
}

/// Full expense list with search, category filter, sorting, add/edit/delete.
class ExpenseListScreen extends StatefulWidget {
  final ExpenseRepository repository;
  final VoidCallback? onChanged;

  const ExpenseListScreen({
    super.key,
    required this.repository,
    this.onChanged,
  });

  @override
  State<ExpenseListScreen> createState() => _ExpenseListScreenState();
}

class _ExpenseListScreenState extends State<ExpenseListScreen> {
  String _query = '';
  String? _categoryFilter;
  ExpenseSort _sort = ExpenseSort.dateDesc;

  late Future<List<Expense>> _expensesFuture;
  late Future<List<Category>> _categoriesFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _expensesFuture = widget.repository.getAllExpenses();
    _categoriesFuture = widget.repository.getCategories();
    if (mounted) setState(() {});
  }

  Future<void> _openForm({Expense? expense}) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ExpenseFormScreen(repository: widget.repository, expense: expense),
      ),
    );
    if (saved == true) {
      _reload();
      widget.onChanged?.call();
    }
  }

  Future<void> _deleteExpense(Expense expense) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Expense'),
        content: Text('Delete "${expense.title}"? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.repository.deleteExpense(expense.id);
    _reload();
    widget.onChanged?.call();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Expense deleted')));
  }

  List<Expense> _applyFilters(List<Expense> all) {
    var list = all;

    if (_query.trim().isNotEmpty) {
      final q = _query.trim().toLowerCase();
      list = list
          .where(
            (e) =>
                e.title.toLowerCase().contains(q) ||
                e.notes.toLowerCase().contains(q) ||
                e.category.name.toLowerCase().contains(q) ||
                e.paymentMethod.toLowerCase().contains(q),
          )
          .toList();
    }

    if (_categoryFilter != null) {
      list = list.where((e) => e.category.name == _categoryFilter).toList();
    }

    switch (_sort) {
      case ExpenseSort.dateDesc:
        list.sort((a, b) => b.date.compareTo(a.date));
      case ExpenseSort.dateAsc:
        list.sort((a, b) => a.date.compareTo(b.date));
      case ExpenseSort.amountDesc:
        list.sort((a, b) => b.amount.compareTo(a.amount));
      case ExpenseSort.amountAsc:
        list.sort((a, b) => a.amount.compareTo(b.amount));
      case ExpenseSort.titleAsc:
        list.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
    }

    return list;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openForm(),
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search expenses',
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() => _query = ''),
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: FutureBuilder<List<Category>>(
                    future: _categoriesFuture,
                    builder: (context, snapshot) {
                      final categories = snapshot.data ?? <Category>[];
                      final items = <DropdownMenuItem<String?>>[
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('All categories'),
                        ),
                        ...categories.map(
                          (c) => DropdownMenuItem<String?>(
                            value: c.name,
                            child: Text(c.name),
                          ),
                        ),
                      ];
                      final validValues = items.map((i) => i.value).toSet();
                      final value = validValues.contains(_categoryFilter)
                          ? _categoryFilter
                          : null;
                      return DropdownButton<String?>(
                        value: value,
                        isExpanded: true,
                        items: items,
                        onChanged: (v) => setState(() => _categoryFilter = v),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                DropdownButton<ExpenseSort>(
                  value: _sort,
                  items: ExpenseSort.values
                      .map(
                        (s) => DropdownMenuItem(value: s, child: Text(s.label)),
                      )
                      .toList(),
                  onChanged: (s) {
                    if (s != null) setState(() => _sort = s);
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Expense>>(
              future: _expensesFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return _ErrorState(
                    message: '${snapshot.error}',
                    onRetry: _reload,
                  );
                }
                final filtered = _applyFilters(snapshot.data ?? []);
                if (filtered.isEmpty) {
                  return _EmptyState(
                    message: (snapshot.data ?? []).isEmpty
                        ? 'No expenses yet.\nTap + to add your first one.'
                        : 'No expenses match your filters.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final exp = filtered[index];
                    return Dismissible(
                      key: ValueKey(exp.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        color: Colors.red,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      confirmDismiss: (_) async {
                        await _deleteExpense(exp);
                        return false; // we handle removal via reload
                      },
                      child: ListTile(
                        leading: Icon(_iconForName(exp.category.icon)),
                        title: Text(exp.title),
                        subtitle: Text(
                          '${exp.formattedAmount} · ${exp.formattedDate}'
                          '${exp.category.name.isNotEmpty ? ' · ${exp.category.name}' : ''}',
                        ),
                        onTap: () => _openForm(expense: exp),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _deleteExpense(exp),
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
  }
}

IconData _iconForName(String name) {
  switch (name) {
    case 'lunch_dining':
      return Icons.lunch_dining;
    case 'directions_car':
      return Icons.directions_car;
    case 'flight_takeoff':
      return Icons.flight_takeoff;
    case 'movie':
      return Icons.movie;
    case 'computer':
      return Icons.computer;
    case 'work':
      return Icons.work;
    case 'wallet_giftcard':
      return Icons.wallet_giftcard;
    default:
      return Icons.help_outline;
  }
}

class _EmptyState extends StatelessWidget {
  final String message;
  const _EmptyState({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.grey, fontSize: 16),
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 40),
            const SizedBox(height: 12),
            Text(
              'Something went wrong:\n$message',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
