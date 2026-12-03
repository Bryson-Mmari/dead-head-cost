import 'package:material_ui/material_ui.dart';
import 'package:dead_head_cost/models/expense.dart';
import 'package:dead_head_cost/services/expense_repository.dart';
import 'package:dead_head_cost/services/budget_service.dart';
import 'package:dead_head_cost/services/report_service.dart';

Widget buildDashboard(
  BuildContext context, {
  required ExpenseRepository repository,
  required BudgetService budgetService,
  required ReportService reportService,
}) {
  final repo = repository;
  final budget = budgetService;
  final reports = reportService;
  final now = DateTime.now();

  // Every money figure on the dashboard is restricted to the saved default
  // currency so mixed currencies are never summed together.
  return FutureBuilder<String?>(
    key: const Key('dashboard'),
    future: repo.getSetting('default_currency'),
    builder: (context, snapshot) {
      final currency = _parseCurrency(snapshot.data);
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Budget status bar
            _buildBudgetStatus(context, budget, currency),
            const SizedBox(height: 24),

            // Today and current month totals
            _buildTotalsSection(context, repo, now, currency),
            const SizedBox(height: 24),

            // Recent expenses
            _buildRecentExpenses(context, repo),
            const SizedBox(height: 24),

            // Category breakdown
            _buildCategoryBreakdown(
              context,
              repo,
              reports,
              budget,
              now,
              currency,
            ),
            const SizedBox(height: 24),

            // Spending trend
            _buildSpendingTrend(context, reports, now, currency),
          ],
        ),
      );
    },
  );
}

Currency _parseCurrency(String? value) =>
    currencyFromString(value) ?? Currency.tzs;

Widget _buildBudgetStatus(
  BuildContext context,
  BudgetService budget,
  Currency currency,
) {
  return FutureBuilder<Map<String, dynamic>>(
    future: budget.getBudgetStatus(),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Text('Loading...');
      }
      if (snapshot.hasError) {
        return Text('Could not load budget: ${snapshot.error}');
      }
      final status = snapshot.data ?? {};
      final percent = (status['percentUsed'] as int?) ?? 0;
      final color = _budgetStatusColor(percent);
      final budgetAmount = (status['budget'] as int?) ?? 0;
      final currencyCode = (status['currencyCode'] as String?) ?? currency.code;
      return Container(
        key: const Key('budgetStatus'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                'Monthly Budget: ${budgetAmount == 0 ? 'Unlimited' : _formatAmount(budgetAmount, currency)} '
                '($currencyCode)',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${status['status']}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

Color _budgetStatusColor(int percent) {
  if (percent >= 90) return Colors.red;
  if (percent >= 75) return Colors.orange;
  if (percent >= 50) return Colors.amber;
  return Colors.green;
}

String _formatAmount(int amountInMinorUnits, Currency currency) =>
    formatMinorUnits(amountInMinorUnits, currency);

Widget _totalCard({
  required String title,
  required String amount,
  required IconData icon,
}) {
  return Card(
    child: Padding(
      padding: const EdgeInsets.all(12.0),
      child: Column(
        children: [
          Icon(icon, size: 28),
          const SizedBox(height: 4),
          Text(
            amount,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          Text(title, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        ],
      ),
    ),
  );
}

Widget _buildTotalsSection(
  BuildContext context,
  ExpenseRepository repo,
  DateTime now,
  Currency currency,
) {
  return Row(
    mainAxisAlignment: MainAxisAlignment.spaceAround,
    children: [
      FutureBuilder<List<Expense>>(
        future: repo.expensesForToday,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _totalCard(title: 'Today', amount: '—', icon: Icons.today);
          }
          final todayTotal = (snapshot.data ?? [])
              .where((e) => e.currency == currency)
              .fold<int>(0, (s, e) => s + e.amount);
          return _totalCard(
            title: 'Today',
            amount: _formatAmount(todayTotal, currency),
            icon: Icons.today,
          );
        },
      ),
      FutureBuilder<List<Expense>>(
        future: repo.expensesForCurrentMonth,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _totalCard(
              title: 'This Month',
              amount: '—',
              icon: Icons.calendar_month,
            );
          }
          final monthTotal = (snapshot.data ?? [])
              .where((e) => e.currency == currency)
              .fold<int>(0, (s, e) => s + e.amount);
          return _totalCard(
            title: 'This Month',
            amount: _formatAmount(monthTotal, currency),
            icon: Icons.calendar_month,
          );
        },
      ),
      FutureBuilder<List<Expense>>(
        future: repo.getAllExpenses(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _totalCard(title: 'Count', amount: '—', icon: Icons.list);
          }
          return _totalCard(
            title: 'Count',
            amount: (snapshot.data ?? []).length.toString(),
            icon: Icons.list,
          );
        },
      ),
    ],
  );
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

Widget _buildRecentExpenses(BuildContext context, ExpenseRepository repo) {
  return FutureBuilder<List<Expense>>(
    future: repo.expensesForCurrentMonth,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Text('Loading...');
      }
      if (snapshot.hasError) {
        return Text('Could not load expenses: ${snapshot.error}');
      }
      final expenses = snapshot.data ?? [];
      final count = expenses.length;

      if (count == 0) {
        return const Text(
          'No expenses yet',
          style: TextStyle(color: Colors.grey, fontSize: 16),
        );
      }

      final catIconMap = <String, IconData>{
        for (final cat in Category.seededCategories)
          cat.name: _iconForName(cat.icon),
      };

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Recent Expenses ($count)',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ...expenses.map(
            (exp) => ListTile(
              leading: Icon(
                catIconMap[exp.category.name] ?? Icons.help_outline,
              ),
              title: Text(exp.title),
              subtitle: Text('${exp.formattedAmount} (${exp.formattedDate})'),
              trailing: IconButton(
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: () {
                  _deleteExpenseConfirm(context, exp.id, repo);
                },
              ),
            ),
          ),
        ],
      );
    },
  );
}

