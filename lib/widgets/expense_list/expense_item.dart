import 'package:dead_head_cost/models/expense.dart';
import 'package:material_ui/material_ui.dart';

class ExpenseItem extends StatelessWidget {
  const ExpenseItem({super.key, required this.expenses});

  final Expense expenses;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 10
        ),
        child: Column(
          children: [
            Text(expenses.title),
            SizedBox(height: 4,),
            Row(children: [
              Text('\$${expenses.amount.toStringAsFixed(2)}'),
              const Spacer(),
              Row(
                children: [
                  Icon(categoryIcons[expenses.category]),
                  const SizedBox(width: 8,),
                  Text(expenses.formattedDate)
                ],
              )
            ],)
          ],
        ),
      ),
    );
  }
}