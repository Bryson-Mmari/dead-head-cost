import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

final formater = DateFormat.yMd();

// Currency enum with symbols
enum Currency { tzs, usd, eur, gbp }

extension CurrencyExtension on Currency {
  String get symbol {
    switch (this) {
      case Currency.tzs:
        return 'TSh';
      case Currency.usd:
        return '\$';
      case Currency.eur:
        return '€';
      case Currency.gbp:
        return '£';
    }
  }

  String get flag {
    switch (this) {
      case Currency.tzs:
        return '🇹🇿';
      case Currency.usd:
        return '🇺🇸';
      case Currency.eur:
        return '🇪🇺';
      case Currency.gbp:
        return '🇬🇧';
    }
  }

  String get code {
    switch (this) {
      case Currency.tzs:
        return 'TZS';
      case Currency.usd:
        return 'USD';
      case Currency.eur:
        return 'EUR';
      case Currency.gbp:
        return 'GBP';
    }
  }

  String get label {
    switch (this) {
      case Currency.tzs:
        return 'Tanzanian Shilling';
      case Currency.usd:
        return 'US Dollar';
      case Currency.eur:
        return 'Euro';
      case Currency.gbp:
        return 'British Pound';
    }
  }
}

/// Parses a stored currency value (code or descriptive label, any case).
Currency? currencyFromString(String? value) {
  final normalized = (value ?? '').trim().toLowerCase();
  if (normalized.isEmpty) return null;
  for (final currency in Currency.values) {
    if (currency.code.toLowerCase() == normalized ||
        currency.label.toLowerCase() == normalized) {
      return currency;
    }
  }
  return null;
}

// Category model for database/repository layer
class Category {
  const Category({
    required this.name,
    required this.icon,
    required this.color,
    this.budget = 0,
  });

  final String name;
  final String icon;
  final String color;
  final int budget; // in minor units, 0 = no budget

  Map<String, dynamic> toMap() {
    return {'name': name, 'icon': icon, 'color': color, 'budget': budget};
  }

  factory Category.fromMap(Map<String, dynamic> map) {
    return Category(
      name: map['name'] as String,
      icon: map['icon'] as String,
      color: map['color'] as String,
      budget: (map['budget'] ?? 0) as int,
    );
  }

  // Public getter for all seeded categories
  static List<Category> get seededCategories => _seededCategoriesAll;

  // Internal - seeded categories list
  static const List<Category> _seededCategoriesAll = [
    Category(name: 'Food', icon: 'lunch_dining', color: 'green', budget: 0),
    Category(
      name: 'Transport',
      icon: 'directions_car',
      color: 'blue',
      budget: 0,
    ),
    Category(
      name: 'Travel',
      icon: 'flight_takeoff',
      color: 'purple',
      budget: 0,
    ),
    Category(name: 'Entertainment', icon: 'movie', color: 'orange', budget: 0),
    Category(name: 'Accessories', icon: 'computer', color: 'teal', budget: 0),
    Category(name: 'Work', icon: 'work', color: 'amber', budget: 0),
    Category(
      name: 'Offerings',
      icon: 'wallet_giftcard',
      color: 'brown',
      budget: 0,
    ),
  ];
}

const Uuid uuid = Uuid();

class Expense {
  Expense({
    required this.title,
    required this.amount,
    required this.date,
    required this.category,
    this.currency = Currency.tzs,
    this.notes = '',
    this.paymentMethod = '',
    String? id,
  }) : id = id ?? uuid.v4();

  Expense.copy({
    required this.id,
    required this.title,
    required this.amount,
    required this.date,
    required this.category,
    this.currency = Currency.tzs,
    this.notes = '',
    this.paymentMethod = '',
  });

  final String id;
  final String title;
  final int amount; // stored in minor units (tikala/cents/pence)
  final DateTime date;
  final Category category;
  final Currency currency;
  final String notes;
  final String paymentMethod;

  String get formattedAmount => formatMinorUnits(amount, currency);

  String get formattedAmountWithFlag {
    return '${currency.flag} $formattedAmount';
  }

  String get formattedDate {
    return formater.format(date);
  }

