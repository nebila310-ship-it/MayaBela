import 'package:flutter/material.dart';

import 'package:mayabela/screens/admin_dashboard.dart';
import 'package:mayabela/screens/admin_enrollment_screens.dart';
import 'package:mayabela/screens/driver_dashboard.dart';
import 'package:mayabela/screens/login_screen.dart';
import 'package:mayabela/screens/parent_dashboard.dart';
import 'package:mayabela/screens/staff_dashboard.dart';
import 'package:mayabela/screens/student_dashboard.dart';
import 'package:mayabela/screens/teacher_dashboard.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/dashboard_badge_service.dart';
import 'package:mayabela/services/notification_service.dart';
import 'package:mayabela/services/staff_registry_notifier.dart';
import 'package:mayabela/utils/app_navigator.dart';
import 'package:mayabela/widgets/app_floating_chrome.dart';

class AuthNavigation {
  static const portalLogin = 'login';
  static const portalStaff = 'staff';

  static String portalKindForCurrentUser() {
    final user = AuthService.currentUser;
    if (user == null) return portalLogin;
    if (AuthService.isAdministrationStaff) return portalStaff;
    return user.roleKey;
  }

  /// Refresh must not dump administration staff onto Classroom just because
  /// the teacher registry has not loaded yet. Never demote staff → teacher
  /// on a live session; promote teacher → staff when roles appear.
  @visibleForTesting
  static String? portalKindAfterUpdate({
    required String current,
    required String incoming,
  }) {
    if (incoming == current) return null;
    if (current == portalStaff && incoming == AuthService.roleTeacher) {
      return null;
    }
    return incoming;
  }

  static Widget homeForCurrentUser() {
    final user = AuthService.currentUser;
    if (user == null) return const LoginScreen();
    // Administration staff share cloud roleKey "teacher" but must not land on
    // the classroom teacher shell — route by staffRoles instead.
    if (AuthService.isAdministrationStaff) {
      return const AppFloatingChrome(child: StaffDashboard());
    }
    return AppFloatingChrome(child: dashboardForRole(user.roleKey));
  }

  /// Ends the session and returns the user to the login screen.
  static Future<void> performLogout() async {
    if (AuthService.currentUser == null) return;
    await AuthService.clearSession();
    NotificationService.instance.clearForLogout();
    DashboardBadgeService.instance.clearForLogout();

    final navigator = rootNavigatorKey.currentState;
    if (navigator != null) {
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
      );
    }
  }

  static Widget dashboardForRole(String roleKey) {
    switch (roleKey) {
      case AuthService.roleStaff:
        return const StaffDashboard();
      case AuthService.roleTeacher:
        if (AuthService.isAdministrationStaff) {
          return const StaffDashboard();
        }
        return const TeacherDashboard();
      case AuthService.roleParent:
        return AuthService.isParentAccessApproved()
            ? const ParentDashboard()
            : const ParentPendingScreen();
      case AuthService.roleAdmin:
        return const AdminDashboard();
      case AuthService.roleDriver:
        return const DriverDashboard();
      case AuthService.roleStudent:
        return const StudentDashboard();
      default:
        return const LoginScreen();
    }
  }
}

/// Home after a browser refresh. Re-routes Classroom → staff desk if the
/// restored JWT was a teacher account whose administration roles arrive a
/// moment later from session prefs or the teacher registry.
class AuthSessionHome extends StatefulWidget {
  const AuthSessionHome({super.key});

  @override
  State<AuthSessionHome> createState() => _AuthSessionHomeState();
}

class _AuthSessionHomeState extends State<AuthSessionHome> {
  late String _kind;
  late Widget _child;

  @override
  void initState() {
    super.initState();
    _kind = AuthNavigation.portalKindForCurrentUser();
    _child = AuthNavigation.homeForCurrentUser();
    AuthService.sessionListenable.addListener(_sync);
    StaffRegistryNotifier.instance.addListener(_sync);
  }

  @override
  void dispose() {
    AuthService.sessionListenable.removeListener(_sync);
    StaffRegistryNotifier.instance.removeListener(_sync);
    super.dispose();
  }

  void _sync() {
    final next = AuthNavigation.portalKindAfterUpdate(
      current: _kind,
      incoming: AuthNavigation.portalKindForCurrentUser(),
    );
    if (next == null || !mounted) return;
    setState(() {
      _kind = next;
      _child = AuthNavigation.homeForCurrentUser();
    });
  }

  @override
  Widget build(BuildContext context) => _child;
}
