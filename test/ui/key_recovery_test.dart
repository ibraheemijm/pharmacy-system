import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pharmacy_system/data/db/encryption.dart';
import 'package:pharmacy_system/services/db_key_store.dart';
import 'package:pharmacy_system/ui/auth/key_recovery_screen.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

class _FakeStore extends DbKeyStore {
  String? saved;
  @override
  Future<void> write(String key) async => saved = key;
}

void main() {
  testWidgets('wrong key is rejected, right key is saved', (tester) async {
    final dir = Directory.systemTemp.createTempSync('pharm_rec_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final key = generateDbKey();
    final f = File(p.join(dir.path, 'db.sqlite'));
    final raw = sql.sqlite3.open(f.path);
    applyDbKey(raw, key);
    raw.execute('CREATE TABLE products(x)');
    raw.close();

    final store = _FakeStore();
    var recovered = false;
    await tester.pumpWidget(MaterialApp(
      home: KeyRecoveryScreen(
        databaseFile: f,
        store: store,
        onRecovered: () => recovered = true,
      ),
    ));

    await tester.enterText(find.byKey(const Key('recovery_input')), 'abc');
    await tester.tap(find.byKey(const Key('recovery_submit')));
    await tester.pump();
    expect(find.byKey(const Key('recovery_error')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('recovery_input')), generateDbKey());
    await tester.tap(find.byKey(const Key('recovery_submit')));
    await tester.pump();
    expect(find.textContaining('لا يفتح'), findsOneWidget);
    expect(store.saved, isNull);

    await tester.enterText(find.byKey(const Key('recovery_input')), key.toUpperCase());
    await tester.tap(find.byKey(const Key('recovery_submit')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    expect(store.saved, key);
    expect(recovered, isTrue);
  });
}
