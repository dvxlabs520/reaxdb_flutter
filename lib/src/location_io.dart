import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The path of `<directory>/<name>` in the app support directory.
Future<String> locate(String directory, String name) async {
  final Directory support = await getApplicationSupportDirectory();
  return p.join(support.path, directory, name);
}

/// The spelling of [path] that an open database reports as its own.
String canonicalPath(String path) => p.canonicalize(path);

/// Whether anything is stored at [path], a database or not.
Future<bool> hasData(String path) async {
  final Directory directory = Directory(path);
  if (!await directory.exists()) return false;
  return !(await directory.list().isEmpty);
}

/// Deletes everything at [path].
Future<void> deleteData(String path) async {
  final Directory directory = Directory(path);
  if (await directory.exists()) await directory.delete(recursive: true);
}

/// Runs [action]. Only one app uses these files, so nothing else has to
/// wait.
Future<T> exclusively<T>(String name, Future<T> Function() action) => action();
