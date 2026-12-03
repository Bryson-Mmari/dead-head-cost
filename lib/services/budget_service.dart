import 'package:dead_head_cost/models/expense.dart';
import 'package:dead_head_cost/services/expense_repository.dart';

class BudgetService {
  BudgetService._private();
  static final BudgetService instance = BudgetService._private();

  final ExpenseRepository _repo = ExpenseRepository.instance;

  /// The saved default currency (falls back to TZS safely).
  Future<Currency> defaultCurrency() async {
    final value = await _repo.getSetting('default_currency');
    return currencyFromString(value) ?? Currency.tzs;
  }

  // Get overall monthly budget from settings
  Future<int> getMonthlyBudget() async {
    final value = await _repo.getSetting('monthly_budget');
    if (value != null) {
      try {
        return int.parse(value);
      } catch (_) {
        return 0;
      }
    }
    return 0;
  }

  Future<void> setMonthlyBudget(int amount) async {
    await _repo.setSetting('monthly_budget', amount.toString());
  }

  // Get amount spent in the current month in the default currency only, so
  // mixed-currency expenses are never summed together.
  Future<int> getCurrentMonthSpent() async {
    final currency = await defaultCurrency();
    final expenses = await _repo.expensesForCurrentMonth;
    return expenses
        .where((exp) => exp.currency == currency)
        .fold<int>(0, (sum, exp) => sum + exp.amount);
  }

  // Get budget status: remaining, spent, percent used
  Future<Map<String, dynamic>> getBudgetStatus() async {
    final currency = await defaultCurrency();
    final spent = await getCurrentMonthSpent();
    final budget = await getMonthlyBudget();
    final percent = budget > 0 ? (spent * 100 / budget).floor() : 0;
    final remaining = budget - spent;

    String statusText;
    if (percent >= 90) {
      statusText = 'over_budget';
    } else if (percent >= 75) {
      statusText = 'almost_over';
    } else if (percent >= 50) {
      statusText = 'on_track';
    } else {
      statusText = 'under_budget';
    }

    return {
      'spent': spent,
      'budget': budget,
      'remaining': remaining,
      'percentUsed': percent.clamp(0, 100),
      'hasBudget': budget > 0,
      'status': statusText,
      'currency': currency,
      'currencyCode': currency.code,
    };
  }

  // Per-category monthly spending
  Future<Map<String, int>> getCategorySpending() async {
    final currency = await defaultCurrency();
    final categories = await _repo.getCategories();
    final expenses = await _repo.expensesForCurrentMonth;
    final result = <String, int>{for (final cat in categories) cat.name: 0};

    for (final exp in expenses) {
      if (exp.currency != currency) continue;
      result[exp.category.name] = (result[exp.category.name] ?? 0) + exp.amount;
    }
    return result;
  }

  // Get category budget if set, otherwise 0
  int getCategoryBudget(Category category) {
    return category.budget;
  }

  // Check if category is over budget
  Future<bool> isCategoryOverBudget(Category category) async {
    final currency = await defaultCurrency();
    final expenses = await _repo.expensesForCurrentMonth;
    final spent = expenses
        .where(
          (exp) =>
              exp.currency == currency && exp.category.name == category.name,
        )
        .fold<int>(0, (sum, exp) => sum + exp.amount);
    final budget = category.budget;
    return budget > 0 && spent > budget;
  }
}
