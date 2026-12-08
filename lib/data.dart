import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

final dataChanged = ValueNotifier<int>(0);
const _uuid = Uuid();
String newId() => _uuid.v4();

final _inr =
    NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);
String rupees(int paise) => _inr.format(paise / 100);

/// "250", "99.5", "1,200.75" -> paise. Galat input par null.
int? parsePaise(String input) {
  final s = input.trim().replaceAll(',', '');
  final m = RegExp(r'^(\d{1,10})(?:\.(\d{1,2}))?$').firstMatch(s);
  if (m == null) return null;
  final rupee = int.parse(m.group(1)!);
  final frac = (m.group(2) ?? '').padRight(2, '0');
  return rupee * 100 + int.parse(frac);
}

const accountTypes = <String, String>{
  'cash': 'Cash Wallet',
  'savings': 'Savings Bank Account',
  'current': 'Current Bank Account',
  'credit_card': 'Credit Card',
  'wallet': 'Digital Wallet',
  'other': 'Other Account',
};

class Account {
  final String id, name, type;
  final int openingPaise, balancePaise;
  const Account({
    required this.id,
    required this.name,
    required this.type,
    required this.openingPaise,
    required this.balancePaise,
  });
  bool get isCredit => type == 'credit_card';
}

class Category {
  final String id, name, kind;
  const Category(this.id, this.name, this.kind);
}

class Txn {
  final String id, type, accountId, note;
  final String? toAccountId, categoryId, accountName, toAccountName, categoryName;
  final int amountPaise;
  final DateTime date;

  const Txn({
    required this.id,
    required this.type,
    required this.accountId,
    required this.note,
    required this.amountPaise,
    required this.date,
    this.toAccountId,
    this.categoryId,
    this.accountName,
    this.toAccountName,
    this.categoryName,
  });

  factory Txn.fromRow(Map<String, Object?> r) => Txn(
        id: r['id'] as String,
        type: r['type'] as String,
        accountId: r['account_id'] as String,
        toAccountId: r['to_account_id'] as String?,
        categoryId: r['category_id'] as String?,
        amountPaise: (r['amount_paise'] as num).toInt(),
        date: DateTime.fromMillisecondsSinceEpoch(r['occurred_at'] as int),
        note: (r['note'] as String?) ?? '',
        accountName: r['account_name'] as String?,
        toAccountName: r['to_account_name'] as String?,
        categoryName: r['category_name'] as String?,
      );
}

class MonthSummary {
  final int incomePaise, expensePaise;
  final List<MapEntry<String, int>> byCategory;
  const MonthSummary(this.incomePaise, this.expensePaise, this.byCategory);
}

class Db {
  Db._();
  static final Future<Database> _db = _open();

  static const _incomeCats = [
    'Salary', 'Freelance Income', 'Business Income', 'Commission',
    'Interest Income', 'Rental Income', 'Gift', 'Other Income',
  ];
  static const _expenseCats = [
    'Food & Dining', 'Shopping', 'Travel', 'Transportation', 'Rent',
    'Electricity', 'Mobile Recharge', 'Internet', 'Healthcare', 'Education',
    'Entertainment', 'Groceries', 'Fuel', 'Insurance', 'EMI', 'Family',
    'Personal Care', 'Other Expenses',
  ];

