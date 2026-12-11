import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'package:mayabela/models/app_notification.dart';
import 'package:mayabela/models/message.dart';
import 'package:mayabela/models/notification_preference.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/enrollment_service.dart';
import 'package:mayabela/services/notification_preference_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/notification_audience.dart';
import 'package:mayabela/services/user_preferences_service.dart';

/// Device tray / lock-screen alerts via local notifications.
/// When the recipient is logged in, shows immediately; otherwise
/// [PendingNotificationStore] delivers on next login.
class PushNotificationService {
  PushNotificationService._();
  static final instance = PushNotificationService._();

  static const _channelId = 'maya_school_alerts';
  static const _channelName = 'Maya School Alerts';
  static const _platformChannelId = 'maya_platform_owner';
  static const _platformChannelName = 'Maya Platform Owner';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  int _idCounter = 0;

  Future<void> init() async {
    if (_initialized || kIsWeb) return;

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    await _plugin.initialize(
      const InitializationSettings(android: androidSettings, iOS: iosSettings),
    );

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: 'Homework, messages, transport and school updates',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      ),
    );
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        _platformChannelId,
        _platformChannelName,
        description: 'Subscription expiry and platform owner alerts',
        importance: Importance.max,
      ),
    );

    await ensurePermission();
    _initialized = true;
  }

  Future<bool> ensurePermission() async {
    if (kIsWeb) return false;

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      final granted = await android.requestNotificationsPermission();
      if (granted == true) return true;
      final enabled = await android.areNotificationsEnabled();
      return enabled ?? false;
    }

    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      final granted = await ios.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }

    return true;
  }

  bool matchesCurrentRecipient({
    required NotificationType type,
    required String recipientRole,
    String? targetStudentId,
    String? targetClassName,
    String? recipientStaffId,
    String? recipientStaffRole,
    List<String>? recipientUsernames,
    String? recipientUsername,
  }) {
    final user = AuthService.currentUser;
    if (user == null) return false;
    final staffTarget = recipientStaffRole?.trim() ?? '';
    if (staffTarget.isNotEmpty) {
      if (!StaffRoles.holds(user.staffRoles, staffTarget)) return false;
    } else if (user.roleKey != recipientRole) {
      return false;
    }

    final prefs = NotificationPreferenceService.instance;
    if (!prefs.isEnabled(recipientRole, NotificationPreferenceKey.master)) {
      return false;
    }
    final category = preferenceKeyForType(type);
    if (!prefs.isEnabled(recipientRole, category)) return false;

    final addressedToThisPerson =
        (recipientUsername != null && recipientUsername.trim().isNotEmpty) ||
        (recipientUsernames != null &&
            recipientUsernames.any((u) => u.trim().isNotEmpty)) ||
        (recipientStaffId != null && recipientStaffId.trim().isNotEmpty);
    final preview = AppNotification(
      id: 'audience',
      title: '',
      body: '',
      type: type,
      fromRole: '',
      fromName: '',
      recipientRole: recipientRole,
      createdAt: DateTime.now(),
      targetStudentId: targetStudentId,
      targetClassName: targetClassName,
    );

    if (recipientRole == AuthService.roleParent) {
      EnrollmentService.instance.ensureSeeded();
      final linked = AuthService.activeLinkedStudentIds()
          .map((id) => id.trim().toUpperCase())
          .where((id) => id.isNotEmpty)
          .toSet();
      if (!familyNotificationReaches(
        item: preview,
        linkedStudentIds: linked,
        addressedToThisPerson: addressedToThisPerson,
      )) {
        return false;
      }
    }

    if (recipientRole == AuthService.roleStudent) {
      final linked = <String>{
        if ((user.linkedStudentId ?? '').trim().isNotEmpty)
          user.linkedStudentId!.trim().toUpperCase(),
        ...user.linkedStudentIds
            .map((id) => id.trim().toUpperCase())
            .where((id) => id.isNotEmpty),
      };
      if (linked.isEmpty) return false;
      if (!familyNotificationReaches(
        item: preview,
        linkedStudentIds: linked,
        addressedToThisPerson: addressedToThisPerson,
      )) {
        return false;
      }
    }

    if (recipientRole == AuthService.roleTeacher &&
        staffTarget.isEmpty &&
        !teacherClassNotificationReaches(
          type: type,
          targetClassName: targetClassName,
          assignedClasses: AuthService.accessClassNamesForSync(),
          addressedToThisPerson: addressedToThisPerson,
        )) {
      return false;
    }

    if (recipientUsername != null &&
        recipientUsername.trim().toLowerCase() != user.username.toLowerCase()) {
      return false;
    }

    if (recipientUsernames != null && recipientUsernames.isNotEmpty) {
      final allowed = recipientUsernames
          .map((u) => u.trim().toLowerCase())
          .where((u) => u.isNotEmpty)
          .toSet();
      if (!allowed.contains(user.username.toLowerCase())) return false;
    }

    if (recipientStaffId != null && recipientStaffId.trim().isNotEmpty) {
      final viewerStaffId = StaffMemberOption.viewerCompositeStaffId(
        user.roleKey,
      );
      if (viewerStaffId == null ||
          !StaffMemberOption.idsEqual(viewerStaffId, recipientStaffId)) {
        return false;
      }
    }

    return true;
  }

  Future<void> showForEvent({
    required NotificationType type,
    required String recipientRole,
    required String title,
    required String body,
    String? targetStudentId,
    String? targetClassName,
    String? recipientStaffId,
    String? recipientStaffRole,
    List<String>? recipientUsernames,
    String? recipientUsername,
  }) async {
    if (kIsWeb || !_initialized) return;

    if (!matchesCurrentRecipient(
      type: type,
      recipientRole: recipientRole,
      targetStudentId: targetStudentId,
      targetClassName: targetClassName,
      recipientStaffId: recipientStaffId,
      recipientStaffRole: recipientStaffRole,
      recipientUsernames: recipientUsernames,
      recipientUsername: recipientUsername,
    )) {
      return;
    }

    await showTrayNotification(title: title, body: body);
  }

  Future<void> showTrayNotification({
    required String title,
    required String body,
  }) async {
    if (kIsWeb || !_initialized) return;

    await ensurePermission();
    final playSound = UserPreferencesService.instance.notificationSounds;

    await _plugin.show(
      ++_idCounter,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription:
              'Homework, messages, transport and school updates',
          importance: Importance.max,
          priority: Priority.high,
          playSound: playSound,
          enableVibration: true,
          icon: '@mipmap/ic_launcher',
          visibility: NotificationVisibility.public,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: playSound,
        ),
      ),
    );
  }

  /// Platform owner alerts — not tied to a school user role.
  Future<void> showPlatformOwnerAlert({
    required String title,
    required String body,
  }) async {
    if (kIsWeb || !_initialized) return;

    await _plugin.show(
      ++_idCounter,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _platformChannelId,
          _platformChannelName,
          channelDescription: 'Subscription expiry and platform owner alerts',
          importance: Importance.max,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
    );
  }
}
