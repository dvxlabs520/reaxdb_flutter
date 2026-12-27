import 'dart:async';
import 'dart:js_interop';

import 'package:path/path.dart' as p;
import 'package:reaxdb_dart/reaxdb_dart.dart';

/// The name of the database: a browser keeps them by name, per site.
Future<String> locate(String directory, String name) async =>
    p.posix.join(directory, name);

/// The spelling of [path] that an open database reports as its own.
String canonicalPath(String path) => p.posix.normalize(path);

/// Whether there is a database called [path].
Future<bool> hasData(String path) => ReaxDB.databaseExists(path);

/// Deletes the database called [path].
Future<void> deleteData(String path) => ReaxDB.deleteDatabase(path);

/// Runs [action] while no other tab of this site runs one for [name].
///
/// Two tabs opened for the first time at once must not both create a key.
/// Browsers offer locks only on secure pages (https, or localhost), like the
/// secure storage that keeps the key.
Future<T> exclusively<T>(String name, Future<T> Function() action) async {
  final _LockManager? locks = _navigator?.locks;
  if (locks == null) return action();
  final Completer<T> result = Completer<T>();
  Future<void> run() async {
    try {
      result.complete(await action());
    } catch (error, stackTrace) {
      result.completeError(error, stackTrace);
    }
  }

  locks
      .request('reaxdb_flutter:$name', ((JSAny? _) => run().toJS).toJS)
      .toDart
      .then<void>(
        (_) {},
        onError: (Object error, StackTrace stackTrace) {
          if (!result.isCompleted) result.completeError(error, stackTrace);
        },
      );
  return result.future;
}

@JS('navigator')
external _Navigator? get _navigator;

extension type _Navigator._(JSObject _) implements JSObject {
  external _LockManager? get locks;
}

extension type _LockManager._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> request(String name, JSFunction callback);
}
