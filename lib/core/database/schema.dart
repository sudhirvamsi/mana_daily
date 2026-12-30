import 'package:sqflite/sqflite.dart';

typedef Migration = Future<void> Function(DatabaseExecutor db);

/// Migrations keyed by the version they produce. Never edit a released entry:
/// add the next number instead.
final Map<int, Migration> appMigrations = {1: _v1, 2: _v2, 3: _v3, 4: _v4, 5: _v5, 6: _v6};

/// Every table that holds user data, parents before children.
const List<String> dataTables = [
  'notes',
  'shopping_items',
  'todo_tasks',
  'birthdays',
  'medicine_reminders',
  'medicine_logs',
  'bank_accounts',
  'transactions',
  'due_payments',
  'payment_records',
  'budgets',
  'savings_goals',
  'savings_contributions',
  'loans',
  'loan_payments',
  'health_profiles',
  'water_logs',
  'step_logs',
  'walks',
  'walk_points',
  'weight_logs',
  'health_notes',
  'calculation_history',
  'favorites',
  'user_settings',
];

/// Tables added after version 1. A backup made before that does not have them.
const Map<String, int> tableSince = {'bank_accounts': 2, 'walks': 4, 'walk_points': 5};

/// Bank accounts, and which one a transaction went through.
Future<void> _v2(DatabaseExecutor db) async {
  await db.execute('''CREATE TABLE bank_accounts(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      bank TEXT NOT NULL,
      last_digits TEXT NOT NULL DEFAULT '',
      opening_balance INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL)''');
  await db.execute('ALTER TABLE transactions ADD COLUMN account_id INTEGER REFERENCES bank_accounts(id) ON DELETE SET NULL');
  await db.execute('CREATE INDEX idx_transactions_account ON transactions(account_id)');
}

/// Walks started with the Start button. Their steps are also in `step_logs`.
Future<void> _v4(DatabaseExecutor db) => db.execute('''CREATE TABLE walks(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      started_at TEXT NOT NULL,
      ended_at TEXT NOT NULL,
      active_seconds INTEGER NOT NULL CHECK(active_seconds >= 0),
      steps INTEGER NOT NULL CHECK(steps >= 0),
      start_lat REAL,
      start_lng REAL,
      start_place TEXT,
      end_lat REAL,
      end_lng REAL,
      end_place TEXT)''');

/// The way of each walk. Points belong to a walk by its start time, because
/// they are stored while it is still going on. A new `part` begins after a break.
Future<void> _v5(DatabaseExecutor db) async {
  await db.execute('''CREATE TABLE walk_points(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      walk_started TEXT NOT NULL,
      part INTEGER NOT NULL,
      lat REAL NOT NULL,
      lng REAL NOT NULL)''');
  await db.execute('CREATE INDEX idx_walk_points ON walk_points(walk_started)');
}

/// What was read from each payment message, kept beside the entry it made.
/// `bank_messages` stays out of [dataTables], so its text is never backed up.
Future<void> _v6(DatabaseExecutor db) async {
  for (final s in const [
    "ALTER TABLE transactions ADD COLUMN source_app TEXT NOT NULL DEFAULT ''",
    "ALTER TABLE bank_messages ADD COLUMN kind TEXT NOT NULL DEFAULT ''",
    'ALTER TABLE bank_messages ADD COLUMN amount INTEGER',
    "ALTER TABLE bank_messages ADD COLUMN party TEXT NOT NULL DEFAULT ''",
    "ALTER TABLE bank_messages ADD COLUMN reference TEXT NOT NULL DEFAULT ''",
    "ALTER TABLE bank_messages ADD COLUMN source TEXT NOT NULL DEFAULT ''",
    'ALTER TABLE bank_messages ADD COLUMN created_at TEXT',
    'ALTER TABLE bank_messages ADD COLUMN transaction_id INTEGER REFERENCES transactions(id) ON DELETE SET NULL',
    'CREATE INDEX idx_bank_messages_transaction ON bank_messages(transaction_id)',
    'CREATE INDEX idx_bank_messages_status ON bank_messages(status, received_at)',
    'CREATE INDEX idx_transactions_source ON transactions(source, date)',
    // Deleting a payment also deletes what its messages said.
    """CREATE TRIGGER forget_messages BEFORE DELETE ON transactions BEGIN
      UPDATE bank_messages SET body = '', sender = '', party = '', reference = '' WHERE transaction_id = OLD.id;
    END""",
  ]) {
    await db.execute(s);
  }
}

