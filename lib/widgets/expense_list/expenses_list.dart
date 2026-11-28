import 'package:dead_head_cost/models/expense.dart';
import 'package:dead_head_cost/widgets/expense_list/expense_item.dart';
import 'package:material_ui/material_ui.dart';

class ExpensesList extends StatelessWidget {
  const ExpensesList({super.key, required this.expenses});

  final List<Expense> expenses;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      itemCount: expenses.length,
      itemBuilder: (ctx, index) => ExpenseItem(expenses: expenses[index]),

    );
  }
}