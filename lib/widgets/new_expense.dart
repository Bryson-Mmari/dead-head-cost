import 'package:material_ui/material_ui.dart';
import 'package:flutter/widgets.dart';

class NewExpense extends StatefulWidget {
  const NewExpense({super.key});

  @override
  State<NewExpense> createState() => _NewExpenseState();
}

class _NewExpenseState extends State<NewExpense> {
  final _titleController = TextEditingController();

  @override
    void dispose(){
      _titleController.dispose();
      super.dispose();
    }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
     child: Column(
      children: [
        TextField(
          controller: _titleController,
          maxLength: 50,
          keyboardType: TextInputType.text,
          decoration: const InputDecoration(label: Text('Title')),
        ),
        Row(
          children: [
            ElevatedButton(
              onPressed: (){
                print(_titleController.text);
              },
              child: const Text('Save Expense'),
            ),
          ],
        ),
      ],
     ), 
    );
  }
}