/// Balances are now what was last stated, not worked out, and messages can add
/// entries. `opening_balance` from version 2 is no longer used.
Future<void> _v3(DatabaseExecutor db) async {
  for (final s in const [
    'ALTER TABLE bank_accounts ADD COLUMN balance INTEGER',
    'ALTER TABLE bank_accounts ADD COLUMN balance_at TEXT',
    "ALTER TABLE bank_accounts ADD COLUMN balance_source TEXT NOT NULL DEFAULT 'manual'",
    "ALTER TABLE transactions ADD COLUMN source TEXT NOT NULL DEFAULT 'manual'",
    "ALTER TABLE transactions ADD COLUMN reference TEXT NOT NULL DEFAULT ''",
    // Not in [dataTables]: messages are never part of a backup or an export.
    '''CREATE TABLE bank_messages(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      hash TEXT NOT NULL,
      received_at TEXT NOT NULL,
      sender TEXT NOT NULL,
      body TEXT NOT NULL,
      status TEXT NOT NULL,
      reason TEXT NOT NULL DEFAULT '')''',
    'CREATE INDEX idx_bank_messages ON bank_messages(hash)',
  ]) {
    await db.execute(s);
  }
  await keepEnteredBalances(db);
}

/// Version 2 stored the entered balance minus linked transactions. Only where
/// nothing was linked is that still exactly what the user typed.
Future<void> keepEnteredBalances(DatabaseExecutor db) => db.execute('''UPDATE bank_accounts SET balance = opening_balance, balance_at = created_at
      WHERE balance IS NULL AND NOT EXISTS (SELECT 1 FROM transactions t WHERE t.account_id = bank_accounts.id)''');

