@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:reaxdb_flutter/reaxdb_flutter.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  setUp(() async => root = await setUpFakePlatform());
  tearDown(() => tearDownFakePlatform(root));

  /// Only an engine in an isolate of its own leaves this one free meanwhile.
  Future<int> longestWait(ReaxDB db) async {
    final Map<String, Object?> documents = <String, Object?>{
      for (int i = 0; i < 30000; i++)
        'notes:$i': <String, Object?>{'n': i, 'text': 'note number $i'},
    };
    await db.putBatch(documents);
    bool working = true;
    int longest = 0;
    final Future<void> ticks = () async {
      final Stopwatch watch = Stopwatch()..start();
      while (working) {
        watch.reset();
        await Future<void>.delayed(Duration.zero);
        if (watch.elapsedMilliseconds > longest) {
          longest = watch.elapsedMilliseconds;
        }
      }
    }();
    await db.compact();
    working = false;
    await ticks;
    return longest;
  }

  test('background runs the engine away from this isolate', () async {
    final ReaxDB here = await ReaxFlutter.open('here', encrypted: true);
    final int blocked = await longestWait(here);
    final ReaxDB there = await ReaxFlutter.open(
      'there',
      encrypted: true,
      background: true,
    );
    final int free = await longestWait(there);
    expect(free, lessThan(blocked / 2), reason: '$free ms, $blocked ms');
  });

  test('everything works in the background', () async {
    ReaxDB db = await ReaxFlutter.open(
      'notes',
      encrypted: true,
      background: true,
      keepInMemory: true,
    );
    await db.createIndex('notes', <String>['done']);
    final List<int> seen = <int>[];
    final Future<void> watching = db
        .query('notes')
        .whereEquals('done', false)
        .watch()
        .forEach((List<Map<String, dynamic>> notes) => seen.add(notes.length));
    final Stream<List<Map<String, dynamic>>> debounced = db.watchQuery(
      db.query('notes'),
    );
    await db.put('notes:1', <String, Object?>{'done': false});
    expect(db.getSync<Map<String, dynamic>>('notes:1'), <String, Object?>{
      'done': false,
    });
    expect(await debounced.first, hasLength(1));

    for (int i = 0; i < 200 && seen.last != 1; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(seen.last, 1);

    db = await ReaxFlutter.rotateKey('notes', db);
    // The query followed the database that was closed.
    await watching;
    expect(await db.query('notes').count(), 1);
    await db.close();

    db = await ReaxFlutter.open('notes', encrypted: true, background: true);
    expect(await db.query('notes').whereEquals('done', false).count(), 1);
  });
}
