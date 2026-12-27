// Takes the screenshots of the README. Not part of the tests: run it from
// this folder with
//
//   flutter test tool/screenshots_test.dart
//
// and look for them in build/screenshots.

// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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

/// Lets the database and the animations get on with it.
Future<void> settle(WidgetTester tester, [int rounds = 40]) async {
  for (int i = 0; i < rounds; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1)),
    );
  }
}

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
  Future<ByteData> read(String name) async =>
      ByteData.sublistView(await File('$folder/$name').readAsBytes());
  await (FontLoader('Roboto')
        ..addFont(read('Roboto-Regular.ttf'))
        ..addFont(read('Roboto-Medium.ttf'))
        ..addFont(read('Roboto-Bold.ttf')))
      .load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(read('MaterialIcons-Regular.otf'))).load();
}

void main() {
  setUpAll(loadFonts);

  for (final Brightness brightness in Brightness.values) {
    testWidgets(brightness.name, (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      final Directory root = Directory.systemTemp.createTempSync('notes_shot_');
      PathProviderPlatform.instance = FakePathProvider(root);
      final ReaxDB db = (await tester.runAsync(() async {
        final ReaxDB db = await ReaxFlutter.open(databaseName, encrypted: true);
        const List<(String, bool)> notes = <(String, bool)>[
          ('Water the plants', true),
          ('Renew the passport', false),
          ('Buy milk and coffee', true),
          ('Send the photos to Ana', false),
          ('Book the train to Lisbon', false),
        ];
        for (final (int i, (String text, bool done)) in notes.indexed) {
          await db.put('notes:$i', <String, dynamic>{
            'id': '$i',
            'text': text,
            'done': done,
            'createdAt': i,
          });
        }
        return db;
      }))!;
      final GlobalKey screen = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: screen,
          child: NotesApp(openDatabase: () async => db),
        ),
      );
      await settle(tester);
      await tester.runAsync(() async {
        final RenderRepaintBoundary boundary =
            screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final ui.Image image = await boundary.toImage(pixelRatio: 2);
        final ByteData? png = await image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        final File file = File(
          'build/screenshots/notes_${brightness.name}.png',
        );
        await file.create(recursive: true);
        await file.writeAsBytes(png!.buffer.asUint8List());
      });
      await tester.pumpWidget(const SizedBox.shrink());
      await settle(tester);
      root.deleteSync(recursive: true);
    });
  }
}