  DateOnly get dateOnly => DateOnly(date);

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'amount': amount,
      'currency': currency.code.toLowerCase(),
      'category_name': category.name,
      'category_icon': category.icon,
      'category_color': category.color,
      'category_budget': category.budget,
      'date': date.toIso8601String(),
      'notes': notes,
      'payment_method': paymentMethod,
    };
  }

  factory Expense.fromMap(Map<String, dynamic> map) {
    // Accept codes ('TZS'/'usd') and legacy descriptive labels.
    final currency =
        currencyFromString(map['currency'] as String?) ?? Currency.tzs;
    // Rebuild the category from the row's own denormalized columns so
    // custom (non-seeded) categories round-trip with their real name.
    final category = Category(
      name: map['category_name'] as String? ?? 'Food',
      icon: map['category_icon'] as String? ?? 'lunch_dining',
      color: map['category_color'] as String? ?? 'green',
      budget: (map['category_budget'] ?? 0) as int,
    );
    return Expense(
      title: map['title'] as String,
      amount: (map['amount'] ?? 0) as int,
      date: DateTime.parse(map['date'] as String),
      category: category,
      currency: currency,
      notes: map['notes'] as String? ?? '',
      paymentMethod: map['payment_method'] as String? ?? '',
      id: map['id'] as String?, // PRESERVE existing ID from DB
    );
  }

  @override
  String toString() {
    return 'Expense(id: $id, title: $title, amount: $formattedAmount, date: $formattedDate)';
  }
}

// Date-only helper (no time component, avoids timezone issues)
class DateOnly {
  DateOnly(DateTime dateTime) : date = _normalize(dateTime);

  static DateTime _normalize(DateTime dt) {
    return DateTime(dt.year, dt.month, dt.day);
  }

  final DateTime date;

  int get month => date.month;
  int get year => date.year;

  @override
  String toString() =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DateOnly &&
          other.date.year == date.year &&
          other.date.month == date.month &&
          other.date.day == date.day;

  @override
  int get hashCode => date.year ^ date.month ^ date.day;
}

/// Formats integer minor units with [currency]'s symbol using only integer
/// arithmetic (no floating point anywhere in the money path).
String formatMinorUnits(int amountInMinorUnits, Currency currency) {
  final absAmount = amountInMinorUnits.abs();
  final major = absAmount ~/ 100;
  final cents = absAmount % 100;
  final sign = amountInMinorUnits < 0 ? '-' : '';
  final centsPart = cents > 0 ? '.${cents.toString().padLeft(2, '0')}' : '';
  return '$sign${currency.symbol}$major$centsPart';
}

/// Pure input validation for the expense form (also used by tests).
/// Returns an error message, or `null` when valid.
String? validateTitle(String title) {
  if (title.trim().isEmpty) return 'Title is required';
  if (title.trim().length > 50) return 'Title must be 50 characters or fewer';
  return null;
}

final RegExp _amountPattern = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$');

/// Exact string-based money parsing: 1–2 decimal digits, integers only.
/// Returns integer minor units, or `null` when the text is malformed
/// (letters, signs, more than 2 decimal places, empty, ...).
int? parseMinorUnitsOrNull(String amountText) {
  final text = amountText.trim();
  final match = _amountPattern.firstMatch(text);
  if (match == null) return null;
  final whole = int.parse(match.group(1)!);
  final fraction = match.group(2);
  final fractionUnits = fraction == null
      ? 0
      : int.parse(fraction.padRight(2, '0'));
  return whole * 100 + fractionUnits;
}

/// [amountText] is the raw major-unit amount (e.g. "12.50").
String? validateAmount(String amountText) {
  final text = amountText.trim();
  if (text.isEmpty) return 'Amount is required';
  if (text.startsWith('-')) return 'Amount must be greater than zero';
  final minor = parseMinorUnitsOrNull(text);
  if (minor == null) {
    if (RegExp(r'^\d+\.\d{3,}$').hasMatch(text)) {
      return 'Amount allows at most 2 decimal places';
    }
    return 'Amount must be a number';
  }
  if (minor <= 0) return 'Amount must be greater than zero';
  return null;
}

String? validateExpenseInput({
  required String title,
  required String amountText,
}) => validateTitle(title) ?? validateAmount(amountText);

/// Converts a major-unit amount string to integer minor units (cents) using
/// exact integer/string arithmetic — never floating point.
/// Throws [FormatException] when the input is not a valid positive amount.
int parseAmountToMinorUnits(String amountText) {
  final text = amountText.trim();
  if (text.startsWith('-')) {
    throw const FormatException('Amount must be greater than zero');
  }
  final minor = parseMinorUnitsOrNull(text);
  if (minor == null) throw const FormatException('Amount must be a number');
  if (minor <= 0) {
    throw const FormatException('Amount must be greater than zero');
  }
  return minor;
}

extension DateTimeExtension on DateTime {
  DateTime get startingMonth => DateTime(year, month, 1);
  DateTime get endingMonth =>
      DateTime(year, month + 1, 1).subtract(const Duration(microseconds: 1));
}
