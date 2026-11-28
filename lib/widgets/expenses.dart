import 'package:dead_head_cost/models/expense.dart';
import 'package:dead_head_cost/widgets/expense_list/expenses_list.dart';
import 'package:dead_head_cost/widgets/new_expense.dart';
import 'package:material_ui/material_ui.dart';

class Expenses extends StatefulWidget {
  const Expenses({super.key});

  @override
  State<Expenses> createState() => _ExpensesState();
}

class _ExpensesState extends State<Expenses> {
  final List<Expense> _registeredExpenses = [
    Expense(
      title: "Flutter Couser", 
      amount: 20.50, 
      date: DateTime.now(), 
      category: Category.works
    ),
    Expense(
      title: "Cinema",
      amount: 12.00,
      date: DateTime.now(), 
      category: Category.entertainment
    ),
    Expense(
      title: "Harambee",
      amount: 200.00,
      date: DateTime.now(),
      category: Category.offerings
    ),
  ];

  void _openAddExpenseOverlay(){
    showModalBottomSheet(
      context: context, 
      builder: (context) => NewExpense(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            onPressed: _openAddExpenseOverlay, 
            icon: const Icon(Icons.add))
        ],
        title: const Text('Dead Head Cost'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("The charts go here!!"),
            const SizedBox(height: 16), // Adds spacing between the two sections
            Expanded(child: ExpensesList(expenses: _registeredExpenses,)),
          ],
        ),
      ),
    );
  }
}
