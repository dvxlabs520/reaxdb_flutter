import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:reaxdb_dart/reaxdb_dart.dart';

/// The path of `<directory>/<name>` in the app support directory.
Future<String> locate(String directory, String name) async {
  final Directory support = await getApplicationSupportDirectory();
  return p.join(support.path, directory, name);
}

/// The spelling of [path] that an open database reports as its own.
String canonicalPath(String path) => p.canonicalize(path);

/// Whether anything is stored at [path], a database or not, or a crash left
/// the database next to it (see [ReaxDB.databaseExists]).
Future<bool> hasData(String path) async {
  final Directory directory = Directory(path);
  if (await directory.exists() && !await directory.list().isEmpty) return true;
  return ReaxDB.databaseExists(path);
}

/// Deletes everything at [path], and first the copies of the database that an
/// interrupted restore, key change or 1.x migration left next to it: the next
/// open would put one of them in its place.
Future<void> deleteData(String path) async {
  final Directory directory = Directory(path);
  if (await directory.parent.exists()) {
    final RegExp copy = RegExp(
      '^${RegExp.escape(p.basename(path))}'
      r'\.((importing|replaced)-\d{9,}|rekey-\d{9,}\.rxdb|'
      r'reaxdb-migrating)$',
      // Windows writes some of them in lower case.
      caseSensitive: !Platform.isWindows,
    );
    await for (final FileSystemEntity entity in directory.parent.list()) {
      if (copy.hasMatch(p.basename(entity.path))) {
        await entity.delete(recursive: true);
      }
    }
  }
  if (await directory.exists()) await directory.delete(recursive: true);
}

/// Runs [action]. Only one app uses these files, so nothing else has to
/// wait.
Future<T> exclusively<T>(String name, Future<T> Function() action) => action();
