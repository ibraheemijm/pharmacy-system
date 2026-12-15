import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';

void main() {
  test('upgrading a schema-5 database adds invoices.held_payload', () async {
    final db = AppDatabase(NativeDatabase.memory(setup: (raw) {
      // The invoices table exactly as it was in schema version 5.
      raw.execute('''
CREATE TABLE invoices (
  id TEXT NOT NULL PRIMARY KEY,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER NULL,
  invoice_number TEXT NOT NULL UNIQUE,
  shift_id TEXT NOT NULL,
  customer_id TEXT NULL,
  status TEXT NOT NULL DEFAULT 'completed',
  subtotal INTEGER NOT NULL DEFAULT 0,
  discount_total INTEGER NOT NULL DEFAULT 0,
  total INTEGER NOT NULL DEFAULT 0,
  paid_total INTEGER NOT NULL DEFAULT 0,
  due_amount INTEGER NOT NULL DEFAULT 0,
  issued_at INTEGER NULL,
  notes TEXT NULL,
  created_by TEXT NULL
)''');
      raw.execute('INSERT INTO invoices (id, created_at, updated_at, '
          "invoice_number, shift_id) VALUES ('i1', 0, 0, 'INV-1', 's1')");
      raw.execute('PRAGMA user_version = 5');
    }));
    addTearDown(db.close);

    final rows = await db.select(db.invoices).get();
    expect(rows.single.invoiceNumber, 'INV-1');
    expect(rows.single.heldPayload, isNull);
    expect(db.schemaVersion, greaterThanOrEqualTo(6));
  });
}