  static Future<Database> _open() async {
    final path = p.join(await getDatabasesPath(), 'paisamitra.db');
    return openDatabase(
      path,
      version: 1,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        await db.execute('''
CREATE TABLE accounts(
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  type TEXT NOT NULL,
  opening_paise INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL,
  deleted_at INTEGER
)''');
        await db.execute('''
CREATE TABLE categories(
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  kind TEXT NOT NULL CHECK(kind IN ('income','expense')),
  is_default INTEGER NOT NULL DEFAULT 0,
  archived INTEGER NOT NULL DEFAULT 0
)''');
        await db.execute('''
CREATE TABLE transactions(
  id TEXT PRIMARY KEY,
  type TEXT NOT NULL CHECK(type IN ('income','expense','transfer')),
  amount_paise INTEGER NOT NULL CHECK(amount_paise > 0),
  account_id TEXT NOT NULL REFERENCES accounts(id),
  to_account_id TEXT REFERENCES accounts(id),
  category_id TEXT REFERENCES categories(id),
  occurred_at INTEGER NOT NULL,
  note TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER,
  CHECK((type = 'transfer' AND to_account_id IS NOT NULL AND to_account_id <> account_id)
     OR (type <> 'transfer' AND to_account_id IS NULL))
)''');
        await db.execute(
            'CREATE INDEX idx_txn_date ON transactions(occurred_at)');
        await db.execute(
            'CREATE INDEX idx_txn_account ON transactions(account_id)');

        final now = DateTime.now().millisecondsSinceEpoch;
        final b = db.batch();
        b.insert('accounts', {
          'id': newId(), 'name': 'Cash Wallet', 'type': 'cash',
          'opening_paise': 0, 'created_at': now,
        });
        for (final n in _incomeCats) {
          b.insert('categories',
              {'id': newId(), 'name': n, 'kind': 'income', 'is_default': 1});
        }
        for (final n in _expenseCats) {
          b.insert('categories',
              {'id': newId(), 'name': n, 'kind': 'expense', 'is_default': 1});
        }
        await b.commit(noResult: true);
      },
    );
  }

  static void _changed() => dataChanged.value++;

  // Balance kabhi alag se store nahi hota; hamesha transactions se nikalta hai.
  static Future<List<Account>> accounts() async {
    final db = await _db;
    final rows = await db.rawQuery('''
SELECT a.id, a.name, a.type, a.opening_paise,
  a.opening_paise
  + COALESCE((SELECT SUM(amount_paise) FROM transactions t
      WHERE t.deleted_at IS NULL AND t.type = 'income' AND t.account_id = a.id), 0)
  - COALESCE((SELECT SUM(amount_paise) FROM transactions t
      WHERE t.deleted_at IS NULL AND t.type IN ('expense','transfer') AND t.account_id = a.id), 0)
  + COALESCE((SELECT SUM(amount_paise) FROM transactions t
      WHERE t.deleted_at IS NULL AND t.type = 'transfer' AND t.to_account_id = a.id), 0)
  AS balance
FROM accounts a
WHERE a.deleted_at IS NULL
ORDER BY a.created_at''');
    return rows
        .map((r) => Account(
              id: r['id'] as String,
              name: r['name'] as String,
              type: r['type'] as String,
              openingPaise: (r['opening_paise'] as num).toInt(),
              balancePaise: (r['balance'] as num).toInt(),
            ))
        .toList();
  }

  static Future<void> addAccount(String name, String type, int openingPaise) async {
    final db = await _db;
    await db.insert('accounts', {
      'id': newId(), 'name': name, 'type': type,
      'opening_paise': openingPaise,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
    _changed();
  }

  /// Jis account mein transactions hain use delete nahi karte (balance bigadne se bachav).
  static Future<bool> deleteAccount(String id) async {
    final db = await _db;
    final used = Sqflite.firstIntValue(await db.rawQuery(
            'SELECT COUNT(*) FROM transactions WHERE deleted_at IS NULL '
            'AND (account_id = ? OR to_account_id = ?)',
            [id, id])) ??
        0;
    if (used > 0) return false;
    await db.update('accounts',
        {'deleted_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?', whereArgs: [id]);
    _changed();
    return true;
  }

  static Future<List<Category>> categories(String kind) async {
    final db = await _db;
    final rows = await db.query('categories',
        where: 'kind = ? AND archived = 0',
        whereArgs: [kind],
        orderBy: 'rowid');
    return rows
        .map((r) => Category(
            r['id'] as String, r['name'] as String, r['kind'] as String))
        .toList();
  }

  static Future<void> saveTxn({
    required String id,
    required bool isEdit,
    required String type,
    required int amountPaise,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    required DateTime date,
    String note = '',
  }) async {
    if (amountPaise <= 0) throw ArgumentError('Amount 0 se zyada hona chahiye');
    if (type == 'transfer' &&
        (toAccountId == null || toAccountId == accountId)) {
      throw ArgumentError('Transfer ke liye alag "To" account chuniye');
    }
    if (type != 'transfer' && categoryId == null) {
      throw ArgumentError('Category chuniye');
    }
    final db = await _db;
    final now = DateTime.now().millisecondsSinceEpoch;
    final row = <String, Object?>{
      'type': type,
      'amount_paise': amountPaise,
      'account_id': accountId,
      'to_account_id': type == 'transfer' ? toAccountId : null,
      'category_id': type == 'transfer' ? null : categoryId,
      'occurred_at': date.millisecondsSinceEpoch,
      'note': note.trim(),
      'updated_at': now,
    };
    if (isEdit) {
      await db.update('transactions', row,
          where: 'id = ? AND deleted_at IS NULL', whereArgs: [id]);
    } else {
      // Same id dobara aaye to ignore: duplicate save nahi hoga.
      await db.insert('transactions', {...row, 'id': id, 'created_at': now},
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    _changed();
  }

  static Future<void> deleteTxn(String id) async {
    final db = await _db;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.update('transactions', {'deleted_at': now, 'updated_at': now},
        where: 'id = ?', whereArgs: [id]);
    _changed();
  }

  static Future<List<Txn>> txns({int? limit, String query = ''}) async {
    final db = await _db;
    final q = query.trim();
    final args = <Object?>[];
    var where = 't.deleted_at IS NULL';
    if (q.isNotEmpty) {
      where += ' AND (t.note LIKE ? OR c.name LIKE ? OR a.name LIKE ? '
          'OR CAST(t.amount_paise / 100 AS TEXT) LIKE ?)';
      final like = '%$q%';
      args.addAll([like, like, like, like]);
    }
    final rows = await db.rawQuery('''
SELECT t.*, a.name AS account_name, ta.name AS to_account_name, c.name AS category_name
FROM transactions t
JOIN accounts a ON a.id = t.account_id
LEFT JOIN accounts ta ON ta.id = t.to_account_id
LEFT JOIN categories c ON c.id = t.category_id
WHERE $where
ORDER BY t.occurred_at DESC, t.created_at DESC
${limit != null ? 'LIMIT $limit' : ''}''', args);
    return rows.map(Txn.fromRow).toList();
  }

  static Future<MonthSummary> monthSummary(DateTime month) async {
    final db = await _db;
    final from = DateTime(month.year, month.month).millisecondsSinceEpoch;
    final to = DateTime(month.year, month.month + 1).millisecondsSinceEpoch;
    final totals = await db.rawQuery('''
SELECT
  COALESCE(SUM(CASE WHEN type = 'income' THEN amount_paise END), 0) AS inc,
  COALESCE(SUM(CASE WHEN type = 'expense' THEN amount_paise END), 0) AS exp
FROM transactions
WHERE deleted_at IS NULL AND occurred_at >= ? AND occurred_at < ?''', [from, to]);
    final cats = await db.rawQuery('''
SELECT c.name AS name, SUM(t.amount_paise) AS total
FROM transactions t JOIN categories c ON c.id = t.category_id
WHERE t.deleted_at IS NULL AND t.type = 'expense'
  AND t.occurred_at >= ? AND t.occurred_at < ?
GROUP BY c.id ORDER BY total DESC''', [from, to]);
    return MonthSummary(
      (totals.first['inc'] as num).toInt(),
      (totals.first['exp'] as num).toInt(),
      cats
          .map((r) =>
              MapEntry(r['name'] as String, (r['total'] as num).toInt()))
          .toList(),
    );
  }
}
