import 'package:flutter/foundation.dart';

import 'package:mayabela/database/supabase/supabase_bootstrap.dart';
import 'package:mayabela/database/supabase/supabase_storage_bootstrap.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/golive_service.dart';
import 'package:mayabela/services/maya_school_analytics_service.dart';
import 'package:mayabela/services/qa_findings_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

/// Counts-only snapshot so Maya can answer live desk questions without PII.
class MayaLiveSnapshot {
  const MayaLiveSnapshot({
    required this.schoolId,
    required this.students,
    required this.teachers,
    required this.openFindings,
    required this.overdueFindings,
    required this.mfaEnrolled,
    required this.mfaRequired,
    required this.cloudReady,
    required this.storageReady,
    this.lastBackupAt,
  });

  final String schoolId;
  final int students;
  final int teachers;
  final int openFindings;
  final int overdueFindings;
  final int mfaEnrolled;
  final bool mfaRequired;
  final bool cloudReady;
  final bool storageReady;
  final DateTime? lastBackupAt;

  Map<String, dynamic> toMap() => {
        'schoolId': schoolId,
        'students': students,
        'teachers': teachers,
        'openFindings': openFindings,
        'overdueFindings': overdueFindings,
        'mfaEnrolled': mfaEnrolled,
        'mfaRequired': mfaRequired,
        'cloudReady': cloudReady,
        'storageReady': storageReady,
        'lastBackupAt': lastBackupAt?.toIso8601String(),
        'analytics': MayaSchoolAnalyticsService.instance.cloudFacts(),
      };

  String get summary {
    final backup = lastBackupAt == null
        ? 'none yet'
        : lastBackupAt!.toLocal().toString().split('.').first;
    return 'Live school snapshot: $students students, $teachers staff, '
        '$openFindings open QA findings ($overdueFindings overdue), '
        '$mfaEnrolled MFA enrolled (${mfaRequired ? 'required' : 'optional'}), '
        'cloud ${cloudReady ? 'ready' : 'offline'}, '
        'storage ${storageReady ? 'ready' : 'check'}, last backup $backup.';
  }

  static MayaLiveSnapshot capture([String? schoolId]) {
    final sid = (schoolId ??
            AuthService.activeSchoolId ??
            AuthService.currentUser?.schoolId ??
            '')
        .trim()
        .toUpperCase();
    final qa = QaFindingsService.instance.metricsForSchool(sid);
    final cap = GoliveService.instance.capacitySnapshot();
    final teachers = TeacherRegistryService.instance
        .teachersForSchool(sid)
        .length;
    return MayaLiveSnapshot(
      schoolId: sid,
      students: StudentRegistryService.instance.studentsForSchool(sid).length,
      teachers: teachers,
      openFindings: qa.open,
      overdueFindings: qa.overdue,
      mfaEnrolled: cap.mfaEnrolled,
      mfaRequired: cap.mfaRequired,
      cloudReady: cap.cloudReady,
      storageReady: SupabaseStorageBootstrap.lastError == null &&
          !SupabaseStorageBootstrap.deferred &&
          cap.cloudReady,
      lastBackupAt: cap.lastBackupAt,
    );
  }
}

class MayaChatMessage {
  const MayaChatMessage({
    required this.id,
    required this.text,
    required this.fromUser,
    required this.at,
  });

  final String id;
  final String text;
  final bool fromUser;
  final DateTime at;
}

/// Role-branded Maya assistant: titles, suggestions, cloud AI + local fallback.
class MayaAssistantService {
  MayaAssistantService._();
  static final instance = MayaAssistantService._();

  static const rolePlatformOwner = 'platform_owner';

  bool get isCloudAvailable => SupabaseBootstrap.isInitialized;

  /// One brand for every role — always "Maya Assistant".
  static String titleForRole(String? roleKey) => 'Maya Assistant';

