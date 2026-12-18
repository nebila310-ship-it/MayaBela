import 'package:flutter/foundation.dart';

/// What the website may leave in browser storage after sign-in.
///
/// The web app used to copy the whole school cache into `localStorage`
/// under `flutter.*` keys. A student sign-in then left the student registry,
/// admissions, inventory, lesson plans, and chats readable in devtools.
/// On the web those records stay in memory for the open tab only.
abstract final class BrowserStoragePolicy {
  /// Unit tests turn this on. The website always enforces it.
  @visibleForTesting
  static bool debugEnforce = false;

  static bool get enforced => debugEnforce || kIsWeb;

  /// Preferences that are not student or school records.
  static const allowedKeys = <String>{
    'app_language_code',
    'login_last_school_id',
    'login_last_school_brand',
    'login_school_brands_v1',
    'login_remember_enabled',
    'login_saved_entries',
    'session_username',
    'session_school_id',
    'session_role_key',
    'session_staff_roles',
    'web_erp_favorites_v1',
    'web_erp_recents_v1',
    'web_erp_sidebar_collapsed',
    'user_pref_compact_dashboard',
    'user_pref_card_order_v1',
    'user_pref_ethiopian_holidays',
    'user_pref_sync_device_calendar',
    'user_pref_notification_sounds',
    'user_pref_auto_open_notifications',
    'user_pref_haptic_feedback',
    'user_pref_dark_mode',
    'user_pref_classroom_sidebar_collapsed',
    'notification_prefs_by_role',
    'app_lock_background_minutes',
    'platform_expiry_last_notify',
    // Pending writes only — not the full school cache. Lets Assign keep
    // working while the school JWT is still catching up.
    'cloud_outbox_full_push_pending_v1',
    'cloud_outbox_mutations_v1',
  };

  static String bareKey(String key) {
    const prefix = 'flutter.';
    if (key.startsWith(prefix)) return key.substring(prefix.length);
    return key;
  }

  /// School-record keys are refused on the web. Phone and desktop builds
  /// still keep the offline cache.
  static bool allows(String key) {
    if (!enforced) return true;
    final name = bareKey(key);
    if (allowedKeys.contains(name)) return true;
    // Splash and login chrome: school name and logo, not a roster.
    if (name.startsWith('mayabela_')) return true;
    return false;
  }
}
