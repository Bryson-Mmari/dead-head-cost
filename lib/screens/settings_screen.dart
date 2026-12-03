import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:dead_head_cost/models/expense.dart';
import 'package:dead_head_cost/services/expense_repository.dart';
import 'package:dead_head_cost/services/budget_service.dart';
import 'package:dead_head_cost/services/report_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsScreen extends StatefulWidget {
  final ExpenseRepository repository;
  final BudgetService budgetService;
  final ReportService reportService;

  /// Propagates theme changes to the root app so they apply immediately.
  final ValueChanged<ThemeMode>? onThemeChanged;

  /// Called after data-changing actions (restore / clear) so the rest of
  /// the app can refresh its cached futures.
  final VoidCallback? onDataChanged;

  const SettingsScreen({
    super.key,
    required this.repository,
    required this.budgetService,
    required this.reportService,
    this.onThemeChanged,
    this.onDataChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  ThemeMode _themeMode = ThemeMode.system;
  String _monthlyBudgetString = '0';
  Currency _defaultCurrency = Currency.tzs;
  bool _isLoading = true;
  late Future<List<Category>> _categoriesFuture;

  static const _iconChoices = <String, String>{
    'lunch_dining': 'Food',
    'directions_car': 'Transport',
    'flight_takeoff': 'Travel',
    'movie': 'Entertainment',
    'computer': 'Accessories',
    'work': 'Work',
    'wallet_giftcard': 'Offerings',
    'shopping_bag': 'Shopping',
    'school': 'Education',
    'health_and_safety': 'Health',
    'card_giftcard': 'Gifts',
    'pets': 'Pets',
  };

  static const _colorChoices = <String, Color>{
    'green': Colors.green,
    'blue': Colors.blue,
    'purple': Colors.purple,
    'orange': Colors.orange,
    'teal': Colors.teal,
    'amber': Colors.amber,
    'brown': Colors.brown,
    'red': Colors.red,
    'grey': Colors.grey,
  };

  @override
  void initState() {
    super.initState();
    _categoriesFuture = widget.repository.getCategories();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final themeFromDb = await widget.repository.getSetting('theme_mode');
    final themeIndex =
        int.tryParse(themeFromDb ?? '') ?? prefs.getInt('theme_mode') ?? 0;
    final currencyName = await widget.repository.getSetting('default_currency');
    final budgetFromDb = await widget.repository.getSetting('monthly_budget');
    if (!mounted) return;
    setState(() {
      _themeMode = (themeIndex >= 0 && themeIndex < ThemeMode.values.length)
          ? ThemeMode.values[themeIndex]
          : ThemeMode.system;
      _monthlyBudgetString =
          budgetFromDb ?? prefs.getString('monthly_budget') ?? '0';
      _defaultCurrency = currencyFromString(currencyName) ?? Currency.tzs;
      _isLoading = false;
    });
  }

  Future<void> _saveTheme(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('theme_mode', mode.index);
    await widget.repository.setSetting('theme_mode', mode.index.toString());
    if (!mounted) return;
    setState(() => _themeMode = mode);
    widget.onThemeChanged?.call(mode);
  }

  Future<void> _saveBudget() async {
    final budget = int.tryParse(_monthlyBudgetString.trim()) ?? 0;
    if (budget < 0) return;
    await widget.budgetService.setMonthlyBudget(budget);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('monthly_budget', budget.toString());
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Budget updated')));
  }

  Future<void> _saveDefaultCurrency(Currency currency) async {
    await widget.repository.setSetting(
      'default_currency',
      currency.code.toLowerCase(),
    );
    if (!mounted) return;
    setState(() => _defaultCurrency = currency);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Default currency set to ${currency.label}')),
    );
  }

  String _getBudgetDisplay() {
    final budget = int.tryParse(_monthlyBudgetString.trim()) ?? 0;
    return budget > 0 ? _formatMajor(budget) : 'Unlimited';
  }

  String _formatMajor(int minorUnits) {
    final major = minorUnits ~/ 100;
    final cents = minorUnits % 100;
    return cents == 0
        ? major.toString()
        : '$major.${cents.toString().padLeft(2, '0')}';
  }

  String _escapeCsvField(String field) {
    if (field.contains(',') ||
        field.contains('"') ||
        field.contains('\n') ||
        field.contains('\r')) {
      return '"${field.replaceAll('"', '""')}"';
    }
    return field;
  }

  /// Asks the user where to save [bytes] via the native picker (which writes
  /// the file). Returns a display path, or null when the user cancels.
  Future<String?> _saveWithPicker({
    required String dialogTitle,
    required String fileName,
    required Uint8List bytes,
  }) async {
    final uri = await FilePicker.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      bytes: bytes,
    );
    if (uri == null) return null;
    return uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
  }

  Future<void> _exportCsv() async {
    try {
      final rows = await widget.repository.exportToCsv();
      final csvString = rows
          .map((row) => row.map(_escapeCsvField).join(','))
          .join('\n');

      final path = await _saveWithPicker(
        dialogTitle: 'Export expenses as CSV',
        fileName: 'expenses_export.csv',
        bytes: Uint8List.fromList(utf8.encode(csvString)),
      );
      if (path == null || !mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('CSV exported to $path')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('CSV export failed: $e')));
    }
  }

  Future<void> _backupData() async {
    try {
      final data = await widget.repository.exportData();
      final jsonString = jsonEncode(data);

      final path = await _saveWithPicker(
        dialogTitle: 'Save backup',
        fileName: 'dead_head_backup.json',
        bytes: Uint8List.fromList(utf8.encode(jsonString)),
      );
      if (path == null || !mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Backup created at $path')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Backup failed: $e')));
    }
  }

  Future<void> _restoreData() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Select backup file',
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (files.isEmpty) return; // user cancelled

    final picked = files.single;
    final jsonString = utf8.decode(await picked.readAsBytes());

    final Object? decoded;
    try {
      decoded = jsonDecode(jsonString);
    } on FormatException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup file is not valid JSON')),
      );
      return;
    }
    if (decoded is! Map<String, dynamic>) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup file has an unexpected shape')),
      );
      return;
    }

    // Validate before asking the user, so a corrupt file fails fast.
    try {
      widget.repository.validateBackup(decoded);
    } on FormatException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Invalid backup: ${e.message}')));
      return;
    }

    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore Data'),
        content: const Text(
          'This will replace all current expenses and categories. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await widget.repository.importData(decoded);
    } on FormatException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Restore failed: ${e.message}')));
      return;
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Restore failed: $e')));
      return;
    }

    // Reload theme/currency/budget from the restored app_settings and apply
    // the restored theme immediately.
    await _loadSettings();
    if (!mounted) return;
    setState(() => _categoriesFuture = widget.repository.getCategories());
    widget.onThemeChanged?.call(_themeMode);
    widget.onDataChanged?.call();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Data restored')));
  }

  Future<void> _clearAllData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear All Data'),
        content: const Text(
          'This will permanently delete all expenses, reset categories to '
          'their defaults and clear the monthly budget. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    await widget.repository.clearAllData();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('monthly_budget');
    if (!mounted) return;
    setState(() {
      _monthlyBudgetString = '0';
      _categoriesFuture = widget.repository.getCategories();
    });
    widget.onDataChanged?.call();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('All data cleared')));
  }

  // ------------------------------------------------------------------
  // Category management
  // ------------------------------------------------------------------

  Future<void> _addCategory() async {
    final nameController = TextEditingController();
    String icon = 'shopping_bag';
    String color = 'blue';

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('New Category'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Name'),
                maxLength: 30,
              ),
              const SizedBox(height: 8),
              DropdownButton<String>(
                value: icon,
                isExpanded: true,
                items: _iconChoices.entries
                    .map(
                      (e) => DropdownMenuItem(
                        value: e.key,
                        child: Row(
                          children: [
                            Icon(_iconData(e.key), size: 18),
                            const SizedBox(width: 8),
                            Text(e.value),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => icon = v);
                },
              ),
              DropdownButton<String>(
                value: color,
                isExpanded: true,
                items: _colorChoices.entries
                    .map(
                      (e) => DropdownMenuItem(
                        value: e.key,
                        child: Row(
                          children: [
                            CircleAvatar(backgroundColor: e.value, radius: 8),
                            const SizedBox(width: 8),
                            Text(e.key),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => color = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );

    final name = nameController.text.trim();
    nameController.dispose();
    if (saved != true) return;
    if (name.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Category name cannot be empty')),
      );
      return;
    }

    try {
      await widget.repository.addCategory(
        Category(name: name, icon: icon, color: color, budget: 0),
      );
      setState(() => _categoriesFuture = widget.repository.getCategories());
      widget.onDataChanged?.call();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not create category: $e')));
    }
  }

  Future<void> _renameCategory(Category category) async {
    final controller = TextEditingController(text: category.name);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Category'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'New name'),
          maxLength: 30,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Rename'),
          ),
        ],
      ),
    );
    final newName = controller.text.trim();
    controller.dispose();
    if (saved != true || newName.isEmpty || newName == category.name) return;

    try {
      await widget.repository.renameCategory(
        oldName: category.name,
        newName: newName,
      );
      setState(() => _categoriesFuture = widget.repository.getCategories());
      widget.onDataChanged?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Renamed to "$newName"')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Rename failed: $e')));
    }
  }

  Future<void> _setCategoryBudget(Category category) async {
    final controller = TextEditingController(
      text: category.budget > 0 ? _formatMajor(category.budget) : '',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Budget for ${category.name}'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Monthly budget',
            hintText: '0 = no budget',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved != true) {
      controller.dispose();
      return;
    }

    final text = controller.text.trim();
    controller.dispose();
    int budgetMinor;
    if (text.isEmpty || text == '0') {
      budgetMinor = 0;
    } else {
      final err = validateAmount(text);
      if (err != null) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(err)));
        return;
      }
      budgetMinor = parseAmountToMinorUnits(text);
    }

    try {
      await widget.repository.setCategoryBudget(category.name, budgetMinor);
      setState(() => _categoriesFuture = widget.repository.getCategories());
      widget.onDataChanged?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            budgetMinor == 0
                ? 'Budget cleared for ${category.name}'
                : 'Budget set for ${category.name}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save budget: $e')));
    }
  }

  Future<void> _deleteCategory(Category category) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${category.name}?'),
        content: const Text(
          'Expenses using this category will be moved to another existing '
          'category. No transactions will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await widget.repository.deleteCategory(category.name);
      setState(() => _categoriesFuture = widget.repository.getCategories());
      widget.onDataChanged?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${category.name} deleted (expenses kept)')),
      );
    } on StateError catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
    }
  }

  static IconData _iconData(String name) {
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
      case 'shopping_bag':
        return Icons.shopping_bag;
      case 'school':
        return Icons.school;
      case 'health_and_safety':
        return Icons.health_and_safety;
      case 'card_giftcard':
        return Icons.card_giftcard;
      case 'pets':
        return Icons.pets;
      default:
        return Icons.help_outline;
    }
  }

  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Theme selection
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Theme'),
              trailing: DropdownButton<ThemeMode>(
                value: _themeMode,
                items: ThemeMode.values
                    .map<DropdownMenuItem<ThemeMode>>(
                      (ThemeMode e) => DropdownMenuItem<ThemeMode>(
                        value: e,
                        child: Row(
                          children: [
                            Icon(
                              e == ThemeMode.light
                                  ? Icons.wb_sunny
                                  : e == ThemeMode.dark
                                  ? Icons.nightlight
                                  : Icons.auto_mode,
                            ),
                            const SizedBox(width: 4),
                            Text(e.name),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (ThemeMode? newValue) {
                  if (newValue != null) {
                    _saveTheme(newValue);
                  }
                },
              ),
            ),
            const Divider(),

            // Default currency for new expenses
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Default Currency'),
              trailing: DropdownButton<Currency>(
                value: _defaultCurrency,
                items: Currency.values.map((c) {
                  return DropdownMenuItem<Currency>(
                    value: c,
                    child: Row(
                      children: [
                        Text(c.flag),
                        const SizedBox(width: 6),
                        Text(c.code),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (c) {
                  if (c != null) _saveDefaultCurrency(c);
                },
              ),
            ),
            const Divider(),

            // Monthly budget
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Monthly Budget'),
              subtitle: Text(_getBudgetDisplay()),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 110,
                    child: TextFormField(
                      initialValue: _monthlyBudgetString == '0'
                          ? ''
                          : _monthlyBudgetString,
                      key: const Key('monthlyBudgetInput'),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (value) =>
                          setState(() => _monthlyBudgetString = value),
                      decoration: const InputDecoration(
                        hintText: '0 = unlimited',
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('saveBudgetButton'),
                    icon: const Icon(Icons.save),
                    tooltip: 'Save budget',
                    onPressed: _saveBudget,
                  ),
                ],
              ),
            ),
            const Divider(),

            // Categories
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Categories',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                TextButton.icon(
                  key: const Key('addCategoryButton'),
                  onPressed: _addCategory,
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
              ],
            ),
            FutureBuilder<List<Category>>(
              future: _categoriesFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text('Could not load categories: ${snapshot.error}'),
                  );
                }
                final categories = snapshot.data ?? [];
                if (categories.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(8),
                    child: Text('No categories yet.'),
                  );
                }
                return Column(
                  children: categories.map((cat) {
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor:
                            _colorChoices[cat.color] ?? Colors.grey,
                        child: Icon(
                          _iconData(cat.icon),
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                      title: Text(cat.name),
                      subtitle: Text(
                        cat.budget > 0
                            ? 'Budget: ${_formatMajor(cat.budget)} / month'
                            : 'No budget',
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (action) {
                          switch (action) {
                            case 'rename':
                              _renameCategory(cat);
                            case 'budget':
                              _setCategoryBudget(cat);
                            case 'delete':
                              _deleteCategory(cat);
                          }
                        },
                        itemBuilder: (ctx) => [
                          const PopupMenuItem(
                            value: 'rename',
                            child: Text('Rename'),
                          ),
                          const PopupMenuItem(
                            value: 'budget',
                            child: Text('Set budget'),
                          ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete'),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
            const Divider(),

            // Export/Backup section
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Export CSV'),
              subtitle: const Text('Save expenses as a CSV file'),
              trailing: IconButton(
                key: const Key('exportCsvButton'),
                icon: const Icon(Icons.download),
                tooltip: 'Export CSV',
                onPressed: _exportCsv,
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('JSON Backup'),
              subtitle: const Text('Save a full backup file'),
              trailing: IconButton(
                key: const Key('backupButton'),
                icon: const Icon(Icons.upload_file),
                tooltip: 'Create backup',
                onPressed: _backupData,
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Restore from Backup'),
              subtitle: const Text('Validated restore (replaces all data)'),
              trailing: IconButton(
                key: const Key('restoreButton'),
                icon: const Icon(Icons.restore),
                tooltip: 'Restore backup',
                onPressed: _restoreData,
              ),
            ),
            const Divider(),

            // Clear all
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Clear All Data'),
              subtitle: const Text('Delete expenses and reset categories'),
              trailing: const Icon(Icons.delete, color: Colors.red),
              onTap: _clearAllData,
            ),
          ],
        ),
      ),
    );
  }
}
