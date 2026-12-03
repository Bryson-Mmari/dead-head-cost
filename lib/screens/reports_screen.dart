import 'package:material_ui/material_ui.dart';
import 'package:dead_head_cost/models/expense.dart';
import 'package:dead_head_cost/services/expense_repository.dart';
import 'package:dead_head_cost/services/budget_service.dart';
import 'package:dead_head_cost/services/report_service.dart';

enum ReportPeriod { thisMonth, last30Days, thisYear, allTime, custom }

extension _ReportPeriodLabel on ReportPeriod {
  String get label {
    switch (this) {
      case ReportPeriod.thisMonth:
        return 'This Month';
      case ReportPeriod.last30Days:
        return 'Last 30 Days';
      case ReportPeriod.thisYear:
        return 'This Year';
      case ReportPeriod.allTime:
        return 'All Time';
      case ReportPeriod.custom:
        return 'Custom Range';
    }
  }
}

Widget buildReportScreen(
  BuildContext context, {
  required ReportService reportService,
  required BudgetService budgetService,
  required ExpenseRepository repository,
}) {
  return _ReportScreen(
    key: const Key('reports'),
    reportService: reportService,
    budgetService: budgetService,
  );
}

class _ReportScreen extends StatefulWidget {
  final ReportService reportService;
  final BudgetService budgetService;

  const _ReportScreen({
    super.key,
    required this.reportService,
    required this.budgetService,
  });

  @override
  State<_ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<_ReportScreen> {
  ReportPeriod _selection = ReportPeriod.thisMonth;
  DatePeriod? _customPeriod;
  Currency _currency = Currency.tzs;

  @override
  void initState() {
    super.initState();
    _loadDefaultCurrency();
  }

  Future<void> _loadDefaultCurrency() async {
    final value = await ExpenseRepository.instance.getSetting(
      'default_currency',
    );
    if (!mounted) return;
    setState(() => _currency = currencyFromString(value) ?? Currency.tzs);
  }

  DatePeriod _resolvePeriod() {
    final now = DateTime.now();
    switch (_selection) {
      case ReportPeriod.thisMonth:
        return DatePeriod(start: now.startingMonth, end: now.endingMonth);
      case ReportPeriod.last30Days:
        final today = DateTime(now.year, now.month, now.day);
        return DatePeriod(
          start: today.subtract(const Duration(days: 29)),
          end: now,
        );
      case ReportPeriod.thisYear:
        return DatePeriod(
          start: DateTime(now.year, 1, 1),
          end: DateTime(now.year, 12, 31, 23, 59, 59),
        );
      case ReportPeriod.allTime:
        return DatePeriod(start: DateTime(2000, 1, 1), end: now);
      case ReportPeriod.custom:
        return _customPeriod ??
            DatePeriod(start: now.startingMonth, end: now.endingMonth);
    }
  }

  Future<void> _selectPeriod(ReportPeriod? value) async {
    if (value == null) return;
    if (value == ReportPeriod.custom) {
      final now = DateTime.now();
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020, 1, 1),
        lastDate: now,
        initialDateRange: _customPeriod != null
            ? DateTimeRange(
                start: _customPeriod!.start,
                end: _customPeriod!.end,
              )
            : null,
      );
      if (picked == null) return; // keep previous selection
      if (!mounted) return;
      setState(() {
        _customPeriod = DatePeriod(start: picked.start, end: picked.end);
        _selection = ReportPeriod.custom;
      });
      return;
    }
    setState(() => _selection = value);
  }

  @override
  Widget build(BuildContext context) {
    final period = _resolvePeriod();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Period selector
          Row(
            children: [
              const Icon(Icons.date_range, size: 20),
              const SizedBox(width: 8),
              Text(
                'Period: ${_selection.label}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              DropdownButton<ReportPeriod>(
                key: const Key('periodSelector'),
                value: _selection,
                items: ReportPeriod.values
                    .map(
                      (p) => DropdownMenuItem(value: p, child: Text(p.label)),
                    )
                    .toList(),
                onChanged: _selectPeriod,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Currency selector: reports never sum mixed currencies.
          Row(
            children: [
              const Icon(Icons.currency_exchange, size: 20),
              const SizedBox(width: 8),
              const Text('Currency:'),
              const Spacer(),
              DropdownButton<Currency>(
                key: const Key('reportCurrencySelector'),
                value: _currency,
                items: Currency.values
                    .map(
                      (c) => DropdownMenuItem(
                        value: c,
                        child: Text('${c.flag} ${c.code}'),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _currency = value);
                },
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Total spent for the selected period
          _TotalSection(
            reportService: widget.reportService,
            period: period,
            currency: _currency,
          ),
          const SizedBox(height: 24),

          // Average per day for the selected period
          _AverageSection(
            reportService: widget.reportService,
            period: period,
            currency: _currency,
          ),
          const SizedBox(height: 24),

          // Category breakdown for the selected period
          _CategoryBreakdownSection(
            reportService: widget.reportService,
            period: period,
            currency: _currency,
          ),
          const SizedBox(height: 24),

          // Spending trend (month-over-month, always calendar based)
          _TrendSection(
            reportService: widget.reportService,
            currency: _currency,
          ),
        ],
      ),
    );
  }
}

String _formatAmount(int amountInMinorUnits, Currency currency) =>
    formatMinorUnits(amountInMinorUnits, currency);

class _TotalSection extends StatelessWidget {
  final ReportService reportService;
  final DatePeriod period;
  final Currency currency;

  const _TotalSection({
    required this.reportService,
    required this.period,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: FutureBuilder<String>(
          future: reportService.getTotalFormatted(
            period.start,
            period.end,
            currency: currency,
          ),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Text('Could not load total: ${snapshot.error}');
            }
            return Text(
              'Total Spent: ${snapshot.data ?? '...'}',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            );
          },
        ),
      ),
    );
  }
}

