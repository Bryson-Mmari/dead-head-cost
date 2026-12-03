import 'package:material_ui/material_ui.dart';
import 'package:dead_head_cost/models/expense.dart';
import 'package:dead_head_cost/services/expense_repository.dart';

class ExpenseFormScreen extends StatefulWidget {
  final ExpenseRepository repository;
  final Expense? expense;
  final VoidCallback? onSave;

  const ExpenseFormScreen({
    super.key,
    required this.repository,
    this.expense,
    this.onSave,
  });

  @override
  State<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends State<ExpenseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late final TextEditingController _notesController;
  late final TextEditingController _paymentMethodController;

  Currency _selectedCurrency = Currency.tzs;
  Category _selectedCategory = Category.seededCategories[0];
  DateTime _selectedDate = DateTime.now();
  bool _isEditing = false;
  List<Category> _categories = Category.seededCategories;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _amountController = TextEditingController();
    _notesController = TextEditingController();
    _paymentMethodController = TextEditingController();

    if (widget.expense != null) {
      _isEditing = true;
      final exp = widget.expense!;
      _titleController.text = exp.title;
      final major = exp.amount ~/ 100;
      final cents = exp.amount % 100;
      _amountController.text = cents == 0
          ? major.toString()
          : '$major.${cents.toString().padLeft(2, '0')}';
      _selectedCurrency = exp.currency;
      _selectedCategory = exp.category;
      _selectedDate = exp.date;
      _notesController.text = exp.notes;
      _paymentMethodController.text = exp.paymentMethod;
    }

    _loadExtras();
  }

  /// Loads repository categories and the default currency setting.
  Future<void> _loadExtras() async {
    try {
      final categories = await widget.repository.getCategories();
      final defaultCurrencyName = await widget.repository.getSetting(
        'default_currency',
      );
      if (!mounted) return;
      setState(() {
        if (categories.isNotEmpty) {
          _categories = categories;
          // Re-bind selection to the loaded instance (identity equality).
          final match = categories
              .where((c) => c.name == _selectedCategory.name)
              .toList();
          _selectedCategory = match.isNotEmpty ? match.first : categories.first;
        }
        if (!_isEditing && defaultCurrencyName != null) {
          _selectedCurrency =
              currencyFromString(defaultCurrencyName) ?? _selectedCurrency;
        }
      });
    } catch (_) {
      // Keep seeded fallbacks; the form stays usable.
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _notesController.dispose();
    _paymentMethodController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (picked != null && picked != _selectedDate && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Expense' : 'Add Expense'),
        actions: [
          IconButton(
            icon: const Icon(Icons.save),
            onPressed: _saving ? null : _saveExpense,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Title
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(label: Text('Title')),
                maxLength: 50,
                validator: (value) => validateTitle(value ?? ''),
              ),
              const SizedBox(height: 16),

              // Amount and currency row
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _amountController,
                      decoration: InputDecoration(
                        label: const Text('Amount'),
                        prefixText: '${_selectedCurrency.symbol} ',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: (value) => validateAmount(value ?? ''),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<Currency>(
                    value: _selectedCurrency,
                    items: Currency.values.map((Currency value) {
                      return DropdownMenuItem<Currency>(
                        value: value,
                        child: Row(
                          children: [
                            Text(value.flag),
                            const SizedBox(width: 4),
                            Text(value.label),
                          ],
                        ),
                      );
                    }).toList(),
                    onChanged: (Currency? newValue) {
                      if (newValue != null) {
                        setState(() => _selectedCurrency = newValue);
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Category (loaded from the database, includes custom ones)
              DropdownButton<Category>(
                value: _selectedCategory,
                items: _categories.map<DropdownMenuItem<Category>>((
                  Category value,
                ) {
                  return DropdownMenuItem<Category>(
                    value: value,
                    child: Row(
                      children: [
                        Icon(_getIconData(value.icon), size: 20),
                        const SizedBox(width: 8),
                        Text(value.name),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (Category? newValue) {
                  if (newValue != null) {
                    setState(() => _selectedCategory = newValue);
                  }
                },
              ),
              const SizedBox(height: 16),

              // Date
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
                ),
                trailing: const Icon(Icons.calendar_today),
                onTap: _pickDate,
              ),
              const SizedBox(height: 16),

              // Notes
              TextFormField(
                controller: _notesController,
                decoration: const InputDecoration(
                  label: Text('Notes'),
                  hintText: 'Optional',
                ),
                maxLines: 3,
              ),
              const SizedBox(height: 16),

              // Payment method
              TextFormField(
                controller: _paymentMethodController,
                decoration: const InputDecoration(
                  label: Text('Payment Method'),
                ),
              ),
              const SizedBox(height: 24),

              // Save button (in addition to the app-bar save action)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _saveExpense,
                  icon: const Icon(Icons.save),
                  label: Text(_isEditing ? 'Update Expense' : 'Save Expense'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _getIconData(String iconName) {
    switch (iconName) {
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
        return Icons.help;
    }
  }

  Future<void> _saveExpense() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);

    final amountInMinor = parseAmountToMinorUnits(_amountController.text);

    final newExpense = Expense(
      id: _isEditing && widget.expense != null ? widget.expense!.id : null,
      title: _titleController.text.trim(),
      amount: amountInMinor,
      date: _selectedDate,
      category: _selectedCategory,
      currency: _selectedCurrency,
      notes: _notesController.text.trim(),
      paymentMethod: _paymentMethodController.text.trim(),
    );

    try {
      if (_isEditing && widget.expense != null) {
        await widget.repository.updateExpense(newExpense);
      } else {
        await widget.repository.insertExpense(newExpense);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save expense: $e')));
      return;
    }

    widget.onSave?.call();
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }
}
