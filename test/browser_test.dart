// Run with: flutter test --platform chrome test/browser_test.dart
@TestOn('browser')
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reaxdb_flutter/reaxdb_flutter.dart';
import 'package:reaxdb_flutter/src/location.dart';

void main() {
  const FlutterSecureStorage storage = ReaxFlutter.defaultSecureStorage;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await ReaxFlutter.deleteDatabase('notes');
  });
  tearDown(ReaxDB.closeAll);

  test('keeps data in the browser, called by its name', () async {
    expect(await ReaxFlutter.pathFor('notes'), 'reaxdb/notes');
    ReaxDB db = await ReaxFlutter.open('notes', background: true);
    await db.put('notes:1', <String, Object?>{'text': 'Hello'});
    await db.close();
    expect(await ReaxDB.databaseExists('reaxdb/notes'), isTrue);

    db = await ReaxFlutter.open('notes', keepInMemory: true);
    expect(db.getSync<Map<String, dynamic>>('notes:1'), <String, Object?>{
      'text': 'Hello',
    });
    await db.close();
    await ReaxFlutter.deleteDatabase('notes');
    expect(await ReaxDB.databaseExists('reaxdb/notes'), isFalse);
  });

  test('creates one key, uses it again and rotates it', () async {
    ReaxDB db = await ReaxFlutter.open('notes', encrypted: true);
    await db.put('a', 1);
    await db.close();
    final String? first = await storage.read(key: 'reaxdb.notes.key');
    expect(first, isNotNull);

    db = await ReaxFlutter.open('notes', encrypted: true);
    expect(await db.get<int>('a'), 1);
    db = await ReaxFlutter.rotateKey('notes', db);
    expect(await db.get<int>('a'), 1);
    await db.close();
    expect(await storage.read(key: 'reaxdb.notes.key'), isNot(first));

    db = await ReaxFlutter.open('notes', encrypted: true);
    expect(await db.get<int>('a'), 1);
    await db.close();
  });

  test('refuses to replace a missing key', () async {
    final ReaxDB db = await ReaxFlutter.open('notes', encrypted: true);
    await db.put('a', 1);
    await db.close();
    await storage.delete(key: 'reaxdb.notes.key');
    await expectLater(
      ReaxFlutter.open('notes', encrypted: true),
      throwsA(isA<EncryptionException>()),
    );
    expect(await storage.read(key: 'reaxdb.notes.key'), isNull);
  });

  test('tabs take turns to open an encrypted database', () async {
    final List<String> log = <String>[];
    Future<int> tab(int number, {bool fails = false}) =>
        exclusively<int>('turns', () async {
          log.add('$number starts');
          await Future<void>.delayed(const Duration(milliseconds: 20));
          log.add('$number ends');
          if (fails) throw StateError('failed');
          return number;
        });
    final Future<int> first = tab(1);
    final Future<int> second = tab(2, fails: true);
    final Future<int> third = tab(3);
    await expectLater(second, throwsStateError);
    expect(await first, 1);
    expect(await third, 3);
    expect(log, <String>[
      for (final int i in <int>[1, 2, 3]) ...<String>['$i starts', '$i ends'],
    ]);
  });

  testWidgets('a StreamBuilder follows a query', (WidgetTester tester) async {
    await tester.runAsync(() async {
      final ReaxDB db = await ReaxFlutter.open('notes');
      final Stream<List<Map<String, dynamic>>> notes = db
          .query('notes')
          .watch();
      await tester.pumpWidget(
        StreamBuilder<List<Map<String, dynamic>>>(
          stream: notes,
          builder: (_, AsyncSnapshot<List<Map<String, dynamic>>> snapshot) =>
              Text(
                '${snapshot.data?.length} notes',
                textDirection: TextDirection.ltr,
              ),
        ),
      );
      Future<void> shows(String text) async {
        for (int i = 0; i < 100 && find.text(text).evaluate().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await tester.pump();
        }
        expect(find.text(text), findsOneWidget);
      }

      await shows('0 notes');
      await db.put('notes:1', <String, Object?>{'text': 'Hello'});
      await shows('1 notes');
      await tester.pumpWidget(const SizedBox());
      await db.close();
    });
  });
}
