import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:reaxdb_flutter/reaxdb_flutter.dart';
import 'package:reaxdb_flutter_example/main.dart';

class FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  FakePathProvider(this.root);

  final Directory root;

  @override
  Future<String?> getApplicationSupportPath() async => root.path;
}

/// Lets real file I/O finish, then lets the widget tree catch up, until
/// [done] is true.
Future<void> settle(WidgetTester tester, bool Function() done) async {
  for (int i = 0; i < 100 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 60));
  }
  expect(done(), isTrue);
}

bool empty() => find.text('No notes here yet.').evaluate().isNotEmpty;

/// Whether [text] is in the note list (not in the text field).
bool shows(String text) => find
    .descendant(of: find.byType(CheckboxListTile), matching: find.text(text))
    .evaluate()
    .isNotEmpty;

/// Loads the fonts of the app. The one tests have by default is a row of
/// squares, much wider than any real text.
Future<void> loadFonts() async {
  // Next to the Dart SDK that runs this, in the Flutter one.
  String folder = File(Platform.resolvedExecutable).parent.path;
  while (!Directory('$folder/bin/cache/artifacts/material_fonts')
      .existsSync()) {
    final String parent = Directory(folder).parent.path;
    if (parent == folder) throw StateError('Flutter fonts not found');
    folder = parent;
  }
  folder = '$folder/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());
  await (FontLoader('Roboto')
        ..addFont(read('$folder/Roboto-Regular.ttf'))
        ..addFont(read('$folder/Roboto-Medium.ttf'))
        ..addFont(read('$folder/Roboto-Bold.ttf')))
      .load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(read('$folder/MaterialIcons-Regular.otf'))).load();
}