Widget _buildCategoryBreakdown(
  BuildContext context,
  ExpenseRepository repo,
  ReportService reports,
  BudgetService budget,
  DateTime now,
  Currency currency,
) {
  return FutureBuilder<List<Category>>(
    future: repo.getCategories(),
    builder: (context, catSnapshot) {
      final nameToIcon = <String, IconData>{
        for (final cat in catSnapshot.data ?? <Category>[])
          cat.name: _iconForName(cat.icon),
      };
      return FutureBuilder<Map<String, int>>(
        future: reports.getCategoryBreakdown(
          now.startingMonth,
          now.endingMonth,
          currency: currency,
        ),
        builder: (context, snapshot) {
          if (catSnapshot.connectionState == ConnectionState.waiting ||
              snapshot.connectionState == ConnectionState.waiting) {
            return const Text('Loading...');
          }
          if (catSnapshot.hasError || snapshot.hasError) {
            return Text(
              'Could not load breakdown: ${snapshot.error ?? catSnapshot.error}',
            );
          }
          final spending = snapshot.data ?? {};

          if (spending.isEmpty) {
            return const Text('No data for this period');
          }

          return FutureBuilder<int>(
            future: budget.getCurrentMonthSpent(),
            builder: (context, spentSnapshot) {
              final spent = spentSnapshot.data ?? 0;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: spending.entries.map((entry) {
                  final percent = spent > 0
                      ? (entry.value * 100 / spent).floor()
                      : 0;
                  return ListTile(
                    leading: Icon(nameToIcon[entry.key] ?? Icons.help_outline),
                    title: Text(entry.key),
                    trailing: Text(
                      '${_formatAmount(entry.value, currency)} ($percent% spent)',
                    ),
                  );
                }).toList(),
              );
            },
          );
        },
      );
    },
  );
}

Widget _buildSpendingTrend(
  BuildContext context,
  ReportService reports,
  DateTime now,
  Currency currency,
) {
  return FutureBuilder<Map<String, dynamic>>(
    future: reports.getMonthOverMonthTrend(currency: currency),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Card(
          child: Padding(
            padding: EdgeInsets.all(12.0),
            child: Text('Loading...'),
          ),
        );
      }
      if (snapshot.hasError) {
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Text('Could not load trend: ${snapshot.error}'),
          ),
        );
      }
      final trend = snapshot.data ?? {};

      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Month-over-Month Trend',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    '${_formatAmount(trend['previousTotal'] ?? 0, currency)} → ${_formatAmount(trend['currentTotal'] ?? 0, currency)}',
                  ),
                  const Spacer(),
                  Text(
                    '${(trend['percentChange'] ?? 0).abs()}% ${trend['trendText'] ?? ''}',
                    style: TextStyle(
                      color: (trend['isIncreasing'] ?? false)
                          ? Colors.red
                          : Colors.green,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

void _deleteExpenseConfirm(
  BuildContext context,
  String id,
  ExpenseRepository repo, [
  VoidCallback? onDeleted,
]) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete Expense'),
      content: const Text('Are you sure you want to delete this expense?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () async {
            Navigator.of(ctx).pop();
            await repo.deleteExpense(id);
            if (onDeleted != null) onDeleted();
            if (!context.mounted) return;
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Expense deleted')));
          },
          child: const Text('Delete'),
        ),
      ],
    ),
  );
}
