import 'dart:io' show Platform;
import 'dart:async';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show sqfliteFfiInit, databaseFactoryFfi;

import 'package:dead_head_cost/models/expense.dart';

class ExpenseRepository {
  ExpenseRepository._private();
  static final ExpenseRepository instance = ExpenseRepository._private();

  /// Current SQLite schema / backup format version.
  static const int schemaVersion = 5;

  static Database? _database;

  /// Test hook: lets widget tests run SQLite on the same isolate so futures
  /// resolve under the fake-async test clock without `runAsync`.
  static DatabaseFactory? debugDatabaseFactoryOverride;

  Database get database {
    if (_database != null) return _database!;
    throw StateError('Database not initialized. Call initDatabase() first.');
  }

  Future<Database> initDatabase({String? directoryPath}) async {
    if (_database != null) return _database!;

    DatabaseFactory dbFactory;

    if (debugDatabaseFactoryOverride != null) {
      dbFactory = debugDatabaseFactoryOverride!;
    }
    // On desktop (Linux/macOS/Windows), use FFI-backed sqlite
    else if (Platform.isLinux || Platform.isMacOS || Platform.isWindows) {
      sqfliteFfiInit();
      dbFactory = databaseFactoryFfi;
    }
    // On Android/iOS, use the standard sqflite factory
    else {
      dbFactory = databaseFactory;
    }

    final baseDir =
        directoryPath ?? (await getApplicationDocumentsDirectory()).path;
    final dbPath = path.join(baseDir, 'dead_head_cost.db');

    _database = await dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    return _database!;
  }

  /// Closes and forgets the current database so tests can start from a
  /// clean, isolated file.
  Future<void> resetForTest() async {
    final db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        icon TEXT NOT NULL,
        color TEXT NOT NULL,
        budget INTEGER DEFAULT 0,
        created_at TEXT DEFAULT (datetime('now'))
      )
    ''');

    await db.execute('''
      CREATE TABLE expenses (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'tzs',
        category_name TEXT NOT NULL,
        category_icon TEXT NOT NULL,
        category_color TEXT NOT NULL,
        category_budget INTEGER DEFAULT 0,
        date TEXT NOT NULL,
        notes TEXT,
        payment_method TEXT,
        created_at TEXT DEFAULT (datetime('now'))
      )
    ''');

    await db.execute('''
      CREATE TABLE app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await _createIndexes(db);

