# reaxdb_flutter

Flutter helpers for [ReaxDB](https://pub.dev/packages/reaxdb_dart), an
embedded NoSQL database written in pure Dart. The database itself is the
`reaxdb_dart` package; this one adds what a Flutter app needs on top.

This package does three things:

- **Puts the database in the right place.** `ReaxFlutter.open('notes')`
  stores it in the app support directory, or in IndexedDB on the web. You
  never pass a path, so you never pass a relative one by mistake (relative
  paths fail on iOS and Android).
- **Keeps the encryption key safe.** With `encrypted: true`, a random
  256-bit key is created on the first launch and saved in the Keychain
  (iOS, macOS) or the Keystore (Android). Later launches read it back, and
  `ReaxFlutter.rotateKey` replaces it without ever locking the app out.
- **Keeps the interface smooth.** With `background: true` the database runs
  in its own isolate, so saving and encrypting never cost you a frame.

Coming from Hive or SharedPreferences? Add
[`reaxdb_migrate`](https://pub.dev/packages/reaxdb_migrate) and copy your
data over in one call:

```dart
final db = await ReaxFlutter.open('app');
await ReaxMigrate.fromHive(['users', 'settings'], into: db);
```

## Install

```bash
flutter pub add reaxdb_flutter
```

This package exports all of `reaxdb_dart`, so one import is enough:

```dart
import 'package:reaxdb_flutter/reaxdb_flutter.dart';
```

It supports Android, iOS, macOS, Windows, Linux and the web (JavaScript and
WebAssembly). It needs Flutter 3.44 or newer.

## Open a database

```dart
final ReaxDB db = await ReaxFlutter.open('notes');
```

The files go to `<app support directory>/reaxdb/notes`. The name may contain
letters, digits, `_`, `-` and `.`, and must start with a letter or digit.

Every option of `ReaxDB.open` is available, with the same defaults:

```dart
final ReaxDB db = await ReaxFlutter.open(
  'notes',
  syncMode: SyncMode.full,
  schemaVersion: 2,
  onUpgrade: (from, to, db) async {
    // Migrate your documents here.
  },
);
```

If you need the path itself, for example for a backup, use
`await ReaxFlutter.pathFor('notes')`.

## Encrypt it

```dart
final ReaxDB db = await ReaxFlutter.open('notes', encrypted: true);
```

What happens:

1. On the first open, a random 32-byte key is created with
   `Random.secure()`.
2. The key is saved in secure storage under `reaxdb.notes.key` and read
   back to make sure it was kept.
3. The database is opened with `EncryptionConfig.aes256(key: key)`
   (AES-256-GCM).

The key never leaves the device's secure storage, except in memory while
the database is open. There is no passphrase, so there is no slow key
derivation at startup.

### When the key is missing

If the database already has files but its key is gone, `open` throws an
`EncryptionException`. It does not create a new key, because a new key can
never read the old data. This can happen when:

- Android restores the app's files from a backup. The key cannot come
  back with them, because the Keystore is never part of a backup.
- The user or your code deleted the key.
- The database was first created without `encrypted: true`.

To avoid the Android case, exclude the `reaxdb` folder from Auto Backup, or
turn Auto Backup off. To start over, call:

```dart
await ReaxFlutter.deleteDatabase('notes');
```

This deletes the files and the key (both entries, if a rotation was
interrupted). Close the database first.

### Rotate the key

To replace the key with a new random one, pass the open database to
`ReaxFlutter.rotateKey` and keep using the database it returns:

```dart
db = await ReaxFlutter.rotateKey('notes', db);
```

The old instance is closed. Every value is encrypted again with the new
key, so this takes about as long as copying the database, and needs free
space for about two copies of it. Run it when the app is idle, not on every
launch.

The app never loses access to its data, even if it is killed halfway:

1. The new key is saved under a second entry, `reaxdb.notes.key.next`,
   and read back.
2. The database is encrypted again with the new key. A crash leaves it
   readable with the old key or the new one, never a mix.
3. The new key replaces the old one under `reaxdb.notes.key`, and the
   second entry is deleted.

If the database does not open with the main key and a second entry
exists, `ReaxFlutter.open` tries that one and, if it works, makes it the
main key. So after a crash at any step, the next `open` just works.

If `rotateKey` throws, the database is closed and still has a key that
`open` finds. Open it again:

```dart
try {
  db = await ReaxFlutter.rotateKey('notes', db);
} on Exception {
  db = await ReaxFlutter.open('notes', encrypted: true);
}
```

`rotateKey` only works on a database opened with `encrypted: true`. Pass
the same `secureStorage` you open it with.

### Storage options

By default the key is readable after the device has been unlocked once
since it started. That lets background work (push handlers, background
fetch) open the database while the phone is locked. To change this, pass
your own `FlutterSecureStorage`:

```dart
const storage = FlutterSecureStorage(
  iOptions: IOSOptions(accessibility: KeychainAccessibility.unlocked),
);
final db = await ReaxFlutter.open(
  'notes',
  encrypted: true,
  secureStorage: storage,
);
```

Use the same storage every time you open that database, or the key will
not be found. `FlutterSecureStorage` and its option types are exported by
this package, so you do not need another import.

On macOS, secure storage needs the Keychain Sharing capability. See the
[flutter_secure_storage setup notes](https://pub.dev/packages/flutter_secure_storage).
On Linux it needs `libsecret`.

## Keep everything in memory

For data that fits in memory and is read far more than it is written,
keep every value in memory, like a Hive box:

```dart
final db = await ReaxFlutter.open('settings', keepInMemory: true);

// In a build method, no FutureBuilder needed:
final theme = db.getSync<String>('theme') ?? 'light';
```

Reads and queries then never touch the disk. Writes are still saved to disk
first, so nothing is lost if the app is killed. Opening takes longer,
because it loads everything.

## Keep the interface smooth

```dart
final db = await ReaxFlutter.open('notes', background: true);
```

The database then runs in its own isolate: writing files, compacting,
encrypting and running queries no longer happen on the thread that draws
your app. Nothing else changes, every method works the same.

Use it when you store a lot, or when you encrypt. It goes well with
`keepInMemory: true`, where reads stay instant because the values are kept
on your side. A browser has no isolates, so on the web it has no effect.

## On the web

The same code runs in a browser. The data is kept in IndexedDB, under the
name `reaxdb/notes`. A few things are different there:

- One tab at a time can have a database open. A second tab gets a
  `DatabaseLockedException`.
- Everything is loaded into memory when the database opens.
- Serve the app over https (or from localhost). Browsers only offer locks
  and secure storage on secure pages.
- A browser has no Keychain. With `encrypted: true` the key is stored in the
  same browser as the data, so it does not protect against someone who can
  use that browser.
- The browser may delete the data of a site when the disk is full, and the
  user can clear it at any time.

## Watch a query

`query.watch()` gives you the result now and again after every change that
affects it:

```dart
class NotesList extends StatefulWidget {
  const NotesList({super.key, required this.db});

  final ReaxDB db;

  @override
  State<NotesList> createState() => _NotesListState();
}

class _NotesListState extends State<NotesList> {
  late final Stream<List<Map<String, dynamic>>> _notes;

  @override
  void initState() {
    super.initState();
    _notes = widget.db
        .query('notes')
        .orderBy('createdAt', descending: true)
        .watch();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _notes,
      builder: (context, snapshot) {
        final notes = snapshot.data;
        if (notes == null) return const CircularProgressIndicator();
        return ListView(
          children: [for (final note in notes) Text(note['text'] as String)],
        );
      },
    );
  }
}
```

Documents of a collection are stored under `collection:id` keys, for
example `await db.put('notes:1', {'text': 'Buy milk'})`.

How the stream behaves:

- It emits the current result as soon as you listen.
- It runs the query again only after a change that can affect the result. A
  burst of writes costs a few queries, not one per write.
- Documents that expire leave the result on time.
- A query error arrives as a stream error, and the stream keeps going.
- It closes when the database is closed, and `rotateKey` closes it: watch
  the query again on the database it returns.

Create the stream once, in `initState`, and not in `build`. Each new stream
runs the query again.

`db.watchQuery(query)`, from earlier versions, still works. It waits 50 ms
after a change (set it with `debounce:`) and skips a result equal to the
previous one (unless you pass `distinct: false`).

## Example

The [example](example) folder has a small notes app: an encrypted database,
a list and a counter that update themselves, filters, and swipe to delete.

<p>
  <img src="doc/screenshots/notes_light.png" width="240" alt="The notes app">
  <img src="doc/screenshots/notes_dark.png" width="240" alt="The notes app in dark mode">
</p>

## Working on this package

`reaxdb_dart` lives in its own repository,
[Reax-BD](https://github.com/dvxlabs520/Reax-BD). To test changes to both at
once, clone it next to this folder and add a `pubspec_overrides.yaml` here
(it is ignored by git):

```yaml
dependency_overrides:
  reaxdb_dart:
    path: ../Reax-BD
```

Do the same in `example/` with `path: ../../Reax-BD`.

## License

MIT. See [LICENSE](LICENSE).
