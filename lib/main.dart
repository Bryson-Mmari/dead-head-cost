import 'package:material_ui/material_ui.dart';
import 'package:dead_head_cost/screens/dashboard.dart';
import 'package:dead_head_cost/screens/expense_list_screen.dart';
import 'package:dead_head_cost/screens/reports_screen.dart';
import 'package:dead_head_cost/screens/settings_screen.dart';
import 'package:dead_head_cost/services/expense_repository.dart';
import 'package:dead_head_cost/services/budget_service.dart';
import 'package:dead_head_cost/services/report_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await ExpenseRepository.instance.initDatabase();
  } catch (e, s) {
    // Surface init failures instead of crashing; screens show error states.
    debugPrint('Failed to initialize database: $e\n$s');
  }
  runApp(const DeadHeadCostApp());
}

class DeadHeadCostApp extends StatefulWidget {
  const DeadHeadCostApp({super.key});

  @override
  State<DeadHeadCostApp> createState() => _DeadHeadCostAppState();
}

class _DeadHeadCostAppState extends State<DeadHeadCostApp> {
  ThemeMode _themeMode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    ThemeMode mode = ThemeMode.system;
    try {
      // The database is the source of truth (so backups include the theme);
      // SharedPreferences is a safe fallback before the DB is ready.
      final stored = await ExpenseRepository.instance.getSetting('theme_mode');
      final index = int.tryParse(stored ?? '');
      if (index != null && index >= 0 && index < ThemeMode.values.length) {
        mode = ThemeMode.values[index];
      } else {
        final sharedPrefs = await SharedPreferences.getInstance();
        mode = _safeThemeMode(sharedPrefs.getInt('theme_mode'));
      }
    } catch (_) {
      final sharedPrefs = await SharedPreferences.getInstance();
      mode = _safeThemeMode(sharedPrefs.getInt('theme_mode'));
    }
    if (!mounted) return;
    setState(() => _themeMode = mode);
  }

  ThemeMode _safeThemeMode(int? index) {
    if (index == null || index < 0 || index >= ThemeMode.values.length) {
      return ThemeMode.system;
    }
    return ThemeMode.values[index];
  }

  void _applyTheme(ThemeMode mode) {
    setState(() => _themeMode = mode);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dead Head Cost',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: const ColorScheme.light(
          primary: Color(0xFF6750A4),
          surface: Colors.white,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF6750A4),
          surface: Color(0xFF121212),
        ),
      ),
      themeMode: _themeMode,
      home: ExpensesScreen(onThemeChanged: _applyTheme),
    );
  }
}

class ExpensesScreen extends StatefulWidget {
  final ValueChanged<ThemeMode>? onThemeChanged;

  const ExpensesScreen({super.key, this.onThemeChanged});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final ExpenseRepository _repo;
  late final BudgetService _budget;
  late final ReportService _reports;

  @override
  void initState() {
    super.initState();
    _repo = ExpenseRepository.instance;
    _budget = BudgetService.instance;
    _reports = ReportService.instance;
    _tabController = TabController(length: 3, vsync: this);
  }

  /// Rebuilds the dashboard/report tabs so their FutureBuilders refetch.
  void _reload() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _openSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          repository: _repo,
          budgetService: _budget,
          reportService: _reports,
          onThemeChanged: widget.onThemeChanged,
          onDataChanged: _reload,
        ),
      ),
    );
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dead Head Cost'),
        actions: [
          IconButton(
            key: const Key('settingsButton'),
            icon: const Icon(Icons.settings),
            tooltip: 'Settings',
            onPressed: _openSettings,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.dashboard), text: 'Dashboard'),
            Tab(icon: Icon(Icons.receipt), text: 'Transactions'),
            Tab(icon: Icon(Icons.analytics), text: 'Reports'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          buildDashboard(
            context,
            repository: _repo,
            budgetService: _budget,
            reportService: _reports,
          ),
          ExpenseListScreen(
            key: const Key('transactions'),
            repository: _repo,
            onChanged: _reload,
          ),
          buildReportScreen(
            context,
            reportService: _reports,
            budgetService: _budget,
            repository: _repo,
          ),
        ],
      ),
    );
  }
}