class _AverageSection extends StatelessWidget {
  final ReportService reportService;
  final DatePeriod period;
  final Currency currency;

  const _AverageSection({
    required this.reportService,
    required this.period,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: FutureBuilder<String>(
          future: reportService.getAverageFormatted(
            period.start,
            period.end,
            currency: currency,
          ),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Text('Could not load average: ${snapshot.error}');
            }
            return Text('Average per Day: ${snapshot.data ?? '...'}');
          },
        ),
      ),
    );
  }
}

class _CategoryBreakdownSection extends StatelessWidget {
  final ReportService reportService;
  final DatePeriod period;
  final Currency currency;

  const _CategoryBreakdownSection({
    required this.reportService,
    required this.period,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, int>>(
      future: reportService.getCategoryBreakdown(
        period.start,
        period.end,
        currency: currency,
      ),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Text('Could not load breakdown: ${snapshot.error}');
        }
        final breakdown = snapshot.data ?? {};

        if (breakdown.isEmpty) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No data for this period'),
            ),
          );
        }

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: breakdown.entries.map((entry) {
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.insert_chart, size: 28),
                  title: Text(entry.key),
                  trailing: Text(
                    '${_formatAmount(entry.value, currency)} (subtotal)',
                  ),
                );
              }).toList(),
            ),
          ),
        );
      },
    );
  }
}

class _TrendSection extends StatelessWidget {
  final ReportService reportService;
  final Currency currency;

  const _TrendSection({required this.reportService, required this.currency});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: reportService.getMonthOverMonthTrend(currency: currency),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(16.0),
              child: Text('Loading...'),
            ),
          );
        }
        if (snapshot.hasError) {
          return Text('Could not load trend: ${snapshot.error}');
        }
        final trend = snapshot.data ?? {};

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Month-over-Month Trend',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Month-over-Month: ${(trend['percentChange'] ?? 0).abs()}% ${trend['trendText'] ?? ''}',
                  style: TextStyle(
                    color: (trend['isIncreasing'] ?? false)
                        ? Colors.red
                        : Colors.green,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Current month: ${_formatAmount(trend['currentTotal'] ?? 0, currency)}',
                ),
                Text(
                  'Previous month: ${_formatAmount(trend['previousTotal'] ?? 0, currency)}',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
