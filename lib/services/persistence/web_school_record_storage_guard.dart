import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:mayabela/services/persistence/browser_storage_policy.dart';

/// Drops school records before they reach browser storage.
class WebSchoolRecordStorageGuard extends SharedPreferencesStorePlatform {
  WebSchoolRecordStorageGuard(this._inner);

  final SharedPreferencesStorePlatform _inner;

  static void install() {
    if (!BrowserStoragePolicy.enforced) return;
    final current = SharedPreferencesStorePlatform.instance;
    if (current is WebSchoolRecordStorageGuard) return;
    SharedPreferencesStorePlatform.instance = WebSchoolRecordStorageGuard(
      current,
    );
  }

  @override
  Future<bool> remove(String key) => _inner.remove(key);

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (!BrowserStoragePolicy.allows(key)) {
      await _inner.remove(key);
      return true;
    }
    return _inner.setValue(valueType, key, value);
  }

  @override
  Future<bool> clear() => _inner.clear();

  @override
  Future<bool> clearWithPrefix(String prefix) =>
      // ignore: deprecated_member_use
      _inner.clearWithPrefix(prefix);

  @override
  Future<bool> clearWithParameters(ClearParameters parameters) =>
      _inner.clearWithParameters(parameters);

  @override
  Future<Map<String, Object>> getAll() =>
      _withoutSchoolRecords(_inner.getAll());

  @override
  Future<Map<String, Object>> getAllWithPrefix(String prefix) =>
      _withoutSchoolRecords(
        // ignore: deprecated_member_use
        _inner.getAllWithPrefix(prefix),
      );

  @override
  Future<Map<String, Object>> getAllWithParameters(
    GetAllParameters parameters,
  ) => _withoutSchoolRecords(_inner.getAllWithParameters(parameters));

  Future<Map<String, Object>> _withoutSchoolRecords(
    Future<Map<String, Object>> pending,
  ) async {
    final all = await pending;
    if (!BrowserStoragePolicy.enforced) return all;
    final kept = <String, Object>{};
    for (final entry in all.entries) {
      if (BrowserStoragePolicy.allows(entry.key)) {
        kept[entry.key] = entry.value;
      } else {
        await _inner.remove(entry.key);
      }
    }
    return kept;
  }
}