    // Seed categories idempotently (IGNORE never overwrites an existing row,
    // so a custom budget survives any later seed pass).
    final allCats = Category.seededCategories;
    for (final cat in allCats) {
      await db.insert(
        'categories',
        cat.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }

  Future<void> _createIndexes(Database db) async {
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_expenses_date ON expenses(date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_expenses_category ON expenses(category_name)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_expenses_currency ON expenses(currency)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_categories_name ON categories(name)',
    );
  }

  /// Adds [column] to [table] only when it is missing (idempotent).
  /// Real errors are NOT swallowed — they propagate to the caller.
  Future<void> _ensureColumn(
    Database db,
    String table,
    String column,
    String definition,
  ) async {
    final columns = (await db.rawQuery(
      'PRAGMA table_info($table)',
    )).map((row) => row['name'] as String).toSet();
    if (!columns.contains(column)) {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Idempotent column adds: safe from any old version, no swallowed errors.
    await _ensureColumn(db, 'expenses', 'payment_method', 'TEXT');
    await _ensureColumn(db, 'expenses', 'notes', 'TEXT');
    await _ensureColumn(
      db,
      'expenses',
      'category_name',
      "TEXT NOT NULL DEFAULT 'Food'",
    );
    await _ensureColumn(
      db,
      'expenses',
      'category_icon',
      "TEXT NOT NULL DEFAULT 'lunch_dining'",
    );
    await _ensureColumn(
      db,
      'expenses',
      'category_color',
      "TEXT NOT NULL DEFAULT 'green'",
    );
    await _ensureColumn(db, 'expenses', 'category_budget', 'INTEGER DEFAULT 0');
    await _ensureColumn(
      db,
      'expenses',
      'currency',
      "TEXT NOT NULL DEFAULT 'tzs'",
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS app_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
    );

    // Seed defaults idempotently on upgrade too. IGNORE never overwrites an
    // existing row, so custom category budgets are preserved.
    for (final cat in Category.seededCategories) {
      await db.insert(
        'categories',
        cat.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }

    await _createIndexes(db);
    if (oldVersion < 5) {
      // Backfill denormalized category columns (icon AND color) from the
      // matching categories row so upgraded expenses are not left generic.
      await db.execute('''
        UPDATE expenses SET
          category_icon = COALESCE(
            (SELECT icon FROM categories WHERE categories.name = expenses.category_name),
            category_icon),
          category_color = COALESCE(
            (SELECT color FROM categories WHERE categories.name = expenses.category_name),
            category_color)
      ''');
    }
  }

  // Categories CRUD
  Future<List<Category>> getCategories() async {
    final db = instance.database;
    final result = await db.query('categories');
    return result.map((map) => Category.fromMap(map)).toList();
  }

  Future<Category> addCategory(Category category) async {
    final db = instance.database;
    return await db.transaction((txn) async {
      final existing = await txn.query(
        'categories',
        where: 'name = ?',
        whereArgs: [category.name],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        // Never replace: that would silently reset a custom budget.
        throw StateError('A category named "${category.name}" already exists');
      }
      await txn.insert('categories', category.toMap());
      return category;
    });
  }

  Future<void> renameCategory({
    required String oldName,
    required String newName,
  }) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Category name cannot be empty');
    }
    final db = instance.database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'categories',
        where: 'name = ?',
        whereArgs: [oldName],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Category "$oldName" does not exist');
      }
      if (trimmed != oldName) {
        final collision = await txn.query(
          'categories',
          where: 'name = ?',
          whereArgs: [trimmed],
          limit: 1,
        );
        if (collision.isNotEmpty) {
          throw StateError('A category named "$trimmed" already exists');
        }
      }
      final category = rows.first;
      await txn.update(
        'categories',
        {'name': trimmed},
        where: 'name = ?',
        whereArgs: [oldName],
      );
      // Keep the denormalized columns on every expense in sync, otherwise
      // renamed categories keep the old icon/color/budget snapshots.
      await txn.update(
        'expenses',
        {
          'category_name': trimmed,
          'category_icon': category['icon'],
          'category_color': category['color'],
          'category_budget': category['budget'] ?? 0,
        },
        where: 'category_name = ?',
        whereArgs: [oldName],
      );
    });
  }

  Future<void> deleteCategory(String name) async {
    final db = instance.database;
    await db.transaction((txn) async {
      final all = await txn.query('categories');
      final target = all.where((row) => row['name'] == name).toList();
      if (target.isEmpty) {
        throw StateError('Category "$name" does not exist');
      }
      // Never delete the last remaining category: the app always needs one.
      if (all.length <= 1) {
        throw StateError('Cannot delete the last remaining category');
      }

      // Reassign expenses of this category to another existing category so
      // transactions are NEVER silently deleted with their category.
      final other = all.firstWhere((row) => row['name'] != name);
      await txn.update(
        'expenses',
        {
          'category_name': other['name'],
          'category_icon': other['icon'],
          'category_color': other['color'],
          'category_budget': other['budget'] ?? 0,
        },
        where: 'category_name = ?',
        whereArgs: [name],
      );

      await txn.delete('categories', where: 'name = ?', whereArgs: [name]);
    });
  }

  /// Sets (or clears, with 0) the monthly budget for a single category.
  Future<void> setCategoryBudget(String name, int budget) async {
    final db = instance.database;
    await db.transaction((txn) async {
      await txn.update(
        'categories',
        {'budget': budget},
        where: 'name = ?',
        whereArgs: [name],
      );
      await txn.update(
        'expenses',
        {'category_budget': budget},
        where: 'category_name = ?',
        whereArgs: [name],
      );
    });
  }

  // Expenses CRUD
  Future<int> insertExpense(Expense expense) async {
    final db = instance.database;
    return await db.insert(
      'expenses',
      expense.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Expense>> getAllExpenses() async {
    final db = instance.database;
    final result = await db.query('expenses', orderBy: 'date DESC');
    return result.map((map) => Expense.fromMap(map)).toList();
  }

  Future<List<Expense>> getExpensesByDateRange(
    DateTime start,
    DateTime end,
  ) async {
    // end is inclusive, so add one day (exclusive bound)
    final endAdjusted = DateTime(end.year, end.month, end.day + 1);
    final db = instance.database;
    final result = await db.query(
      'expenses',
      where: 'date >= ? AND date < ?',
      whereArgs: [
        DateTime(start.year, start.month, start.day).toIso8601String(),
        endAdjusted.toIso8601String(),
      ],
      orderBy: 'date DESC',
    );
    return result.map((map) => Expense.fromMap(map)).toList();
  }

  Future<List<Expense>> getExpensesByCategory(String categoryName) async {
    final db = instance.database;
    final result = await db.query(
      'expenses',
      where: 'category_name = ?',
      whereArgs: [categoryName],
      orderBy: 'date DESC',
    );
    return result.map((map) => Expense.fromMap(map)).toList();
  }

  Future<Expense?> getExpense(String id) async {
    final db = instance.database;
    final result = await db.query('expenses', where: 'id = ?', whereArgs: [id]);
    if (result.isEmpty) return null;
    return Expense.fromMap(result.first);
  }

  Future<int> updateExpense(Expense expense) async {
    final db = instance.database;
    return await db.update(
      'expenses',
      expense.toMap(),
      where: 'id = ?',
      whereArgs: [expense.id],
    );
  }

  Future<int> deleteExpense(String id) async {
    final db = instance.database;
    return await db.delete('expenses', where: 'id = ?', whereArgs: [id]);
  }

  // Search expenses
  Future<List<Expense>> searchExpenses(String query) async {
    final db = instance.database;
    final result = await db.query(
      'expenses',
      where: 'title LIKE ?',
      whereArgs: ['%$query%'],
      orderBy: 'date DESC',
    );
    return result.map((map) => Expense.fromMap(map)).toList();
  }

  // Date range getters
  Future<List<Expense>> get expensesForCurrentMonth {
    final now = DateTime.now();
    return getExpensesByDateRange(DateTime(now.year, now.month, 1), now);
  }

  Future<List<Expense>> get expensesForToday {
    final now = DateTime.now();
    return getExpensesByDateRange(
      DateTime(now.year, now.month, now.day),
      DateTime.now(),
    );
  }

  // Budget methods
  Future<int> getTotalAmountForCategory(String categoryName) async {
    final db = instance.database;
    final result = await db.rawQuery(
      'SELECT SUM(amount) FROM expenses WHERE category_name = ?',
      [categoryName],
    );
    return result.first.values.first as int? ?? 0;
  }

  Future<int> getTotalAmountForMonth() async {
    final db = instance.database;
    final now = DateTime.now();
    final result = await db.rawQuery(
      'SELECT SUM(amount) FROM expenses WHERE date >= ? AND date < ?',
      [
        DateTime(now.year, now.month, 1).toIso8601String(),
        DateTime(now.year, now.month + 1, 1).toIso8601String(),
      ],
    );
    return result.first.values.first as int? ?? 0;
  }

  // App settings
  Future<String?> getSetting(String key) async {
    final db = instance.database;
    final result = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: [key],
    );
    if (result.isEmpty) return null;
    return result.first['value'] as String?;
  }

  Future<void> setSetting(String key, String value) async {
    final db = instance.database;
    await db.insert('app_settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // JSON backup
  Future<Map<String, dynamic>> exportData() async {
    final categories = await getCategories();
    final expenses = await getAllExpenses();
    final settingRows = await instance.database.query('app_settings');
    final settings = <String, String>{
      for (final row in settingRows)
        row['key'] as String: row['value'] as String,
    };

    return {
      'version': schemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'categories': categories.map((c) => c.toMap()).toList(),
      'expenses': expenses.map((e) => e.toMap()).toList(),
      'settings': settings,
    };
  }

  /// Validates a backup payload before any data is touched.
  /// Throws [FormatException] with a human-readable reason when invalid.
  void validateBackup(Map<String, dynamic> data) {
    final version = data['version'];
    if (version is! int || version < 1) {
      throw const FormatException('Backup has no valid version');
    }
    if (version > schemaVersion) {
      throw const FormatException(
        'Backup was created by a newer app version and cannot be restored',
      );
    }

    final categories = data['categories'];
    if (categories is! List) {
      throw const FormatException('Backup is missing the categories list');
    }
    final categoryNames = <String>{};
    for (final entry in categories) {
      if (entry is! Map) {
        throw const FormatException('Backup contains an invalid category');
      }
      final name = entry['name'];
      if (name is! String || name.trim().isEmpty) {
        throw const FormatException(
          'Backup contains a category without a name',
        );
      }
      if (!categoryNames.add(name)) {
        throw FormatException('Backup contains duplicate category "$name"');
      }
      if (entry.containsKey('budget') && entry['budget'] is! int) {
        throw FormatException('Category "$name" has an invalid budget value');
      }
    }

    final expenses = data['expenses'];
    if (expenses is! List) {
      throw const FormatException('Backup is missing the expenses list');
    }
    final seenIds = <String>{};
    for (final entry in expenses) {
      if (entry is! Map) {
        throw const FormatException('Backup contains an invalid expense');
      }
      final id = entry['id'];
      if (id is! String || id.isEmpty) {
        throw const FormatException('Backup contains an expense without an id');
      }
      if (!seenIds.add(id)) {
        throw FormatException('Backup contains duplicate expense id "$id"');
      }
      final title = entry['title'];
      if (title is! String || title.trim().isEmpty) {
        throw FormatException('Expense "$id" has no title');
      }
      final amount = entry['amount'];
      if (amount is! int) {
        throw FormatException('Expense "$id" has a non-integer amount');
      }
      final date = entry['date'];
      if (date is! String || DateTime.tryParse(date) == null) {
        throw FormatException('Expense "$id" has an invalid date');
      }
      final categoryName = entry['category_name'];
      if (categoryName is! String || categoryName.isEmpty) {
        throw FormatException('Expense "$id" has no category');
      }
      if (!categoryNames.contains(categoryName)) {
        throw FormatException(
          'Expense "$id" references unknown category "$categoryName"',
        );
      }
    }

    final settings = data['settings'];
    if (settings != null) {
      if (settings is! Map) {
        throw const FormatException('Backup contains invalid settings');
      }
      for (final entry in settings.entries) {
        if (entry.key is! String || entry.value is! String) {
          throw const FormatException('Backup contains an invalid setting');
        }
      }
    }
  }

  Future<void> importData(Map<String, dynamic> data) async {
    validateBackup(data); // throws FormatException before touching data
    final db = instance.database;
    await db.transaction((txn) async {
      await txn.delete('expenses');
      await txn.delete('categories');

      final categories = data['categories'] as List? ?? const [];
      if (categories.isEmpty) {
        // Empty backups still need at least one category to stay usable.
        for (final cat in Category.seededCategories) {
          await txn.insert('categories', cat.toMap());
        }
      } else {
        for (final cat in categories) {
          await txn.insert('categories', Map<String, dynamic>.from(cat as Map));
        }
      }

      if (data['expenses'] != null) {
        for (final exp in (data['expenses'] as List)) {
          await txn.insert('expenses', Map<String, dynamic>.from(exp as Map));
        }
      }

      // Restore app settings in the same transaction. Backups without a
      // settings map (older exports) leave the current settings untouched.
      if (data['settings'] != null) {
        await txn.delete('app_settings');
        for (final entry in (data['settings'] as Map).entries) {
          await txn.insert('app_settings', {
            'key': entry.key,
            'value': entry.value,
          });
        }
      }
    });
  }

  // CSV export
  Future<List<List<String>>> exportToCsv() async {
    final expenses = await getAllExpenses();

    final rows = <List<String>>[
      [
        'ID',
        'Title',
        'Amount',
        'Currency',
        'Category',
        'Date',
        'Notes',
        'Payment Method',
      ],
    ];

    for (final exp in expenses) {
      rows.add([
        exp.id,
        exp.title,
        exp.formattedAmount,
        exp.currency.code,
        exp.category.name,
        exp.formattedDate,
        exp.notes.isNotEmpty ? exp.notes : '',
        exp.paymentMethod.isNotEmpty ? exp.paymentMethod : '',
      ]);
    }

    return rows;
  }

  // Clear all data (with confirmation handled by UI).
  // Expenses and settings are wiped; categories are reset to the seeded
  // defaults so the app remains usable afterwards.
  Future<void> clearAllData() async {
    final db = instance.database;
    await db.transaction((txn) async {
      await txn.delete('expenses');
      await txn.delete('categories');
      await txn.delete('app_settings');
      for (final cat in Category.seededCategories) {
        await txn.insert(
          'categories',
          cat.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }
}
