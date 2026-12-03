import 'package:flutter_test/flutter_test.dart';
import 'package:dead_head_cost/models/expense.dart';

void main() {
  group('parseAmountToMinorUnits (money → integer minor units)', () {
    test('parses major units into cents/minor units', () {
      expect(parseAmountToMinorUnits('12.50'), 1250);
      expect(parseAmountToMinorUnits('25'), 2500);
      expect(parseAmountToMinorUnits('0.01'), 1);
      expect(parseAmountToMinorUnits('0.1'), 10);
      expect(parseAmountToMinorUnits(' 7 '), 700);
    });

    test('rejects invalid or non-positive input', () {
      expect(() => parseAmountToMinorUnits('abc'), throwsFormatException);
      expect(() => parseAmountToMinorUnits(''), throwsFormatException);
      expect(() => parseAmountToMinorUnits('0'), throwsFormatException);
      expect(() => parseAmountToMinorUnits('-5'), throwsFormatException);
    });
  });

  group('validation', () {
    test('validateTitle', () {
      expect(validateTitle(''), 'Title is required');
      expect(validateTitle('   '), 'Title is required');
      expect(validateTitle('x' * 51), 'Title must be 50 characters or fewer');
      expect(validateTitle('Lunch'), isNull);
    });

    test('validateAmount', () {
      expect(validateAmount(''), 'Amount is required');
      expect(validateAmount('abc'), 'Amount must be a number');
      expect(validateAmount('0'), 'Amount must be greater than zero');
      expect(validateAmount('-3'), 'Amount must be greater than zero');
      expect(validateAmount('12.34'), isNull);
      expect(validateAmount('0.01'), isNull);
    });

    test('validateExpenseInput combines both checks', () {
      expect(
        validateExpenseInput(title: '', amountText: '5'),
        'Title is required',
      );
      expect(
        validateExpenseInput(title: 'ok', amountText: 'x'),
        'Amount must be a number',
      );
      expect(validateExpenseInput(title: 'ok', amountText: '5'), isNull);
    });
  });

  group('currency formatting (integer minor units)', () {
    Expense expense(int amount, {Currency currency = Currency.tzs}) => Expense(
      title: 't',
      amount: amount,
      date: DateTime(2024, 5, 1),
      category: Category.seededCategories[0],
      currency: currency,
    );

    test('TZS whole amounts', () {
      expect(expense(1500).formattedAmount, 'TSh15');
      expect(expense(0).formattedAmount, 'TSh0');
    });

    test('TZS with cents', () {
      expect(expense(1234).formattedAmount, 'TSh12.34');
      expect(expense(5).formattedAmount, 'TSh0.05');
    });

    test('negative amounts keep the sign', () {
      expect(expense(-500).formattedAmount, '-TSh5');
    });

    test('other currencies use their own symbol', () {
      expect(expense(1200, currency: Currency.usd).formattedAmount, '\$12');
      expect(expense(1234, currency: Currency.eur).formattedAmount, '€12.34');
      expect(expense(1200, currency: Currency.gbp).formattedAmount, '£12');
    });

    test('toMap stores amount as an int (minor units)', () {
      expect(expense(1234).toMap()['amount'], 1234);
      expect(expense(1234).toMap()['amount'], isA<int>());
    });
  });

  group('Expense.fromMap', () {
    Map<String, dynamic> row({String id = 'exp-123'}) => {
      'id': id,
      'title': 'Bus',
      'amount': 2500,
      'currency': 'usd',
      'category_name': 'Transport',
      'category_icon': 'directions_car',
      'category_color': 'blue',
      'category_budget': 0,
      'date': '2024-05-01T10:00:00.000',
      'notes': 'commute',
      'payment_method': 'cash',
    };

    test('preserves the ID from the database row', () {
      final e = Expense.fromMap(row());
      expect(e.id, 'exp-123');
      expect(e.title, 'Bus');
      expect(e.amount, 2500);
      expect(e.currency, Currency.usd);
      expect(e.notes, 'commute');
      expect(e.paymentMethod, 'cash');
    });

    test('round-trips through toMap without losing the ID', () {
      final e = Expense.fromMap(row());
      final again = Expense.fromMap(e.toMap());
      expect(again.id, 'exp-123');
      expect(again.amount, 2500);
      expect(again.date, e.date);
    });

    test('preserves custom (non-seeded) category fields', () {
      final e = Expense.fromMap({
        ...row(),
        'category_name': 'Pets',
        'category_icon': 'pets',
        'category_color': 'brown',
      });
      expect(e.category.name, 'Pets');
      expect(e.category.icon, 'pets');
      expect(e.category.color, 'brown');
    });

    test('generates an ID when the row has none', () {
      final e = Expense.fromMap({...row(), 'id': null});
      expect(e.id, isNotEmpty);
    });

    test('unknown currency falls back to TZS', () {
      final e = Expense.fromMap({...row(), 'currency': 'jpy'});
      expect(e.currency, Currency.tzs);
    });
  });

  group('DateOnly', () {
    test('ignores time-of-day in equality', () {
      final a = DateOnly(DateTime(2024, 5, 1, 23, 59));
      final b = DateOnly(DateTime(2024, 5, 1, 0, 1));
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(DateOnly(DateTime(2024, 5, 2))));
      expect(a.toString(), '2024-05-01');
    });
  });

  group('Expense.copy', () {
    test('keeps the original ID', () {
      final original = Expense(
        id: 'keep-me',
        title: 'Old',
        amount: 100,
        date: DateTime(2024, 1, 1),
        category: Category.seededCategories[0],
      );
      final copy = Expense.copy(
        id: original.id,
        title: 'New',
        amount: 200,
        date: original.date,
        category: original.category,
      );
      expect(copy.id, 'keep-me');
      expect(copy.title, 'New');
      expect(copy.amount, 200);
    });
  });
}