  static String subtitleForRole(String? roleKey) {
    return switch (roleKey) {
      AuthService.roleAdmin =>
        'Ask me to calculate from live school data — late, absent, grades, '
            'participation — or how to run a screen.',
      AuthService.roleTeacher =>
        'Ask for class vs school attendance, grades, participation, or how to '
            'enter marks.',
      AuthService.roleStudent =>
        'Study tips, homework help, and how to use your student portal.',
      AuthService.roleParent =>
        'Questions about your children, fees, bus, and school updates.',
      AuthService.roleDriver =>
        'Guidance for routes, passenger check-in, and live map tools.',
      rolePlatformOwner =>
        'Platform schools, billing insights, and console workflows.',
      _ => 'Your MaJo e-School Bridge assistant.',
    };
  }

  static List<String> suggestionsForRole(String? roleKey) {
    return switch (roleKey) {
      AuthService.roleAdmin => const [
          'How many late and absent today, by class and whole school?',
          'Grade, attendance and participation matrix',
          'What is the current school status?',
        ],
      AuthService.roleTeacher => const [
          'Late and absent in my class today vs the whole school',
          'Grade, attendance and participation matrix for my classes',
          'How do I take attendance?',
        ],
      AuthService.roleStudent => const [
          'Where are my homework tasks?',
          'How do I see my grades?',
          'How do I change my password?',
        ],
      AuthService.roleParent => const [
          'How do I track the school bus?',
          'Where can I see fees?',
          'How do I link another child?',
        ],
      AuthService.roleDriver => const [
          'How do I scan passengers on board?',
          'Where is the live map?',
          'How do I report a route issue?',
        ],
      rolePlatformOwner => const [
          'How do I create a new school?',
          'Where is the audit log?',
          'How do enrollment metrics work?',
        ],
      _ => const [
          'What can you help me with?',
          'How do I open settings?',
        ],
    };
  }

  String welcomeMessage(String? roleKey) {
    final title = titleForRole(roleKey);
    return 'Hi — I am $title. Ask me to calculate from this school\'s live '
        'data (late and absent today, class vs school, grades, participation, '
        'or the at-risk matrix), or tap a suggestion to get started.';
  }

  Future<String> reply({
    required String roleKey,
    required String userMessage,
    List<MayaChatMessage> history = const [],
  }) async {
    final trimmed = userMessage.trim();
    if (trimmed.isEmpty) {
      return 'Send a short question and I will help.';
    }

    final live = MayaLiveSnapshot.capture();
    final calculated = MayaSchoolAnalyticsService.instance.tryAnswer(
      trimmed,
      roleKey: roleKey,
    );
    if (calculated != null && calculated.trim().isNotEmpty) {
      return calculated.trim();
    }

    final cloud = await _tryCloudReply(
      roleKey: roleKey,
      userMessage: trimmed,
      history: history,
      live: live,
    );
    if (cloud != null && cloud.trim().isNotEmpty) return cloud.trim();

    return _localReply(
      roleKey: roleKey,
      userMessage: trimmed,
      live: live,
    );
  }

