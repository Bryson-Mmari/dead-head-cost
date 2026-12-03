import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dead_head_cost/main.dart';
import 'package:dead_head_cost/models/expense.dart';
import 'package:dead_head_cost/services/expense_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final repo = ExpenseRepository.instance;
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sqfliteFfiInit();
    // Run SQLite on the test isolate so futures resolve under fake async.
    ExpenseRepository.debugDatabaseFactoryOverride =
        databaseFactoryFfiNoIsolate;
    tempDir = await Directory.systemTemp.createTemp('dhc_widget_test');
    await repo.resetForTest();
    await repo.initDatabase(directoryPath: tempDir.path);
  });

  tearDown(() async {
    await repo.resetForTest();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  // Bounded settle: only pumps frames, never waits on pumpAndSettle.
  Future<void> settle(WidgetTester tester, {int frames = 20}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pumpUntilFound(
    WidgetTester tester,
    Finder finder, {
    int attempts = 100,
  }) async {
    for (var i = 0; i < attempts; i++) {
      if (finder.evaluate().isNotEmpty) return;
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(finder, findsWidgets);
  }

  Future<void> pumpApp(WidgetTester tester) async {
    // Taller surface keeps the form's Save button on-screen after validation
    // errors expand the layout (no on-screen keyboard in tests).
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const DeadHeadCostApp());
    await tester.pump();
    await pumpUntilFound(tester, find.byKey(const Key('budgetStatus')));
    await settle(tester);
  }

  testWidgets('app renders dashboard with tabs and an empty state', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.text('Dead Head Cost'), findsOneWidget);
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Transactions'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);
    expect(find.byKey(const Key('budgetStatus')), findsOneWidget);
    expect(find.textContaining('Monthly Budget'), findsOneWidget);
    expect(find.text('No expenses yet'), findsWidgets);
  });

  testWidgets('adding an expense via the form shows it in the list', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('Transactions'));
    await settle(tester);
    expect(find.textContaining('No expenses yet'), findsOneWidget);

    // Open the add form.
    await tester.tap(find.byType(FloatingActionButton));
    await settle(tester);
    expect(find.text('Add Expense'), findsOneWidget);

    // Title = first field, Amount = second field.
    await tester.enterText(find.byType(TextFormField).first, 'Groceries');
    await tester.enterText(find.byType(TextFormField).at(1), '25');

    await tester.tap(find.text('Save Expense'));
    await settle(tester);

    // Back on the list, the new expense is visible with minor-unit money.
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.textContaining('TSh25'), findsOneWidget);

    // And it is persisted with integer minor units.
    final all = await repo.getAllExpenses();
    expect(all, hasLength(1));
    expect(all.first.title, 'Groceries');
    expect(all.first.amount, 2500);
    expect(all.first.id, isNotEmpty);
  });

  testWidgets('form validation blocks empty title and bad amount', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Transactions'));
    await settle(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await settle(tester);

    await tester.ensureVisible(find.text('Save Expense'));
    await settle(tester);
    await tester.tap(find.text('Save Expense'));
    await settle(tester);

    expect(find.text('Title is required'), findsOneWidget);
    expect(find.text('Amount is required'), findsOneWidget);
    expect(await repo.getAllExpenses(), isEmpty);

    // Bad amount is rejected too.
    await tester.enterText(find.byType(TextFormField).first, 'Ok title');
    await tester.enterText(find.byType(TextFormField).at(1), 'abc');
    await tester.ensureVisible(find.text('Save Expense'));
    await settle(tester);
    await tester.tap(find.text('Save Expense'));
    await settle(tester);
    expect(find.text('Amount must be a number'), findsOneWidget);
    expect(await repo.getAllExpenses(), isEmpty);
  });

  testWidgets('search filters the transactions list', (tester) async {
    await repo.insertExpense(
      Expense(
        id: 'a',
        title: 'Bus fare',
        amount: 500,
        date: DateTime.now(),
        category: Category.seededCategories[1],
      ),
    );
    await repo.insertExpense(
      Expense(
        id: 'b',
        title: 'Movie night',
        amount: 1200,
        date: DateTime.now(),
        category: Category.seededCategories[3],
      ),
    );

    await pumpApp(tester);
    await tester.tap(find.text('Transactions'));
    await settle(tester);

    expect(find.text('Bus fare'), findsOneWidget);
    expect(find.text('Movie night'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'bus');
    await settle(tester);

    expect(find.text('Bus fare'), findsOneWidget);
    expect(find.text('Movie night'), findsNothing);

    // Clearing the query restores both rows.
    await tester.enterText(find.byType(TextField).first, '');
    await settle(tester);
    expect(find.text('Bus fare'), findsOneWidget);
    expect(find.text('Movie night'), findsOneWidget);
  });

  testWidgets('delete flow removes the expense after confirmation', (
    tester,
  ) async {
    await repo.insertExpense(
      Expense(
        id: 'del-1',
        title: 'Doomed',
        amount: 100,
        date: DateTime.now(),
        category: Category.seededCategories[0],
      ),
    );

    await pumpApp(tester);
    await tester.tap(find.text('Transactions'));
    await settle(tester);
    expect(find.text('Doomed'), findsOneWidget);

    // Tap the trailing delete icon on the tile.
    await tester.tap(find.byIcon(Icons.delete_outline));
    await settle(tester);

    // Confirmation dialog appears; confirm deletion.
    expect(find.text('Delete Expense'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await settle(tester);

    expect(find.text('Doomed'), findsNothing);
    expect(await repo.getAllExpenses(), isEmpty);
  });

  testWidgets('settings screen exposes categories, budget and data controls', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.byKey(const Key('settingsButton')));
    await settle(tester);

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Categories'), findsOneWidget);
    expect(find.byKey(const Key('addCategoryButton')), findsOneWidget);
    expect(find.byKey(const Key('saveBudgetButton')), findsOneWidget);
    expect(find.byKey(const Key('exportCsvButton')), findsOneWidget);
    expect(find.byKey(const Key('backupButton')), findsOneWidget);
    expect(find.byKey(const Key('restoreButton')), findsOneWidget);

    // Seeded categories are listed from SQLite.
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('Transport'), findsOneWidget);
  });

  testWidgets('reports period selector actually changes the period label', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('Reports'));
    await settle(tester);

    expect(find.text('Period: This Month'), findsOneWidget);

    await tester.tap(find.byKey(const Key('periodSelector')));
    await settle(tester);
    await tester.tap(find.text('This Year').last);
    await settle(tester);

    expect(find.text('Period: This Year'), findsOneWidget);
    expect(find.text('Period: This Month'), findsNothing);
  });
}
