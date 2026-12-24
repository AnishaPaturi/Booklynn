import 'local_book_store.dart';
import 'local_book_store_factory_stub.dart'
    if (dart.library.js_interop) 'local_book_store_factory_web.dart' as platform;

LocalBookStore? createBrowserBookStore() => platform.createBrowserBookStore();