  Future<String?> _tryCloudReply({
    required String roleKey,
    required String userMessage,
    required List<MayaChatMessage> history,
    required MayaLiveSnapshot live,
  }) async {
    if (!isCloudAvailable) return null;
    try {
      final result = await SupabaseBootstrap.client.functions.invoke(
        'maya-assistant-chat',
        body: {
          'roleKey': roleKey,
          'message': userMessage,
          'liveContext': live.toMap(),
          'history': history
              .take(12)
              .map(
                (m) => {
                  'role': m.fromUser ? 'user' : 'model',
                  'text': m.text,
                },
              )
              .toList(),
        },
      );
      final data = result.data is Map
          ? Map<String, dynamic>.from(result.data as Map)
          : null;
      final text = data?['reply'] as String?;
      if (text == null || text.trim().isEmpty) return null;
      return text;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('MayaAssistantService cloud failed: $e');
      }
      return null;
    }
  }

  String _localReply({
    required String roleKey,
    required String userMessage,
    MayaLiveSnapshot? live,
  }) {
    final q = userMessage.toLowerCase();
    final snap = live ?? MayaLiveSnapshot.capture();
    if (_wantsOpsLive(q)) {
      return snap.summary;
    }

    if (_matches(q, ['hello', 'hi', 'hey', 'selam', 'ሰላም'])) {
      return welcomeMessage(roleKey);
    }
    if (_matches(q, ['who are you', 'what are you', 'your name'])) {
      return 'I am ${titleForRole(roleKey)}, your in-app guide for '
          'MaJo e-School Bridge.';
    }
    if (_matches(q, ['help', 'what can you', 'capabilities'])) {
      return '${subtitleForRole(roleKey)}\n\n'
          'Try one of the suggested questions, or ask about a screen '
          'you see on your dashboard.';
    }

    return switch (roleKey) {
      AuthService.roleAdmin => _adminLocal(q, roleKey),
      AuthService.roleTeacher => _teacherLocal(q, roleKey),
      AuthService.roleStudent => _studentLocal(q, roleKey),
      AuthService.roleParent => _parentLocal(q, roleKey),
      AuthService.roleDriver => _driverLocal(q, roleKey),
      rolePlatformOwner => _ownerLocal(q, roleKey),
      _ => _genericLocal(q, roleKey: roleKey),
    };
  }

  String _adminLocal(String q, String roleKey) {
    if (_matches(q, ['parent', 'approv', 'link'])) {
      return 'Open Parent Approvals from Quick actions. Review pending '
          'link requests, then Approve or Reject. Approved parents can see '
          'only their linked children.';
    }
    if (_matches(q, ['add teacher', 'teacher'])) {
      return 'Use Add Teacher to register staff, assign classes, and create '
          'their login. They appear under Staff after save and cloud sync.';
    }
    if (_matches(q, ['add student', 'student'])) {
      return 'Use Add Student to enroll a learner with class, guardians, and '
          'IDs. Parents can then request a link using the student ID.';
    }
    if (_matches(q, ['attendance', 'late', 'absent'])) {
      return 'Open Attendance to mark present, late, and absent by class. '
          'Ask Maya “how many late and absent today” for calculated school '
          'and class totals from the saved register.';
    }
    if (_matches(q, ['grade', 'approval', 'workflow'])) {
      return 'Teachers submit grades; Admins review them in Grade Approvals. '
          'Grade workflow settings control whether approval is required '
          'before parents see published scores.';
    }
    if (_matches(q, ['finance', 'fee'])) {
      return 'Finance shows fee records for the school. Live payment providers '
          'are still being connected — parents can view due amounts in Fees.';
    }
    if (_matches(q, ['transport', 'bus'])) {
      return 'Transport lets you manage buses, drivers, and assignments. '
          'Drivers use Scan QR for boarding; parents track via Bus Tracking.';
    }
    return _genericLocal(q, roleKey: roleKey);
  }

  String _teacherLocal(String q, String roleKey) {
    if (_matches(q, ['grade', 'mark', 'score'])) {
      return 'Open Grades, pick an assigned class and subject, enter marks, '
          'then submit for approval if your school requires it.';
    }
    if (_matches(q, ['attendance'])) {
      return 'Open Attendance, choose your class, mark present/absent, and '
          'save the session. Homeroom teachers see their classes first.';
    }
    if (_matches(q, ['message', 'parent', 'chat'])) {
      return 'Open Messages to chat with parents linked to your classes. '
          'Keep conversations about the specific student when possible.';
    }
    if (_matches(q, ['homework'])) {
      return 'Open Homework, select a class you teach, post the task with '
          'subject and due details. Parents and students see it for that class.';
    }
    if (_matches(q, ['approv', 'parent link'])) {
      return 'If you are a homeroom teacher, Parent Approvals lists link '
          'requests for your classes so you can verify the child.';
    }
    return _genericLocal(q, roleKey: roleKey);
  }

  String _studentLocal(String q, String roleKey) {
    if (_matches(q, ['homework', 'assignment'])) {
      return 'Open Homework to see assignments for your class. Complete work '
          'offline if needed, then check Announcements for teacher updates.';
    }
    if (_matches(q, ['grade', 'result', 'score'])) {
      return 'Open Grade Reports to view published scores. Draft grades may '
          'stay hidden until school admin approval.';
    }
    if (_matches(q, ['password', 'login'])) {
      return 'Open Settings → Change password. Use a password with at least '
          '10 characters. Ask admin if you need a reset.';
    }
    if (_matches(q, ['timetable', 'schedule'])) {
      return 'Open Timetable to see your class schedule for the week.';
    }
    if (_matches(q, ['study', 'exam', 'tutor', 'learn'])) {
      return 'Try this study loop: review today\'s homework, check Learning '
          'Materials for notes, then quiz yourself from Grade Reports topics. '
          'Ask your teacher in Messages if something is unclear.';
    }
    return _genericLocal(q, roleKey: roleKey);
  }

  String _parentLocal(String q, String roleKey) {
    if (_matches(q, ['bus', 'track', 'transport'])) {
      return 'Open Bus Tracking to follow your child\'s assigned bus when the '
          'driver shares a live position. Make sure your parent link is approved.';
    }
    if (_matches(q, ['fee', 'payment', 'pay'])) {
      return 'Open Fees & Payments to see amounts due for your linked children. '
          'Online payment providers are rolling out — pay at school if offline.';
    }
    if (_matches(q, ['link', 'child', 'kids', 'children'])) {
      return 'Use My Children / link child flow with the school Student ID and '
          'date of birth. Admin or homeroom teacher must approve before full access.';
    }
    if (_matches(q, ['grade', 'homework', 'attendance'])) {
      return 'After approval, open Grades, Homework, or Attendance for each '
          'linked child. Switch children from the child picker when you have more than one.';
    }
    return _genericLocal(q, roleKey: roleKey);
  }

  String _driverLocal(String q, String roleKey) {
    if (_matches(q, ['scan', 'qr', 'board', 'onboard'])) {
      return 'Open Scan QR (or Pick-up / Drop-off) and scan each student card. '
          'Onboard marks them on the bus; discharge marks drop-off.';
    }
    if (_matches(q, ['map', 'live', 'gps', 'location'])) {
      return 'Open Live Map to share your bus position with the school and '
          'parents. Location permission must stay enabled while driving.';
    }
    if (_matches(q, ['passenger', 'list', 'route'])) {
      return 'Open Passenger List for today\'s assigned students, and My Route '
          'for route details. Report problems with Report Issue.';
    }
    if (_matches(q, ['issue', 'problem', 'break', 'late'])) {
      return 'Use Report Issue to notify school admin about delays, vehicle, '
          'or passenger problems. Also send a short note in Messages if urgent.';
    }
    return _genericLocal(q, roleKey: roleKey);
  }

  String _ownerLocal(String q, String roleKey) {
    if (_matches(q, ['create', 'new school', 'add school'])) {
      return 'Tap New school, fill school ID/name/admin contact, then send '
          'admin credentials. Track onboarding from the school detail checklist.';
    }
    if (_matches(q, ['audit'])) {
      return 'Open Audit log from the menu to review platform actions such as '
          'school creates, blocks, and credential sends.';
    }
    if (_matches(q, ['billing', 'revenue', 'enrollment', 'student'])) {
      return 'The header chips show active schools, billable students, and '
          'estimated monthly revenue. Open a school for enrollment metrics.';
    }
    if (_matches(q, ['export', 'backup'])) {
      return 'Use Export backup (JSON) or Export schools (CSV) from the menu '
          'for offline records. Keep PIN access private.';
    }
    if (_matches(q, ['sms', 'expir'])) {
      return 'Bulk SMS · expiring helps notify schools nearing subscription '
          'expiry. Confirm phone numbers before sending.';
    }
    return _genericLocal(q, roleKey: roleKey);
  }

  String _genericLocal(String q, {String? roleKey}) {
    if (_matches(q, ['setting', 'language', 'theme'])) {
      return 'Open Settings from your dashboard Account section to change '
          'language, password, and notification preferences.';
    }
    if (_matches(q, ['message', 'chat'])) {
      return 'School Messages is for people (teachers, parents, staff). '
          'This Maya chat is for product guidance and quick how-to answers.';
    }
    return 'I can calculate live school numbers (late/absent today, class vs '
        'school, grades, participation, at-risk matrix) and help with '
        '${titleForRole(roleKey)} screens. Ask a data question or a feature '
        'name, or tap a suggestion.';
  }

  bool _wantsOpsLive(String q) {
    return _matches(q, [
      'live snapshot',
      'open finding',
      'overdue finding',
      'mfa enrolled',
      'last backup',
    ]);
  }

  bool _matches(String q, List<String> keys) {
    for (final key in keys) {
      if (q.contains(key)) return true;
    }
    return false;
  }
}