Future<void> _v1(DatabaseExecutor db) async {
  const statements = [
    '''CREATE TABLE notes(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT NOT NULL,
      body TEXT NOT NULL DEFAULT '',
      category TEXT NOT NULL,
      is_pinned INTEGER NOT NULL DEFAULT 0,
      is_favorite INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL)''',
    'CREATE INDEX idx_notes_updated ON notes(is_pinned, updated_at)',
    '''CREATE TABLE shopping_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      quantity REAL NOT NULL DEFAULT 1 CHECK(quantity > 0),
      unit TEXT NOT NULL,
      price INTEGER NOT NULL DEFAULT 0 CHECK(price >= 0),
      is_purchased INTEGER NOT NULL DEFAULT 0,
      purchased_at TEXT,
      is_archived INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL)''',
    '''CREATE UNIQUE INDEX idx_shopping_active_name
      ON shopping_items(name COLLATE NOCASE) WHERE is_archived = 0''',
    '''CREATE TABLE todo_tasks(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT NOT NULL,
      details TEXT NOT NULL DEFAULT '',
      due_at TEXT,
      priority INTEGER NOT NULL DEFAULT 1,
      remind INTEGER NOT NULL DEFAULT 0,
      is_done INTEGER NOT NULL DEFAULT 0,
      done_at TEXT,
      created_at TEXT NOT NULL)''',
    'CREATE INDEX idx_todo_due ON todo_tasks(is_done, due_at)',
    '''CREATE TABLE birthdays(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      birth_date TEXT NOT NULL,
      notes TEXT NOT NULL DEFAULT '',
      remind INTEGER NOT NULL DEFAULT 1,
      remind_days_before INTEGER NOT NULL DEFAULT 0,
      remind_minute INTEGER NOT NULL DEFAULT 540)''',
    '''CREATE UNIQUE INDEX idx_birthdays_unique
      ON birthdays(name COLLATE NOCASE, birth_date)''',
    '''CREATE TABLE medicine_reminders(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      dosage TEXT NOT NULL,
      times TEXT NOT NULL,
      weekdays TEXT NOT NULL,
      start_date TEXT NOT NULL,
      end_date TEXT,
      notes TEXT NOT NULL DEFAULT '',
      is_active INTEGER NOT NULL DEFAULT 1)''',
    '''CREATE TABLE medicine_logs(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      medicine_id INTEGER NOT NULL
        REFERENCES medicine_reminders(id) ON DELETE CASCADE,
      scheduled_at TEXT NOT NULL,
      status TEXT NOT NULL,
      logged_at TEXT NOT NULL,
      UNIQUE(medicine_id, scheduled_at))''',
    'CREATE INDEX idx_medicine_logs_at ON medicine_logs(scheduled_at)',
    '''CREATE TABLE transactions(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      type TEXT NOT NULL CHECK(type IN ('income', 'expense')),
      amount INTEGER NOT NULL CHECK(amount > 0),
      category TEXT NOT NULL,
      payment_method TEXT NOT NULL,
      date TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL)''',
    'CREATE INDEX idx_transactions_date ON transactions(date)',
    '''CREATE TABLE due_payments(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT NOT NULL,
      description TEXT NOT NULL DEFAULT '',
      category TEXT NOT NULL,
      amount INTEGER NOT NULL CHECK(amount > 0),
      due_date TEXT NOT NULL,
      anchor_date TEXT NOT NULL,
      repeat TEXT NOT NULL,
      remind INTEGER NOT NULL DEFAULT 1,
      remind_days TEXT NOT NULL DEFAULT '7,3,1',
      remind_minute INTEGER NOT NULL DEFAULT 540,
      is_paid INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL)''',
    'CREATE INDEX idx_due_payments ON due_payments(is_paid, due_date)',
    '''CREATE TABLE payment_records(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      payment_id INTEGER NOT NULL
        REFERENCES due_payments(id) ON DELETE CASCADE,
      due_date TEXT NOT NULL,
      paid_on TEXT NOT NULL,
      amount INTEGER NOT NULL CHECK(amount > 0),
      transaction_id INTEGER REFERENCES transactions(id) ON DELETE SET NULL,
      UNIQUE(payment_id, due_date))''',
    '''CREATE TABLE budgets(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      month TEXT NOT NULL,
      category TEXT NOT NULL DEFAULT '',
      amount INTEGER NOT NULL CHECK(amount > 0),
      alert_level INTEGER NOT NULL DEFAULT 0,
      UNIQUE(month, category))''',
    '''CREATE TABLE savings_goals(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      target INTEGER NOT NULL CHECK(target > 0),
      target_date TEXT,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE savings_contributions(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      goal_id INTEGER NOT NULL
        REFERENCES savings_goals(id) ON DELETE CASCADE,
      amount INTEGER NOT NULL,
      date TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '')''',
    'CREATE INDEX idx_contributions_goal ON savings_contributions(goal_id)',
    '''CREATE TABLE loans(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      lender TEXT NOT NULL,
      principal INTEGER NOT NULL CHECK(principal > 0),
      annual_rate REAL NOT NULL DEFAULT 0,
      months INTEGER NOT NULL CHECK(months > 0),
      emi INTEGER NOT NULL CHECK(emi > 0),
      start_date TEXT NOT NULL,
      notes TEXT NOT NULL DEFAULT '')''',
    '''CREATE TABLE loan_payments(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      loan_id INTEGER NOT NULL REFERENCES loans(id) ON DELETE CASCADE,
      amount INTEGER NOT NULL CHECK(amount > 0),
      date TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '')''',
    'CREATE INDEX idx_loan_payments_loan ON loan_payments(loan_id, date)',
    '''CREATE TABLE health_profiles(
      id INTEGER PRIMARY KEY CHECK(id = 1),
      height_cm REAL,
      target_weight REAL,
      water_goal_ml INTEGER NOT NULL DEFAULT 2500,
      glass_ml INTEGER NOT NULL DEFAULT 250,
      water_start INTEGER NOT NULL DEFAULT 480,
      water_end INTEGER NOT NULL DEFAULT 1260,
      water_interval INTEGER NOT NULL DEFAULT 120,
      step_goal INTEGER NOT NULL DEFAULT 6000,
      stride_cm REAL,
      use_health_connect INTEGER NOT NULL DEFAULT 0)''',
    '''CREATE TABLE water_logs(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      amount_ml INTEGER NOT NULL CHECK(amount_ml > 0),
      logged_at TEXT NOT NULL)''',
    'CREATE INDEX idx_water_at ON water_logs(logged_at)',
    '''CREATE TABLE step_logs(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      date TEXT NOT NULL UNIQUE,
      steps INTEGER NOT NULL DEFAULT 0 CHECK(steps >= 0),
      source TEXT NOT NULL DEFAULT 'sensor')''',
    '''CREATE TABLE weight_logs(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      date TEXT NOT NULL UNIQUE,
      weight_kg REAL NOT NULL CHECK(weight_kg > 0),
      note TEXT NOT NULL DEFAULT '')''',
    '''CREATE TABLE health_notes(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      date TEXT NOT NULL,
      title TEXT NOT NULL,
      symptoms TEXT NOT NULL DEFAULT '',
      observations TEXT NOT NULL DEFAULT '',
      severity INTEGER NOT NULL DEFAULT 0)''',
    'CREATE INDEX idx_health_notes_date ON health_notes(date)',
    '''CREATE TABLE calculation_history(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      type TEXT NOT NULL,
      inputs TEXT NOT NULL,
      result TEXT NOT NULL,
      created_at TEXT NOT NULL)''',
    'CREATE INDEX idx_calc_type ON calculation_history(type, created_at)',
    '''CREATE TABLE favorites(
      tool_id TEXT PRIMARY KEY,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE user_settings(
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL)''',
  ];
  for (final s in statements) {
    await db.execute(s);
  }
}
