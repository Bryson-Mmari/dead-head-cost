import 'package:dead_head_cost/models/expense.dart';
import 'package:dead_head_cost/services/expense_repository.dart';

class ReportService {
  ReportService._private();
  static final ReportService instance = ReportService._private();

  final ExpenseRepository _repo = ExpenseRepository.instance;

  // Get expenses for a specific period. When [currency] is given only
  // expenses in that currency are included, so totals never mix currencies.
  Future<List<Expense>> getExpensesForPeriod(
    DateTime start,
    DateTime end, {
    Currency? currency,
  }) async {
    final expenses = await _repo.getExpensesByDateRange(start, end);
    if (currency == null) return expenses;
    return expenses.where((exp) => exp.currency == currency).toList();
  }

  // Total spent in minor units for [currency] (or all when null).
  Future<int> getTotalForPeriod(
    DateTime start,
    DateTime end, {
    Currency? currency,
  }) async {
    final expenses = await getExpensesForPeriod(start, end, currency: currency);
    return expenses.fold<int>(0, (sum, exp) => sum + exp.amount);
  }

  // Total spent in formatted currency (integer arithmetic only).
  Future<String> getTotalFormatted(
    DateTime start,
    DateTime end, {
    Currency currency = Currency.tzs,
  }) async {
    final total = await getTotalForPeriod(start, end, currency: currency);
    return formatMinorUnits(total, currency);
  }

  // Average per calendar day in minor units, rounded with integer division.
  // Both endpoint days are counted, and the date filter is inclusive of the
  // whole final day (handled by the repository's day-normalized range).
  Future<int> getAveragePerDay(
    DateTime start,
    DateTime end, {
    Currency? currency,
  }) async {
    final total = await getTotalForPeriod(start, end, currency: currency);
    final startDay = DateTime(start.year, start.month, start.day);
    final endDay = DateTime(end.year, end.month, end.day);
    final dayCount = endDay.difference(startDay).inDays + 1;
    final days = dayCount > 0 ? dayCount : 1;
    // Round half-up without any floating point.
    return (total * 2 + days) ~/ (days * 2);
  }

  // Average per day in formatted string (integer arithmetic only).
  Future<String> getAverageFormatted(
    DateTime start,
    DateTime end, {
    Currency currency = Currency.tzs,
  }) async {
    final avg = await getAveragePerDay(start, end, currency: currency);
    return formatMinorUnits(avg, currency);
  }

  // Category breakdown for a period (single currency only).
  Future<Map<String, int>> getCategoryBreakdown(
    DateTime start,
    DateTime end, {
    Currency? currency,
  }) async {
    final expenses = await getExpensesForPeriod(start, end, currency: currency);
    final result = <String, int>{};
    for (final exp in expenses) {
      result[exp.category.name] = (result[exp.category.name] ?? 0) + exp.amount;
    }
    return result;
  }

  // Spending trend: compare two periods
  Future<Map<String, dynamic>> getSpendingTrend(
    DatePeriod current,
    DatePeriod previous, {
    DateTime? referenceDate,
    Currency? currency,
  }) async {
    final currentStart = current.start;
    final currentEnd = current.end;
    final previousStart = previous.start;
    final previousEnd = previous.end;

    final currentTotal = await getTotalForPeriod(
      currentStart,
      currentEnd,
      currency: currency,
    );
    final previousTotal = await getTotalForPeriod(
      previousStart,
      previousEnd,
      currency: currency,
    );

    final currentAvg = await getAveragePerDay(
      currentStart,
      currentEnd,
      currency: currency,
    );
    final previousAvg = await getAveragePerDay(
      previousStart,
      previousEnd,
      currency: currency,
    );

    final difference = currentTotal - previousTotal;
    final hasComparison = previousTotal != 0;
    final int? percentChange = hasComparison
        ? ((difference * 100) / previousTotal).floor()
        : null;
    final String trendText;
    if (!hasComparison) {
      trendText = currentTotal == 0 ? 'no change' : 'no comparison';
    } else if (difference > 0) {
      trendText = 'increase';
    } else if (difference < 0) {
      trendText = 'decrease';
    } else {
      trendText = 'no change';
    }

    return {
      'currentPeriod': current,
      'previousPeriod': previous,
      'currentTotal': currentTotal,
      'previousTotal': previousTotal,
      'difference': difference,
      'hasComparison': hasComparison,
      'percentChange': percentChange,
      'currentAverage': currentAvg,
      'previousAverage': previousAvg,
      'isIncreasing': hasComparison && difference > 0,
      'trendText': trendText,
    };
  }

  // Month-over-month trend
  Future<Map<String, dynamic>> getMonthOverMonthTrend({
    Currency? currency,
  }) async {
    final now = DateTime.now();
    final currentMonth = DatePeriod(
      start: now.startingMonth,
      end: now.endingMonth,
    );
    final previousMonthStart = now.startingMonth.month == 1
        ? DateTime(now.year - 1, 12, 1)
        : DateTime(now.year, now.startingMonth.month - 1, 1);
    // DateTime(y, m + 1, 0) is the last day of month m.
    final previousMonth = DatePeriod(
      start: previousMonthStart,
      end: DateTime(previousMonthStart.year, previousMonthStart.month + 1, 0),
    );

    return await getSpendingTrend(
      currentMonth,
      previousMonth,
      currency: currency,
    );
  }

  // Year-over-year trend
  Future<Map<String, dynamic>> getYearOverYearTrend({
    Currency? currency,
  }) async {
    final now = DateTime.now();
    final currentYear = DatePeriod(
      start: DateTime(now.year, 1, 1),
      end: DateTime(now.year, 12, 31),
    );
    final previousYear = DatePeriod(
      start: DateTime(now.year - 1, 1, 1),
      end: DateTime(now.year - 1, 12, 31),
    );

    return await getSpendingTrend(
      currentYear,
      previousYear,
      currency: currency,
    );
  }
}

// Date period helper
class DatePeriod {
  const DatePeriod({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  int get days => end.difference(start).inDays;
  bool get isEmpty => start.isAtSameMomentAs(end);
}