void main() {
  setUpAll(loadFonts);

  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('reaxdb_example_test_');
    PathProviderPlatform.instance = FakePathProvider(root);
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  tearDown(() async {
    // After a failure the app may still be closing its database, which waits
    // for frames that do not come any more.
    await ReaxDB.closeAll().timeout(
      const Duration(seconds: 10),
      onTimeout: () {},
    );
    await root.delete(recursive: true);
  });

  testWidgets('add, complete, filter and delete notes', (
    WidgetTester tester,
  ) async {
    // Real file I/O must run outside the fake clock of widget tests, so the
    // database is opened here and handed to the app.
    final ReaxDB db = (await tester.runAsync(
      () => ReaxFlutter.open(databaseName, encrypted: true),
    ))!;
    await tester.pumpWidget(NotesApp(openDatabase: () async => db));
    await settle(tester, () => empty());

    // The database was created encrypted, with a key in secure storage.
    final String? key = await tester.runAsync<String?>(
      () => ReaxFlutter.defaultSecureStorage.read(
        key: ReaxFlutter.keyNameFor(databaseName),
      ),
    );
    expect(key, isNotNull);

    await tester.enterText(find.byKey(const Key('note-input')), 'Buy milk');
    await tester.tap(find.byKey(const Key('add-note')));
    await settle(tester, () => shows('Buy milk'));

    await tester.enterText(find.byKey(const Key('note-input')), 'Call Ana');
    await tester.tap(find.byKey(const Key('add-note')));
    await settle(tester, () => shows('Call Ana'));

    // Newest first.
    expect(
      tester.getTopLeft(find.text('Call Ana')).dy,
      lessThan(tester.getTopLeft(find.text('Buy milk')).dy),
    );

    // Complete "Buy milk", then show only open notes.
    await tester.tap(find.text('Buy milk'));
    await settle(
      tester,
      () => tester
          .widget<CheckboxListTile>(
            find.ancestor(
              of: find.text('Buy milk'),
              matching: find.byType(CheckboxListTile),
            ),
          )
          .value!,
    );
    await tester.tap(find.text('Open'));
    await settle(tester, () => !shows('Buy milk'));
    expect(shows('Call Ana'), isTrue);

    await tester.tap(find.text('Done'));
    await settle(tester, () => shows('Buy milk') && !shows('Call Ana'));

    // Swipe the last note away.
    await tester.drag(find.text('Buy milk'), const Offset(-600, 0));
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester, () => empty());

    // Close on the real clock while pumping, because the change streams the
    // app listens to finish on the fake one. The app's dispose then has
    // nothing left to do.
    bool closed = false;
    await tester.runAsync(() async {
      unawaited(db.close().then((_) => closed = true));
    });
    await settle(tester, () => closed);
  });

  /// Opens the app with [notes], runs [body] and closes the database.
  Future<void> withNotes(
    WidgetTester tester,
    List<String> notes,
    Future<void> Function(ReaxDB db) body,
  ) async {
    final ReaxDB db = (await tester.runAsync(() async {
      final ReaxDB db = await ReaxFlutter.open(databaseName, encrypted: true);
      await db.putBatch(<String, Object?>{
        for (final (int i, String text) in notes.indexed)
          'notes:$i': <String, dynamic>{
            'id': '$i',
            'text': text,
            'done': false,
            'createdAt': i,
          },
      });
      return db;
    }))!;
    await tester.pumpWidget(NotesApp(openDatabase: () async => db));
    await settle(tester, () => notes.isEmpty ? empty() : shows(notes.last));
    await body(db);
    bool closed = false;
    await tester.runAsync(() async {
      unawaited(db.close().then((_) => closed = true));
    });
    await settle(tester, () => closed);
    expect(tester.takeException(), isNull);
  }

  void screen(WidgetTester tester, Size size, {double textScale = 1}) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  for (final double textScale in <double>[1, 2]) {
    testWidgets('fits a small phone with the keyboard, text x $textScale', (
      WidgetTester tester,
    ) async {
      screen(tester, const Size(320, 568), textScale: textScale);
      await withNotes(tester, <String>['Buy milk'], (ReaxDB db) async {
        final double oneLine = tester.getSize(find.text('Notes')).height;
        expect(oneLine, lessThan(32 * 1.6 * textScale));
        tester.view.viewInsets = const FakeViewPadding(bottom: 270);
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('a double tap adds one note, and leaving while adding is fine', (
    WidgetTester tester,
  ) async {
    await withNotes(tester, <String>[], (ReaxDB db) async {
      await tester.enterText(find.byKey(const Key('note-input')), 'Buy milk');
      await tester.tap(find.byKey(const Key('add-note')));
      await tester.tap(find.byKey(const Key('add-note')));
      await settle(tester, () => shows('Buy milk'));
      expect(find.byType(CheckboxListTile), findsOneWidget);

      await tester.enterText(find.byKey(const Key('note-input')), 'Leaving');
      await tester.tap(find.byKey(const Key('add-note')));
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a note is deleted with a swipe or its button, whatever is '
      'rebuilt meanwhile', (WidgetTester tester) async {
    screen(tester, const Size(390, 844));
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await withNotes(tester, <String>['one', 'two', 'three'], (ReaxDB db) async {
      await tester.drag(find.text('two'), const Offset(-600, 0));
      for (int i = 0; i < 60; i++) {
        tester.platformDispatcher.platformBrightnessTestValue = i.isEven
            ? Brightness.dark
            : Brightness.light;
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(tester.takeException(), isNull);
      expect(shows('two'), isFalse);
      await tester.tap(find.byTooltip('Delete note').first);
      await settle(tester, () => !shows('three'));
      expect(shows('one'), isTrue);
      int? left;
      unawaited(
        Future.doWhile(() async {
          left = await db.query('notes').count();
          return left != 1;
        }),
      );
      await settle(tester, () => left == 1);
    });
  });

  testWidgets('what cannot be saved or deleted is said, and nothing is lost', (
    WidgetTester tester,
  ) async {
    screen(tester, const Size(390, 844));
    await withNotes(tester, <String>['keep me'], (ReaxDB db) async {
      // Every write fails from here on.
      bool closed = false;
      await tester.runAsync(() async {
        unawaited(db.close().then((_) => closed = true));
      });
      await settle(tester, () => closed);

      Future<void> says(String text) =>
          settle(tester, () => find.textContaining(text).evaluate().isNotEmpty);
      await tester.tap(find.byTooltip('Delete note'));
      await says('was not deleted');
      expect(shows('keep me'), isTrue);

      ScaffoldMessenger.of(tester.element(find.byType(TextField)))
          .clearSnackBars();
      await tester.enterText(find.byKey(const Key('note-input')), 'my note');
      await tester.tap(find.byKey(const Key('add-note')));
      await says('was not saved');
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'my note',
      );
    });
  });

  testWidgets('shows an error when the database cannot open', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      NotesApp(
        openDatabase: () =>
            Future<ReaxDB>.error(const EncryptionException('key missing')),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Could not open the database.'), findsOneWidget);
    expect(find.textContaining('key missing'), findsOneWidget);
  });
}
