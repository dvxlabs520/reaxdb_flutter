# reaxdb_flutter example

A small notes app. It opens an encrypted ReaxDB database with
`ReaxFlutter.open`, in an isolate of its own, and shows the notes with a
`StreamBuilder` over `query.watch()`. Add, check and swipe away notes,
and the list and the counter update by themselves.

```bash
flutter run             # or: flutter run -d chrome
```

To run the end-to-end test on a simulator or device, with the real
Keychain or Keystore:

```bash
flutter test integration_test
```

The screenshots of the README come from
`flutter test tool/screenshots_test.dart`, which leaves them in
`build/screenshots`.
