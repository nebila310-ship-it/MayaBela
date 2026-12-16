import 'package:web/web.dart' as web;

import 'package:mayabela/services/persistence/browser_storage_policy.dart';

/// Removes school-record `flutter.*` keys already sitting in this browser.
void purgeDisallowedBrowserRecords() {
  _purgeFlutterKeys(web.window.localStorage);
  _purgeFlutterKeys(web.window.sessionStorage);
}

void _purgeFlutterKeys(web.Storage storage) {
  final doomed = <String>[];
  for (var i = 0; i < storage.length; i++) {
    final key = storage.key(i);
    if (key == null || !key.startsWith('flutter.')) continue;
    if (!BrowserStoragePolicy.allows(key)) doomed.add(key);
  }
  for (final key in doomed) {
    storage.removeItem(key);
  }
}
