import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dead_head_cost/models/expense.dart';
import 'package:dead_head_cost/services/expense_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final repo = ExpenseRepository.instance;
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dhc_repo_test');
    await repo.resetForTest();
    await repo.initDatabase(directoryPath: tempDir.path);
  });

  tearDown(() async {
    await repo.resetForTest();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  Expense makeExpense({
    required String id,
    String title = 'Test',
    int amount = 1000,
    DateTime? date,
    Category? category,
  }) => Expense(
    id: id,
    title: title,
    amount: amount,
    date: date ?? DateTime(2024, 5, 10, 12),
    category: category ?? Category.seededCategories[0],
  );

  group('schema & seeding', () {
    test('fresh database seeds all7 categories', () async {
      final cats = await repo.getCategories();
      expect(cats, hasLength(7));
      expect(cats.map((c) => c.name), contains('Food'));
      expect(cats.map((c) => c.name), contains('Offerings'));
    });
  });

  group('expense CRUD', () {
    test('insert/read/update/delete preserves the ID', () async {
      await repo.insertExpense(makeExpense(id: 'id-1', title: 'Lunch'));

      var all = await repo.getAllExpenses();
      expect(all, hasLength(1));
      expect(all.first.id, 'id-1');

      final fetched = await repo.getExpense('id-1');
      expect(fetched, isNotNull);
      expect(fetched!.id, 'id-1');
      expect(fetched.title, 'Lunch');
      expect(fetched.amount, 1000);

      // Update with the same ID must not create a second row.
      await repo.updateExpense(
        makeExpense(id: 'id-1', title: 'Lunch renamed', amount: 1600),
      );
      all = await repo.getAllExpenses();
      expect(all, hasLength(1));
      expect(all.first.id, 'id-1');
      expect(all.first.title, 'Lunch renamed');
      expect(all.first.amount, 1600);

      await repo.deleteExpense('id-1');
      expect(await repo.getExpense('id-1'), isNull);
      expect(await repo.getAllExpenses(), isEmpty);
    });

    test('round-trip through SQLite keeps id, amount and currency', () async {
      final original = Expense(
        id: 'round-trip',
        title: 'Taxi',
        amount: 4321,
        date: DateTime(2024, 6, 2, 8, 30),
        category: Category.seededCategories[1],
        currency: Currency.usd,
        notes: 'airport',
        paymentMethod: 'card',
      );
      await repo.insertExpense(original);
      final loaded = await repo.getExpense('round-trip');
      expect(loaded, isNotNull);
      expect(loaded!.id, 'round-trip');
      expect(loaded.amount, 4321);
      expect(loaded.currency, Currency.usd);
      expect(loaded.category.name, 'Transport');
      expect(loaded.notes, 'airport');
      expect(loaded.paymentMethod, 'card');
      expect(loaded.date, original.date);
    });

    test('searchExpenses matches by title', () async {
      await repo.insertExpense(makeExpense(id: 's1', title: 'Bus fare'));
      await repo.insertExpense(makeExpense(id: 's2', title: 'Movie night'));
      final result = await repo.searchExpenses('bus');
      expect(result, hasLength(1));
      expect(result.first.id, 's1');
    });

    test('getExpensesByDateRange only returns rows inside the range', () async {
      await repo.insertExpense(
        makeExpense(id: 'old', date: DateTime(2024, 1, 5)),
      );
      await repo.insertExpense(
        makeExpense(id: 'in', date: DateTime(2024, 5, 10)),
      );
      await repo.insertExpense(
        makeExpense(id: 'new', date: DateTime(2024, 9, 1)),
      );

      final result = await repo.getExpensesByDateRange(
        DateTime(2024, 5, 1),
        DateTime(2024, 5, 31),
      );
      expect(result.map((e) => e.id), ['in']);
    });
  });

  group('category management', () {
    test('renameCategory moves expenses to the new name', () async {
      await repo.insertExpense(makeExpense(id: 'r1'));
      await repo.renameCategory(oldName: 'Food', newName: 'Groceries');

      final e = await repo.getExpense('r1');
      expect(e!.category.name, 'Groceries');
      final cats = await repo.getCategories();
      expect(cats.map((c) => c.name), contains('Groceries'));
      expect(cats.map((c) => c.name), isNot(contains('Food')));
    });

    test('deleteCategory reassigns expenses and never deletes them', () async {
      await repo.addCategory(
        const Category(name: 'Pets', icon: 'pets', color: 'brown'),
      );
      await repo.insertExpense(
        makeExpense(
          id: 'pet-1',
          title: 'Dog food',
          category: const Category(name: 'Pets', icon: 'pets', color: 'brown'),
        ),
      );

      await repo.deleteCategory('Pets');

      // The transaction survives; it just points at another category.
      final all = await repo.getAllExpenses();
      expect(all, hasLength(1));
      expect(all.first.id, 'pet-1');
      expect(all.first.category.name, isNot('Pets'));

      final cats = await repo.getCategories();
      expect(cats.map((c) => c.name), isNot(contains('Pets')));
    });

    test('refuses to delete the last remaining category', () async {
      final cats = await repo.getCategories();
      // Delete until one remains.
      for (final cat in cats.take(cats.length - 1)) {
        await repo.deleteCategory(cat.name);
      }
      final remaining = await repo.getCategories();
      expect(remaining, hasLength(1));
      await expectLater(
        repo.deleteCategory(remaining.single.name),
        throwsA(isA<StateError>()),
      );
      expect(await repo.getCategories(), hasLength(1));
    });

    test('setCategoryBudget updates only that category', () async {
      await repo.setCategoryBudget('Food', 50000);
      final cats = await repo.getCategories();
      final food = cats.firstWhere((c) => c.name == 'Food');
      final transport = cats.firstWhere((c) => c.name == 'Transport');
      expect(food.budget, 50000);
      expect(transport.budget, 0);
    });
  });

  group('settings & totals', () {
    test('setting/getting a value round-trips', () async {
      expect(await repo.getSetting('monthly_budget'), isNull);
      await repo.setSetting('monthly_budget', '100000');
      expect(await repo.getSetting('monthly_budget'), '100000');
      await repo.setSetting('monthly_budget', '0');
      expect(await repo.getSetting('monthly_budget'), '0');
    });

    test('getTotalAmountForMonth sums integer minor units', () async {
      await repo.insertExpense(
        makeExpense(id: 't1', amount: 1000, date: DateTime.now()),
      );
      await repo.insertExpense(
        makeExpense(id: 't2', amount: 2500, date: DateTime.now()),
      );
      await repo.insertExpense(
        makeExpense(id: 't3', amount: 999, date: DateTime(2001, 1, 1)),
      );
      final total = await repo.getTotalAmountForMonth();
      expect(total, 3500);
      expect(total, isA<int>());
    });
  });

  group('backup export / validation / atomic restore', () {
    test('export → import round-trip preserves ids and amounts', () async {
      await repo.insertExpense(
        makeExpense(id: 'b1', title: 'Rent', amount: 75000),
      );
      await repo.insertExpense(
        makeExpense(id: 'b2', title: 'Fuel', amount: 3200),
      );

      final backup = await repo.exportData();
      expect(backup['version'], 5);

      // Wipe, then restore.
      await repo.clearAllData();
      expect(await repo.getAllExpenses(), isEmpty);

      await repo.importData(backup);
      final restored = await repo.getAllExpenses();
      expect(restored, hasLength(2));
      expect(restored.map((e) => e.id).toSet(), {'b1', 'b2'});
      expect(restored.firstWhere((e) => e.id == 'b1').amount, 75000);
      expect(restored.firstWhere((e) => e.id == 'b2').title, 'Fuel');
    });

    test('validateBackup rejects malformed payloads', () async {
      expect(() => repo.validateBackup({}), throwsFormatException);
      expect(
        () => repo.validateBackup({'version': 5, 'categories': 'nope'}),
        throwsFormatException,
      );
      expect(
        () => repo.validateBackup({
          'version': 5,
          'categories': [],
          'expenses': 'nope',
        }),
        throwsFormatException,
      );
      // Expense without id
      expect(
        () => repo.validateBackup({
          'version': 5,
          'categories': [],
          'expenses': [
            {
              'title': 'x',
              'amount': 1,
              'date': '2024-01-01',
              'category_name': 'Food',
            },
          ],
        }),
        throwsFormatException,
      );
      // Duplicate ids
      expect(
        () => repo.validateBackup({
          'version': 5,
          'categories': [],
          'expenses': [_row('dup'), _row('dup')],
        }),
        throwsFormatException,
      );
      // Non-integer amount
      expect(
        () => repo.validateBackup({
          'version': 5,
          'categories': [],
          'expenses': [
            {..._row('a'), 'amount': 'lots'},
          ],
        }),
        throwsFormatException,
      );
      // Bad date
      expect(
        () => repo.validateBackup({
          'version': 5,
          'categories': [],
          'expenses': [
            {..._row('a'), 'date': 'not-a-date'},
          ],
        }),
        throwsFormatException,
      );
      // Missing version
      expect(
        () => repo.validateBackup({
          'categories': [],
          'expenses': [_row('a')],
        }),
        throwsFormatException,
      );
    });

    test(
      'invalid import is rejected atomically: existing data untouched',
      () async {
        await repo.insertExpense(makeExpense(id: 'keep-me', title: 'Keeper'));

        final bad = {
          'version': 5,
          'categories': <Map<String, dynamic>>[],
          'expenses': [
            {..._row('evil'), 'amount': 'not-an-int'},
          ],
        };

        await expectLater(
          repo.importData(bad),
          throwsA(isA<FormatException>()),
        );

        final all = await repo.getAllExpenses();
        expect(all, hasLength(1));
        expect(all.first.id, 'keep-me');
        expect(all.first.title, 'Keeper');
      },
    );

    test('clearAllData wipes expenses and reseeds categories', () async {
      await repo.setSetting('monthly_budget', '500');
      await repo.insertExpense(makeExpense(id: 'c1'));

      await repo.clearAllData();

      expect(await repo.getAllExpenses(), isEmpty);
      expect(await repo.getSetting('monthly_budget'), isNull);
      final cats = await repo.getCategories();
      expect(cats, hasLength(7), reason: 'categories reseeded after clear');
      expect(cats.map((c) => c.name), contains('Food'));
    });
  });

  group('migrations', () {
    test('legacy version-1 database upgrades to the current schema', () async {
      // Start from a clean directory with a legacy (v1) schema.
      await repo.resetForTest();
      sqfliteFfiInit();
      final dbPath = p.join(tempDir.path, 'dead_head_cost.db');
      if (File(dbPath).existsSync()) {
        File(dbPath).deleteSync();
      }

      final legacyDb = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute(
              "CREATE TABLE categories (id INTEGER PRIMARY KEY AUTOINCREMENT, "
              "name TEXT NOT NULL UNIQUE, icon TEXT NOT NULL, color TEXT NOT NULL, "
              "budget INTEGER DEFAULT 0)",
            );
            await db.execute(
              "CREATE TABLE expenses (id TEXT PRIMARY KEY, title TEXT NOT NULL, "
              "amount INTEGER NOT NULL, date TEXT NOT NULL)",
            );
          },
        ),
      );
      await legacyDb.close();

      // Opening through the repository runs _onUpgrade 1 → 5.
      await repo.initDatabase(directoryPath: tempDir.path);

      final columns = (await repo.database.rawQuery(
        'PRAGMA table_info(expenses)',
      )).map((r) => r['name']).toList();
      expect(
        columns,
        containsAll([
          'payment_method',
          'notes',
          'category_name',
          'category_icon',
          'category_color',
          'category_budget',
        ]),
      );

      final tables = (await repo.database.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table'",
      )).map((r) => r['name']).toList();
      expect(tables, contains('app_settings'));

      // And the upgraded schema accepts modern writes.
      await repo.insertExpense(makeExpense(id: 'm1', title: 'Post-migration'));
      final loaded = await repo.getExpense('m1');
      expect(loaded, isNotNull);
      expect(loaded!.id, 'm1');
      expect(loaded.category.name, 'Food');
    });
  });
}

Map<String, dynamic> _row(String id) => {
  'id': id,
  'title': 'x',
  'amount': 100,
  'date': '2024-01-01T00:00:00.000',
  'category_name': 'Food',
};
