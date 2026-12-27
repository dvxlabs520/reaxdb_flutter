/// Where databases live, and what it takes to share them safely there.
///
/// Files on a device, IndexedDB in a browser: the right one is picked at
/// compile time.
library;

export 'location_io.dart' if (dart.library.js_interop) 'location_web.dart';
