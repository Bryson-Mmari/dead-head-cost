import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';

class NewExpense extends StatefulWidget {
  const NewExpense({super.key});

  @override
  State<NewExpense> createState() => _NewExpenseState();
}

class _NewExpenseState extends State<NewExpense> {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
     child: Column(
      children: [
        TextField(
          maxLength: 50,
          keyboardType: TextInputType.text,
          decoration: const InputDecoration(label: Text('Title')),
        ),
      ],
     ), 
    );
  }
}