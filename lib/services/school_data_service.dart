import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:mayabela/constants/school_subjects.dart';
import 'package:mayabela/database/id_utils.dart';
import 'package:mayabela/database/models/database_models.dart';
import 'package:mayabela/database/school_database_service.dart';
import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/models/announcement.dart';
import 'package:mayabela/models/attendance_window.dart';
import 'package:mayabela/models/app_notification.dart';
import 'package:mayabela/models/bus_route.dart';
import 'package:mayabela/models/calendar_event.dart';
import 'package:mayabela/models/fee_record.dart';
import 'package:mayabela/models/message.dart';
import 'package:mayabela/models/school_class.dart';
import 'package:mayabela/models/student_conduct.dart';
import 'package:mayabela/models/attendance_intelligence_models.dart';
import 'package:mayabela/models/teacher_features.dart';
import 'package:mayabela/services/admin_registry_service.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/demo_content.dart';
import 'package:mayabela/services/school_scope.dart';
import 'package:mayabela/services/enrollment_service.dart';
import 'package:mayabela/services/ethiopian_holiday_catalog.dart';
import 'package:mayabela/services/driver_registry_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/services/messaging_access_service.dart';
import 'package:mayabela/services/parent_messaging_policy.dart';
import 'package:mayabela/services/transport_service.dart';
import 'package:mayabela/services/persistence/daily_activity_persistence_service.dart';
import 'package:mayabela/services/persistence/grade_persistence_service.dart';
import 'package:mayabela/services/persistence/homework_persistence_service.dart';
import 'package:mayabela/services/persistence/learning_materials_persistence_service.dart';
import 'package:mayabela/services/persistence/message_persistence_service.dart';
import 'package:mayabela/services/persistence/school_content_persistence_service.dart';
import 'package:mayabela/services/persistence/cloud_app_store.dart';
import 'package:mayabela/models/grade_workflow.dart';
import 'package:mayabela/models/markbook.dart';
import 'package:mayabela/services/markbook_service.dart';
import 'package:mayabela/services/grade_audit_service.dart';
import 'package:mayabela/services/grade_workflow_service.dart';
import 'package:mayabela/services/notification_audience.dart';
import 'package:mayabela/services/notification_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/school_auth_cloud_service.dart';
import 'package:mayabela/services/school_content_sync_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/rbac/module_access.dart';
import 'package:mayabela/models/leave_request.dart';
import 'package:mayabela/services/leave_request_service.dart';
import 'package:mayabela/services/teacher_access_service.dart';
import 'package:mayabela/utils/phone_utils.dart';
import 'package:mayabela/utils/student_id_utils.dart';

/// Mock data layer — replace method bodies with API calls when backend is ready.
class SchoolDataService {
  SchoolDataService._() {
    _applyDemoGradeAttachments();
  }
  static final instance = SchoolDataService._();

  int _nextAnnouncementId = 4;
  int _nextHomeworkId = 3;
  bool _homeworkApplyPrimed = false;
  final Set<String> _notifiedHomeworkIds = {};
  int _nextGalleryId = 3;
  int _nextLearningMaterialId = 1;
  int _nextActivityId = 2;
  bool _dailyActivityApplyPrimed = false;
  final Set<String> _notifiedDailyActivityKeys = {};
  final Set<String> _busArrivalNotified = {};
  final Map<String, StudentConductRating> _studentConduct = {};

  final List<Conversation> _conversations = [
    Conversation(
      id: '1',
      name: 'Mr. Bekele',
      role: 'Parent',
      parentParticipantName: 'Mr. Bekele',
      staffParticipantId: StaffMemberOption.teacherKey('TCH-1001'),
      staffSubjectName: 'Homeroom',
      linkedStudentIds: const ['STU-1001'],
      parentParticipantUsernames: const ['parent'],
      unread: 2,
      messages: [
        ChatMessage(
          text: 'Good morning, is Sara coming to school today?',
          senderRole: AuthService.roleParent,
          senderDisplayName: 'Mr. Bekele',
          senderUsername: 'parent',
          time: DateTime.now().subtract(const Duration(hours: 3)),
          seenAt: DateTime.now().subtract(
            const Duration(hours: 2, minutes: 50),
          ),
        ),
        ChatMessage(
          text: 'Yes, she will be on time.',
          senderRole: AuthService.roleTeacher,
          senderStaffId: StaffMemberOption.teacherKey('TCH-1001'),
          senderDisplayName: 'Miss Belen',
          time: DateTime.now().subtract(const Duration(hours: 2, minutes: 45)),
        ),
        ChatMessage(
          text: 'Thank you! Also, can you share today\'s homework?',
          senderRole: AuthService.roleParent,
          senderDisplayName: 'Mr. Bekele',
          senderUsername: 'parent',
          time: DateTime.now().subtract(const Duration(minutes: 30)),
        ),
      ],
    ),
    Conversation(
      id: '2',
      name: 'Miss Belen',
      role: 'Teacher',
      staffParticipantId: StaffMemberOption.teacherKey('TCH-1001'),
      counterpartyStaffId: StaffMemberOption.adminKey('ADM-1001'),
      unread: 0,
      messages: [
        ChatMessage(
          text: 'Staff meeting tomorrow at 2 PM.',
          senderRole: AuthService.roleAdmin,
          senderStaffId: StaffMemberOption.adminKey('ADM-1001'),
          senderDisplayName: 'School Admin',
          time: DateTime.now().subtract(const Duration(days: 1)),
          seenAt: DateTime.now().subtract(const Duration(hours: 22)),
        ),
        ChatMessage(
          text: 'Noted, I will attend.',
          senderRole: AuthService.roleTeacher,
          senderStaffId: StaffMemberOption.teacherKey('TCH-1001'),
          senderDisplayName: 'Miss Belen',
          time: DateTime.now().subtract(const Duration(hours: 20)),
        ),
      ],
    ),
    Conversation(
      id: '3',
      name: 'Miss Hana',
      role: 'Teacher',
      staffParticipantId: StaffMemberOption.teacherKey('TCH-1002'),
      counterpartyStaffId: StaffMemberOption.adminKey('ADM-1001'),
      unread: 1,
      messages: [
        ChatMessage(
          text: 'Can we coordinate the Grade 4 field trip?',
          senderRole: AuthService.roleTeacher,
          senderStaffId: StaffMemberOption.teacherKey('TCH-1002'),
          senderDisplayName: 'Miss Hana',
          time: DateTime.now().subtract(const Duration(hours: 5)),
        ),
      ],
    ),
    Conversation(
      id: '4',
      name: 'Transport Team',
      role: 'Driver',
      staffParticipantId: StaffMemberOption.driverKey('DRV-1001'),
      counterpartyStaffId: StaffMemberOption.adminKey('ADM-1001'),
      unread: 0,
      messages: [
        ChatMessage(
          text: 'Route Bole starts 15 minutes earlier tomorrow.',
          senderRole: AuthService.roleAdmin,
          senderStaffId: StaffMemberOption.adminKey('ADM-1001'),
          senderDisplayName: 'School Admin',
          time: DateTime.now().subtract(const Duration(hours: 8)),
          seenAt: DateTime.now().subtract(const Duration(hours: 7)),
        ),
      ],
    ),
  ];

  final Map<String, List<StudentRef>> _classRosters = kDebugMode
      ? {
          'Grade 4A': [
            StudentRef(
              id: 'sara-bekele',
              registryStudentId: 'STU-1001',
              name: 'Sara Bekele',
              grade: '4A',
              parentName: 'Mr. Bekele',
            ),
            StudentRef(
              id: 'daniel-tesfaye',
              registryStudentId: 'STU-1003',
              name: 'Daniel Tesfaye',
              grade: '4A',
              parentName: 'Mrs. Tesfaye',
            ),
            StudentRef(
              id: 'hanna-girma',
              registryStudentId: 'STU-1004',
              name: 'Hanna Girma',
              grade: '4A',
              parentName: 'Mr. Girma',
            ),
            StudentRef(
              id: 'yonas-mekonnen',
              name: 'Yonas Mekonnen',
              grade: '4A',
              parentName: 'Mrs. Mekonnen',
            ),
          ],
          'Grade 5B': [
            StudentRef(
              id: 'liya-solomon',
              name: 'Liya Solomon',
              grade: '5B',
              parentName: 'Mr. Solomon',
            ),
            StudentRef(
              id: 'abel-haile',
              name: 'Abel Haile',
              grade: '5B',
              parentName: 'Mrs. Haile',
            ),
            StudentRef(
              id: 'marta-kebede',
              name: 'Marta Kebede',
              grade: '5B',
              parentName: 'Mr. Kebede',
            ),
          ],
        }
      : {};

  final Map<String, String> _homeroomTeacherIds = kDebugMode
      ? {'Grade 4A': 'TCH-1001', 'Grade 5B': 'TCH-1004'}
      : {};

  final Map<String, String> _homeroomTeacherNames = kDebugMode
      ? {'Grade 4A': 'Miss Belen', 'Grade 5B': 'Mr. Tadesse'}
      : {};

  final Map<String, String> _classSchedules = {
    'Grade 4A': 'Mon–Fri, 8:00 AM – 3:00 PM',
    'Grade 5B': 'Mon–Fri, 8:00 AM – 3:00 PM',
  };

  final Map<String, String> _classRooms = {
    'Grade 4A': 'Room 12',
    'Grade 5B': 'Room 15',
  };

  /// teacherId → list of (className, role, optional subject)
  final List<Map<String, dynamic>> _teacherAssignments = kDebugMode
      ? [
          {
            'teacherId': 'TCH-1001',
            'className': 'Grade 4A',
            'role': ClassTeacherRole.homeroom,
          },
          {
            'teacherId': 'TCH-1001',
            'className': 'Grade 5B',
            'role': ClassTeacherRole.subject,
            'subject': 'Mathematics',
          },
          {
            'teacherId': 'TCH-1002',
            'className': 'Grade 4A',
            'role': ClassTeacherRole.subject,
            'subject': 'English',
          },
          {
            'teacherId': 'TCH-1003',
            'className': 'Grade 4A',
            'role': ClassTeacherRole.subject,
            'subject': 'Science',
          },
          {
            'teacherId': 'TCH-1004',
            'className': 'Grade 5B',
            'role': ClassTeacherRole.homeroom,
          },
          {
            'teacherId': 'TCH-1004',
            'className': 'Grade 5B',
            'role': ClassTeacherRole.subject,
            'subject': 'Amharic',
          },
        ]
      : [];

  final Map<String, List<ClassSubjectTeacher>> _classSubjectTeachers =
      kDebugMode
      ? {
          'Grade 4A': [
            ClassSubjectTeacher(
              subject: 'Mathematics',
              teacherId: 'TCH-1001',
              teacherName: 'Miss Belen',
            ),
            ClassSubjectTeacher(
              subject: 'English',
              teacherId: 'TCH-1002',
              teacherName: 'Mr. Samuel',
            ),
            ClassSubjectTeacher(
              subject: 'Science',
              teacherId: 'TCH-1003',
              teacherName: 'Miss Hana',
            ),
            ClassSubjectTeacher(
              subject: 'Amharic',
              teacherId: 'TCH-1004',
              teacherName: 'Mr. Tadesse',
            ),
          ],
          'Grade 5B': [
            ClassSubjectTeacher(
              subject: 'Mathematics',
              teacherId: 'TCH-1001',
              teacherName: 'Miss Belen',
            ),
            ClassSubjectTeacher(
              subject: 'English',
              teacherId: 'TCH-1002',
              teacherName: 'Mr. Samuel',
            ),
            ClassSubjectTeacher(
              subject: 'Science',
              teacherId: 'TCH-1003',
              teacherName: 'Miss Hana',
            ),
            ClassSubjectTeacher(
              subject: 'Amharic',
              teacherId: 'TCH-1004',
              teacherName: 'Mr. Tadesse',
            ),
          ],
          'Kindergarten A': [
            ClassSubjectTeacher(
              subject: 'KG - Play & Learning',
              teacherId: 'TCH-1001',
              teacherName: 'Miss Belen',
            ),
            ClassSubjectTeacher(
              subject: 'KG - Early Literacy',
              teacherId: 'TCH-1001',
              teacherName: 'Miss Belen',
            ),
            ClassSubjectTeacher(
              subject: 'KG - Early Numeracy',
              teacherId: 'TCH-1001',
              teacherName: 'Miss Belen',
            ),
            ClassSubjectTeacher(
              subject: 'KG - Social Skills',
              teacherId: 'TCH-1001',
              teacherName: 'Miss Belen',
            ),
          ],
        }
      : {};

  final List<HomeworkItem> _homework = [
    HomeworkItem(
      id: 'hw-1',
      className: 'Grade 4A',
      subject: 'Mathematics',
      description: 'Complete pages 68–69 (fractions practice)',
      teacherName: 'Miss Belen',
      teacherId: 'TCH-1001',
      schoolId: 'TB-001',
      postedAt: DateTime.now().subtract(const Duration(hours: 5)),
    ),
    HomeworkItem(
      id: 'hw-2',
      className: 'Grade 4A',
      subject: 'Science',
      description: 'Read Chapter 4 and answer review questions 1–5',
      teacherName: 'Miss Hana',
      teacherId: 'TCH-1003',
      schoolId: 'TB-001',
      postedAt: DateTime.now().subtract(const Duration(hours: 2)),
    ),
  ];

  final List<LearningMaterialItem> _learningMaterials = [
    LearningMaterialItem(
      id: 'lm-sample-free-4a',
      className: 'Grade 4A',
      subject: 'English',
      bookName: 'Sample Free Reader',
      materialName: 'Unit 1 — Open for everyone (test)',
      filePath: 'asset:assets/branding/maya_brand.png',
      teacherId: 'TCH-1001',
      teacherName: 'Miss Belen',
      postedAt: DateTime.now().subtract(const Duration(days: 2)),
      isFree: true,
    ),
    LearningMaterialItem(
      id: 'lm-sample-paid-4a',
      className: 'Grade 4A',
      subject: 'Mathematics',
      bookName: 'Sample Paid Workbook',
      materialName: 'Fractions pack — locked until paid (test)',
      filePath: 'asset:assets/branding/maya_brand.png',
      teacherId: 'TCH-1001',
      teacherName: 'Miss Belen',
      postedAt: DateTime.now().subtract(const Duration(days: 1)),
      isFree: false,
      price: 150,
    ),
    LearningMaterialItem(
      id: 'lm-sample-paid-4a-sci',
      className: 'Grade 4A',
      subject: 'Science',
      bookName: 'Sample Paid Science Notes',
      materialName: 'Chapter 3 lab guide — locked (test)',
      filePath: 'asset:assets/branding/maya_brand.png',
      teacherId: 'TCH-1003',
      teacherName: 'Miss Hana',
      postedAt: DateTime.now().subtract(const Duration(hours: 20)),
      isFree: false,
      price: 200,
    ),
    LearningMaterialItem(
      id: 'lm-sample-free-2c',
      className: 'Grade 2C',
      subject: 'English',
      bookName: 'Sample Free Alphabet Book',
      materialName: 'Letters A–Z — open for everyone (test)',
      filePath: 'asset:assets/branding/maya_brand.png',
      teacherId: 'TCH-1002',
      teacherName: 'Mr. Samuel',
      postedAt: DateTime.now().subtract(const Duration(days: 3)),
      isFree: true,
    ),
    LearningMaterialItem(
      id: 'lm-sample-paid-2c',
      className: 'Grade 2C',
      subject: 'Science',
      bookName: 'Sample Paid Nature Book',
      materialName: 'Animals around us — locked until paid (test)',
      filePath: 'asset:assets/branding/maya_brand.png',
      teacherId: 'TCH-1002',
      teacherName: 'Mr. Samuel',
      postedAt: DateTime.now().subtract(const Duration(hours: 12)),
      isFree: false,
      price: 120,
    ),
  ];

  /// Inserts missing sample books (safe to call after local/cloud load).
  void ensureSampleLearningMaterials({bool persist = true}) {
    if (DemoContent.isRealSchool(AuthService.activeSchoolId)) return;
    final existing = _learningMaterials.map((e) => e.id).toSet();
    final seeds = <LearningMaterialItem>[
      LearningMaterialItem(
        id: 'lm-sample-free-4a',
        className: 'Grade 4A',
        subject: 'English',
        bookName: 'Sample Free Reader',
        materialName: 'Unit 1 — Open for everyone (test)',
        filePath: 'asset:assets/branding/maya_brand.png',
        teacherId: 'TCH-1001',
        teacherName: 'Miss Belen',
        postedAt: DateTime.now().subtract(const Duration(days: 2)),
        isFree: true,
      ),
      LearningMaterialItem(
        id: 'lm-sample-paid-4a',
        className: 'Grade 4A',
        subject: 'Mathematics',
        bookName: 'Sample Paid Workbook',
        materialName: 'Fractions pack — locked until paid (test)',
        filePath: 'asset:assets/branding/maya_brand.png',
        teacherId: 'TCH-1001',
        teacherName: 'Miss Belen',
        postedAt: DateTime.now().subtract(const Duration(days: 1)),
        isFree: false,
        price: 150,
      ),
      LearningMaterialItem(
        id: 'lm-sample-paid-4a-sci',
        className: 'Grade 4A',
        subject: 'Science',
        bookName: 'Sample Paid Science Notes',
        materialName: 'Chapter 3 lab guide — locked (test)',
        filePath: 'asset:assets/branding/maya_brand.png',
        teacherId: 'TCH-1003',
        teacherName: 'Miss Hana',
        postedAt: DateTime.now().subtract(const Duration(hours: 20)),
        isFree: false,
        price: 200,
      ),
      LearningMaterialItem(
        id: 'lm-sample-free-2c',
        className: 'Grade 2C',
        subject: 'English',
        bookName: 'Sample Free Alphabet Book',
        materialName: 'Letters A–Z — open for everyone (test)',
        filePath: 'asset:assets/branding/maya_brand.png',
        teacherId: 'TCH-1002',
        teacherName: 'Mr. Samuel',
        postedAt: DateTime.now().subtract(const Duration(days: 3)),
        isFree: true,
      ),
      LearningMaterialItem(
        id: 'lm-sample-paid-2c',
        className: 'Grade 2C',
        subject: 'Science',
        bookName: 'Sample Paid Nature Book',
        materialName: 'Animals around us — locked until paid (test)',
        filePath: 'asset:assets/branding/maya_brand.png',
        teacherId: 'TCH-1002',
        teacherName: 'Mr. Samuel',
        postedAt: DateTime.now().subtract(const Duration(hours: 12)),
        isFree: false,
        price: 120,
      ),
    ];
    var added = false;
    for (final seed in seeds) {
      if (existing.contains(seed.id)) continue;
      _learningMaterials.add(seed);
      added = true;
    }
    if (added && persist) {
      _persistLearningMaterials();
    }
  }

  final List<GalleryPost> _galleryPosts = [
    GalleryPost(
      id: 'gal-1',
      className: 'Grade 4A',
      type: GalleryPostType.photo,
      title: 'Science Fair Prep',
      caption: 'Grade 4A students preparing their volcano models.',
      authorName: 'Miss Belen',
      postedAt: DateTime.now().subtract(const Duration(days: 1)),
      mediaLabel: 'class_photo_1.jpg',
      mediaPath: 'asset:assets/branding/maya_brand.png',
    ),
    GalleryPost(
      id: 'gal-2',
      className: 'Grade 4A',
      type: GalleryPostType.note,
      title: 'Weekly Reminder',
      caption: 'Please send sports uniforms on Thursday for PE class.',
      authorName: 'Miss Belen',
      postedAt: DateTime.now().subtract(const Duration(hours: 8)),
    ),
  ];

  final List<DailyActivityReport> _dailyActivities = [
    DailyActivityReport(
      id: 'act-1',
      studentId: 'STU-1001',
      studentName: 'Sara Bekele',
      className: 'Grade 4A',
      date: DateTime.now(),
      selectedOptionIds: ['great_day', 'did_well_test'],
      teacherComment: 'Sara participated actively in group work today.',
      teacherName: 'Miss Belen',
    ),
  ];

  final List<AttendanceSession> _attendanceSessions = [
    AttendanceSession(
      className: 'Grade 4A',
      date: DateTime.now().subtract(const Duration(days: 1)),
      conductedBy: 'Miss Belen',
      entries: [
        StudentAttendanceEntry(
          studentName: 'Sara Bekele',
          status: AttendanceStatus.present,
          taken: true,
        ),
        StudentAttendanceEntry(
          studentName: 'Daniel Tesfaye',
          status: AttendanceStatus.present,
          taken: true,
        ),
        StudentAttendanceEntry(
          studentName: 'Hanna Girma',
          status: AttendanceStatus.late,
          taken: true,
        ),
      ],
    ),
    AttendanceSession(
      className: 'Grade 4A',
      date: DateTime.now(),
      conductedBy: 'Miss Belen',
      entries: [
        StudentAttendanceEntry(
          studentName: 'Sara Bekele',
          status: AttendanceStatus.present,
          taken: true,
        ),
        StudentAttendanceEntry(
          studentName: 'Daniel Tesfaye',
          status: AttendanceStatus.absent,
          taken: true,
        ),
        StudentAttendanceEntry(
          studentName: 'Hanna Girma',
          status: AttendanceStatus.late,
          taken: true,
        ),
      ],
    ),
    AttendanceSession(
      className: 'Grade 5B',
      date: DateTime.now(),
      conductedBy: 'Mr. Samuel',
      entries: [
        StudentAttendanceEntry(
          studentName: 'Liya Solomon',
          status: AttendanceStatus.absent,
          taken: true,
        ),
      ],
    ),
    AttendanceSession(
      className: 'Grade 2C',
      date: DateTime.now(),
      conductedBy: 'Mr. Samuel',
      entries: [
        StudentAttendanceEntry(
          studentName: 'Kidus Bekele',
          status: AttendanceStatus.late,
          taken: true,
        ),
      ],
    ),
  ];

  final List<ChildProfile> _children = [
    ChildProfile(
      studentId: 'STU-1001',
      name: 'Sara Bekele',
      grade: 'Grade 4',
      className: 'Grade 4A',
      section: 'A',
      teacher: 'Miss Belen',
      attendanceRate: 0.99,
    ),
    ChildProfile(
      studentId: 'STU-1002',
      name: 'Kidus Bekele',
      grade: 'Grade 2',
      className: 'Grade 2C',
      section: 'C',
      teacher: 'Mr. Samuel',
      attendanceRate: 0.88,
    ),
  ];

  final List<Announcement> _announcements = [
    Announcement(
      id: '1',
      title: 'Parent-Teacher Meeting',
      body:
          'Our quarterly parent-teacher meeting is scheduled for Friday at 3 PM in the main hall. All parents are encouraged to attend.',
      author: 'School Admin',
      date: DateTime.now().subtract(const Duration(days: 1)),
      audienceKeys: [AnnouncementAudiences.all],
      isPinned: true,
      priority: AnnouncementPriority.important,
    ),
    Announcement(
      id: '2',
      title: 'Grade 4 Field Trip',
      body:
          'Grade 4 students will visit the Science Museum next Wednesday. Please send permission slips by Monday.',
      author: 'Miss Belen',
      date: DateTime.now().subtract(const Duration(days: 3)),
      audienceKeys: [AnnouncementAudiences.parents],
      priority: AnnouncementPriority.normal,
    ),
    Announcement(
      id: '3',
      title: 'Staff Development Day',
      body:
          'School will be closed this Saturday for staff training. Regular classes resume Monday.',
      author: 'School Admin',
      date: DateTime.now().subtract(const Duration(days: 5)),
      audienceKeys: [
        AnnouncementAudiences.teachers,
        AnnouncementAudiences.transport,
        AnnouncementAudiences.admin,
      ],
      priority: AnnouncementPriority.urgent,
    ),
  ];

  final List<StudentGradeReport> _gradeReports = [
    _grade('Sara Bekele', 'Grade 4A', [
      ('Mathematics', 88),
      ('English', 92),
      ('Science', 85),
      ('Amharic', 90),
    ], studentId: 'STU-1001'),
    _grade('Daniel Tesfaye', 'Grade 4A', [
      ('Mathematics', 76),
      ('English', 80),
      ('Science', 74),
      ('Amharic', 88),
    ], studentId: 'STU-1003'),
    _grade('Hanna Girma', 'Grade 4A', [
      ('Mathematics', 95),
      ('English', 93),
      ('Science', 97),
      ('Amharic', 91),
    ], studentId: 'STU-1004'),
    _grade('Yonas Mekonnen', 'Grade 4A', [
      ('Mathematics', 91),
      ('English', 89),
      ('Science', 90),
      ('Amharic', 88),
    ]),
    _grade('Mimi Assefa', 'Grade 4A', [
      ('Mathematics', 84),
      ('English', 86),
      ('Science', 82),
      ('Amharic', 85),
    ]),
    _grade('Abel Tadesse', 'Grade 4A', [
      ('Mathematics', 42),
      ('English', 38),
      ('Science', 45),
      ('Amharic', 48),
    ]),
    _grade('Selam Worku', 'Grade 4A', [
      ('Mathematics', 35),
      ('English', 40),
      ('Science', 32),
      ('Amharic', 44),
    ]),
    _grade('Bereket Haile', 'Grade 4A', [
      ('Mathematics', 78),
      ('English', 81),
      ('Science', 79),
      ('Amharic', 77),
    ]),
    _grade('Rahel Desta', 'Grade 4A', [
      ('Mathematics', 88),
      ('English', 90),
      ('Science', 87),
      ('Amharic', 89),
    ]),
    _grade('Samuel Fikadu', 'Grade 4A', [
      ('Mathematics', 72),
      ('English', 68),
      ('Science', 70),
      ('Amharic', 74),
    ]),
    _grade('Eden Mulatu', 'Grade 4A', [
      ('Mathematics', 93),
      ('English', 91),
      ('Science', 94),
      ('Amharic', 92),
    ]),
    _grade('Liya Kebede', 'Kindergarten A', [
      ('KG - Play & Learning', 90),
      ('KG - Early Literacy', 88),
      ('KG - Early Numeracy', 92),
      ('KG - Social Skills', 91),
    ], studentId: 'STU-KG01'),
    _grade('Natnael Alemu', 'Grade 4A', [
      ('Mathematics', 86),
      ('English', 84),
      ('Science', 88),
      ('Amharic', 83),
    ]),
    _grade('Feven Getachew', 'Grade 4B', [
      ('Mathematics', 96),
      ('English', 94),
      ('Science', 95),
      ('Amharic', 93),
    ]),
    _grade('Dawit Kebede', 'Grade 4B', [
      ('Mathematics', 90),
      ('English', 88),
      ('Science', 91),
      ('Amharic', 87),
    ]),
    _grade('Helen Berhanu', 'Grade 4B', [
      ('Mathematics', 87),
      ('English', 85),
      ('Science', 86),
      ('Amharic', 84),
    ]),
    _grade('Kaleb Solomon', 'Grade 4B', [
      ('Mathematics', 48),
      ('English', 42),
      ('Science', 46),
      ('Amharic', 39),
    ]),
    _grade('Tigist Araya', 'Grade 4B', [
      ('Mathematics', 82),
      ('English', 80),
      ('Science', 79),
      ('Amharic', 81),
    ]),
    _grade('Kidus Bekele', 'Grade 2C', [
      ('Mathematics', 78),
      ('English', 82),
      ('Art', 95),
    ], studentId: 'STU-1002'),
    _grade('Liya Solomon', 'Grade 5B', [
      ('Mathematics', 91),
      ('English', 87),
      ('Science', 89),
    ], studentId: 'STU-1005'),
    _grade('Nahom Tesfaye', 'Grade 5B', [
      ('Mathematics', 94),
      ('English', 92),
      ('Science', 93),
    ]),
    _grade('Bethel Girma', 'Grade 5B', [
      ('Mathematics', 88),
      ('English', 86),
      ('Science', 90),
    ]),
    _grade('Elias Hailu', 'Grade 5B', [
      ('Mathematics', 36),
      ('English', 41),
      ('Science', 38),
    ]),
    _grade('Meron Asfaw', 'Grade 5B', [
      ('Mathematics', 85),
      ('English', 83),
      ('Science', 84),
    ]),
    _grade('Fitsum Demeke', 'Grade 5B', [
      ('Mathematics', 79),
      ('English', 77),
      ('Science', 81),
    ]),
  ];

  static StudentGradeReport _grade(
    String studentName,
    String className,
    List<(String, double)> scores, {
    String? studentId,
  }) {
    final resolvedId =
        studentId ??
        StudentRegistryService.instance.lookupByName(studentName)?.studentId;
    return StudentGradeReport(
      studentName: studentName,
      studentId: resolvedId,
      className: className,
      term: 'Term 1',
      subjects: [
        for (final (subject, score) in scores)
          SubjectGrade(subject: subject, score: score, maxScore: 100),
      ],
    );
  }

  void _applyDemoGradeAttachments() {
    try {
      final sara = _gradeReports.firstWhere(
        (r) => r.studentName == 'Sara Bekele' && r.className == 'Grade 4A',
      );
      for (final subject in sara.subjects) {
        switch (subject.subject) {
          case 'Mathematics':
            subject.markPhotoPaths.add('asset:assets/branding/maya_brand.png');
            subject.comment ??=
                'Mid-term test marked sheet — see attachment below.';
            subject.enteredByTeacherId ??= 'TCH-1001';
            subject.subjectId ??= 'SUB-MATH';
          case 'English':
            subject.markPhotoPaths.add('asset:assets/branding/maya_brand.png');
            subject.enteredByTeacherId ??= 'TCH-1002';
            subject.subjectId ??= 'SUB-ENG';
          case 'Science':
            subject.comment ??= 'Lab report returned with teacher notes.';
            subject.enteredByTeacherId ??= 'TCH-1003';
            subject.subjectId ??= 'SUB-SCI';
            subject.teachingSlotId ??= 'STA-1002';
          default:
            break;
        }
      }
    } catch (_) {}
  }

  List<Conversation> getConversations() => List.unmodifiable(
    _conversations.where(
      (conversation) => !_hideSampleConversation(conversation),
    ),
  );

  void applyPersistedConversations(List<Conversation> persisted) {
    for (final cloud in persisted) {
      mergeConversationFromCloud(cloud);
    }
  }

  /// Merge a single conversation from the school cloud (real-time sync).
  void mergeConversationFromCloud(Conversation cloud) {
    final index = _conversations.indexWhere((c) => c.id == cloud.id);
    if (index < 0) {
      _conversations.add(cloud);
      unawaited(
        MessagePersistenceService.instance.saveFromService(pushCloud: false),
      );
      return;
    }

    final local = _conversations[index];
    final seen = <String>{
      for (final message in local.messages) _messageMergeKey(message),
    };
    var added = false;
    for (final message in cloud.messages) {
      if (seen.add(_messageMergeKey(message))) {
        local.messages.add(message);
        added = true;
      }
    }
    if (added) {
      local.messages.sort((a, b) => a.time.compareTo(b.time));
    }
    final beforeUsers = local.parentParticipantUsernames.length;
    final beforeStudents = local.linkedStudentIds.length;
    _mergeConversationParticipants(
      local,
      studentIds: cloud.linkedStudentIds,
      parentUsernames: cloud.parentParticipantUsernames,
      staffParticipantId: cloud.staffParticipantId,
      counterpartyStaffId: cloud.counterpartyStaffId,
      staffSubjectName: cloud.staffSubjectName,
    );
    if (added ||
        local.parentParticipantUsernames.length != beforeUsers ||
        local.linkedStudentIds.length != beforeStudents) {
      unawaited(
        MessagePersistenceService.instance.saveFromService(pushCloud: false),
      );
    }
  }

  String _messageMergeKey(ChatMessage message) {
    final username = message.senderUsername?.trim().toLowerCase() ?? '';
    final staff = message.senderStaffId?.trim().toLowerCase() ?? '';
    return '${message.time.millisecondsSinceEpoch}|${message.senderRole}|$username|$staff|${message.text}';
  }

  String? lastConversationPersistError;

  void _persistConversation(String conversationId) {
    final conversation = getConversation(conversationId);
    if (conversation == null) return;
    // Local only. ChatScreen / compose immediately persist to the school
    // cloud; a second unawaited cloud push races JWT refresh and can drop
    // a working teacher session (parent messages still visible, Send fails).
    unawaited(
      MessagePersistenceService.instance.saveFromService(pushCloud: false),
    );
  }

  Future<bool> persistConversationToCloud(String conversationId) async {
    AuthService.alignTeacherSessionWithRegistry();
    lastConversationPersistError = null;
    final open = getConversation(conversationId);
    if (open == null) {
      lastConversationPersistError = 'missing thread';
      return false;
    }
    _stampDirectParentThread(open);
    final conversation = _linkedParentTeacherThreadToPersist(open);
    _stampDirectParentThread(conversation);
    // Write with the current JWT first. Refreshing before Send can drop
    // school claims while parent messages are still visible.
    final schoolId =
        SchoolAuthCloudService.jwtSchoolId() ??
        SchoolAuthCloudService.resolvedSchoolId();
    Future<void> write() => MessagePersistenceService.instance.saveConversation(
      conversation,
      requireCloud: true,
      schoolId: schoolId,
    );
    try {
      await write();
      return true;
    } catch (e) {
      lastConversationPersistError = conversationPersistErrorText(e);
      if (kDebugMode) {
        debugPrint('persistConversationToCloud: $e');
      }
      try {
        await SchoolAuthCloudService.instance.ensureValidSchoolJwt(
          forceRefresh: true,
        );
        await write();
        lastConversationPersistError = null;
        return true;
      } catch (e2) {
        lastConversationPersistError = conversationPersistErrorText(e2);
        if (kDebugMode) {
          debugPrint('persistConversationToCloud retry: $e2');
        }
        unawaited(
          MessagePersistenceService.instance.saveConversation(
            conversation,
            schoolId: schoolId,
          ),
        );
        return false;
      }
    }
  }

  @visibleForTesting
  void resetActivityNotifyStateForTests() {
    _homeworkApplyPrimed = false;
    _dailyActivityApplyPrimed = false;
    _notifiedHomeworkIds.clear();
    _notifiedDailyActivityKeys.clear();
  }

  @visibleForTesting
  static String conversationPersistErrorText(Object e) {
    final s = '$e'.toLowerCase();
    if (s.contains('without schoolid') || s.contains('school id')) {
      return 'Could not save the message: school id is missing. Sign out and sign in again.';
    }
    if (s.contains('write_denied') || s.contains('not allowed')) {
      return 'Could not save the message: the school cloud blocked the write. Sign out and sign in again.';
    }
    if (s.contains('jwt') ||
        s.contains('session expired') ||
        s.contains('sign in')) {
      return 'Could not save the message: stay signed in and send again.';
    }
    if (s.contains('timeout')) {
      return 'Could not save the message: the school cloud timed out. Send again.';
    }
    return 'Could not save the message to the school cloud. Stay signed in and send again.';
  }

  void _persistSchoolContent() {
    // Best-effort: SharedPreferences / cloud push must not fail the caller
    // (calendar seed, UI, or a later unit test after this future completes).
    unawaited(_saveSchoolContentBestEffort());
  }

  Future<void> _saveSchoolContentBestEffort() async {
    try {
      await SchoolContentPersistenceService.instance.saveFromService();
    } catch (_) {}
  }

  void _persistAttendance([AttendanceSession? session]) {
    unawaited(_saveAttendanceBestEffort(session));
  }

  Future<void> _saveAttendanceBestEffort(AttendanceSession? session) async {
    try {
      await SchoolContentPersistenceService.instance.saveAttendanceFromService(
        session: session,
      );
    } catch (_) {}
  }

  void _persistGallery() {
    unawaited(_saveGalleryBestEffort());
  }

  Future<void> _saveGalleryBestEffort() async {
    try {
      await SchoolContentPersistenceService.instance.saveGalleryFromService();
    } catch (_) {}
  }

  bool _hideSampleConversation(Conversation conversation) {
    if (!DemoContent.isRealSchool(AuthService.activeSchoolId)) return false;
    return DemoContent.isSampleConversation(
      id: conversation.id,
      name: conversation.name,
    );
  }

  List<Conversation> getConversationsForRole(String? roleKey) {
    final list = _conversations
        .where((c) => !_hideSampleConversation(c))
        .where((c) => MessagingAccessService.canView(c, roleKey))
        .where((c) => !_isWeakerDuplicateParentTeacherThread(c))
        .toList();
    list.sort((a, b) => b.lastActivityAt.compareTo(a.lastActivityAt));
    return List.unmodifiable(list);
  }

  int totalUnreadMessagesForRole(String? roleKey) {
    final staffId = roleKey == AuthService.roleAdmin
        ? StaffMemberOption.viewerAdminStaffId(roleKey)
        : StaffMemberOption.viewerStaffId(roleKey);
    return getConversationsForRole(roleKey)
        .map((c) => c.unreadForViewer(roleKey, viewerStaffId: staffId))
        .fold(0, (sum, count) => sum + count);
  }

  String sendAdminBroadcast({
    required String body,
    required List<String> audienceKeys,
    String? subject,
  }) {
    final keys = audienceKeys
        .map(AnnouncementAudiences.normalizeLegacy)
        .toSet()
        .toList();
    if (keys.isEmpty || body.trim().isEmpty) return '';

    final senderRole =
        AuthService.currentUser?.roleKey ?? AuthService.roleAdmin;
    final senderName = AuthService.displayNameForRole(senderRole);
    final label = _broadcastLabelForKeys(keys);
    final id = 'broadcast-${DateTime.now().millisecondsSinceEpoch}';

    _conversations.insert(
      0,
      Conversation(
        id: id,
        name: label,
        role: 'Broadcast',
        isBroadcast: true,
        broadcastAudienceKeys: keys,
        unread: 0,
        messages: [
          ChatMessage(
            text: body.trim(),
            subject: subject?.trim().isEmpty == true ? null : subject?.trim(),
            senderRole: senderRole,
            time: DateTime.now(),
          ),
        ],
      ),
    );

    _notifyByAudiences(
      audienceKeys: keys,
      title: subject?.trim().isNotEmpty == true
          ? subject!.trim()
          : 'New message from $senderName',
      body: body.trim(),
      type: NotificationType.message,
      fromRole: senderRole,
      fromName: senderName,
    );

    return id;
  }

  List<ParentRecipientOption> getParentRecipientsForActiveSchool() {
    return MessagingAccessService.parentsForSchool(AuthService.activeSchoolId);
  }

  List<StaffMemberOption> getStaffForActiveSchool() {
    final schoolId = AuthService.activeSchoolId;
    final staff = <StaffMemberOption>[];

    for (final teacher
        in TeacherRegistryService.instance
            .staffTeachersForSchool(schoolId)
            .where((t) => t.isActive)) {
      final option = StaffMemberOption.fromTeacher(teacher);
      if (option != null) staff.add(option);
    }
    for (final driver in DriverRegistryService.instance.driversForSchool(
      schoolId,
    )) {
      final option = StaffMemberOption.fromDriver(driver);
      if (option != null) staff.add(option);
    }
    for (final admin in AdminRegistryService.instance.getAllAdmins()) {
      if (schoolId != null &&
          admin.schoolId.trim().toUpperCase() !=
              schoolId.trim().toUpperCase()) {
        continue;
      }
      final option = StaffMemberOption.fromAdmin(admin);
      if (option != null) staff.add(option);
    }

    staff.sort((a, b) => a.displayName.compareTo(b.displayName));
    return staff;
  }

  List<GroupMemberEntry> getCommunityMembers(String conversationId) {
    final conversation = getConversation(conversationId);
    if (conversation == null || !conversation.isGroup) return [];

    final members = <GroupMemberEntry>[];
    final parentOptions = {
      for (final option in getParentRecipientsForActiveSchool())
        option.parentName: option,
    };

    for (final parentName in conversation.groupParentNames) {
      final option = parentOptions[parentName];
      members.add(
        GroupMemberEntry(
          key: parentName,
          displayName: option?.labeledName ?? '$parentName (Parent)',
          subtitle: option?.searchDetail ?? parentName,
          typeLabel: 'Parent',
          isParent: true,
        ),
      );
    }

    for (final staffId in conversation.groupStaffIds) {
      final staff = StaffMemberOption.resolve(staffId);
      if (staff == null) continue;
      members.add(
        GroupMemberEntry(
          key: staffId,
          displayName: staff.labeledName,
          subtitle: staff.subtitle,
          typeLabel: _staffTypeLabel(staff),
          isParent: false,
        ),
      );
    }

    return members;
  }

  String _staffTypeLabel(StaffMemberOption staff) => staff.roleLabel;

  bool removeCommunityMember(
    String conversationId, {
    required String key,
    required bool isParent,
  }) {
    final conversation = getConversation(conversationId);
    if (conversation == null || !conversation.isGroup) return false;

    if (!canManageCommunityGroup(conversationId)) return false;

    if (isParent) {
      conversation.groupParentNames.remove(key);
    } else {
      conversation.groupStaffIds.remove(key);
    }

    if (conversation.groupParentNames.isEmpty &&
        conversation.groupStaffIds.isEmpty) {
      _conversations.removeWhere((c) => c.id == conversationId);
      return true;
    }

    if (!conversation.usesCustomGroupName) {
      conversation.name = _groupConversationName(
        conversation.groupParentNames,
        conversation.groupStaffIds
            .map(StaffMemberOption.resolve)
            .whereType<StaffMemberOption>()
            .toList(),
      );
    }
    return true;
  }

  List<ParentRecipientOption> getAvailableParentsForCommunity(
    String conversationId,
  ) {
    final conversation = getConversation(conversationId);
    if (conversation == null || !conversation.isGroup) return [];
    final existing = conversation.groupParentNames.toSet();
    return _parentRecipientsForCommunityPicker()
        .where((option) => !existing.contains(option.parentName))
        .toList();
  }

  List<StaffMemberOption> getAvailableStaffForCommunity(String conversationId) {
    final conversation = getConversation(conversationId);
    if (conversation == null || !conversation.isGroup) return [];
    final existing = conversation.groupStaffIds.toSet();
    return _staffRecipientsForCommunityPicker()
        .where((member) => !existing.contains(member.id))
        .toList();
  }

  List<ParentRecipientOption> _parentRecipientsForCommunityPicker() {
    return MessagingAccessService.parentsForCurrentCompose();
  }

  List<StaffMemberOption> _staffRecipientsForCommunityPicker() {
    return MessagingAccessService.staffForCurrentCompose();
  }

  bool teacherIsCommunityStaffMember(String conversationId) {
    final conversation = getConversation(conversationId);
    if (conversation == null || !conversation.isGroup) return false;
    final teacherStaffId = StaffMemberOption.viewerStaffId(
      AuthService.roleTeacher,
    );
    if (teacherStaffId == null) return false;
    return conversation.groupStaffIds.any(
      (id) => id.trim().toUpperCase() == teacherStaffId.trim().toUpperCase(),
    );
  }

  bool canManageCommunityGroup(String conversationId) {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleAdmin) return true;
    if (role == AuthService.roleTeacher) {
      return teacherIsCommunityStaffMember(conversationId);
    }
    return false;
  }

  bool addCommunityMembers(
    String conversationId, {
    List<String> parentNames = const [],
    List<String> staffIds = const [],
  }) {
    final conversation = getConversation(conversationId);
    if (conversation == null || !conversation.isGroup) return false;

    final senderRole = AuthService.currentUser?.roleKey;
    if (senderRole == AuthService.roleTeacher) {
      if (!canManageCommunityGroup(conversationId)) return false;
      for (final name in parentNames) {
        if (!MessagingAccessService.canTeacherDirectToParent(name)) {
          return false;
        }
      }
      for (final id in staffIds) {
        if (!MessagingAccessService.canTeacherDirectToStaff(id)) {
          return false;
        }
      }
    }

    var added = false;
    for (final name in parentNames) {
      final trimmed = name.trim();
      if (trimmed.isEmpty || conversation.groupParentNames.contains(trimmed)) {
        continue;
      }
      conversation.groupParentNames.add(trimmed);
      final recipient = MessagingAccessService.findParentRecipient(
        trimmed,
        schoolId: AuthService.activeSchoolId,
      );
      if (recipient != null) {
        _mergeConversationParticipants(
          conversation,
          studentIds: recipient.studentIds,
          parentUsernames: MessagingAccessService.usernamesOf(recipient),
        );
      }
      added = true;
    }
    for (final id in staffIds) {
      final trimmed = id.trim();
      if (trimmed.isEmpty || conversation.groupStaffIds.contains(trimmed)) {
        continue;
      }
      conversation.groupStaffIds.add(trimmed);
      added = true;
    }
    if (!added) return false;

    conversation.groupParentNames.sort(
      (a, b) => a.toLowerCase().compareTo(b.toLowerCase()),
    );
    conversation.groupStaffIds.sort(
      (a, b) => a.toLowerCase().compareTo(b.toLowerCase()),
    );
    if (!conversation.usesCustomGroupName) {
      conversation.name = _groupConversationName(
        conversation.groupParentNames,
        conversation.groupStaffIds
            .map(StaffMemberOption.resolve)
            .whereType<StaffMemberOption>()
            .toList(),
      );
    }
    return true;
  }

  List<String> sendAdminGroupMessage({
    required List<String> parentNames,
    required List<String> staffIds,
    required String body,
    required String groupName,
    String? subject,
    String? photoPath,
    List<AnnouncementAttachment> attachments = const [],
  }) {
    final trimmedBody = body.trim();
    if (trimmedBody.isEmpty && attachments.isEmpty) return [];

    final parents =
        parentNames
            .map((n) => n.trim())
            .where((n) => n.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final staff =
        staffIds
            .map((id) => id.trim())
            .where((id) => id.isNotEmpty)
            .toSet()
            .toList()
          ..sort();

    final senderRole =
        AuthService.currentUser?.roleKey ?? AuthService.roleAdmin;
    if (senderRole == AuthService.roleAdmin) {
      final adminStaffId = StaffMemberOption.viewerAdminStaffId(
        AuthService.roleAdmin,
      );
      if (adminStaffId != null && !staff.contains(adminStaffId)) {
        staff.add(adminStaffId);
        staff.sort();
      }
    }
    if (senderRole == AuthService.roleTeacher) {
      final teacherStaffId = StaffMemberOption.viewerStaffId(
        AuthService.roleTeacher,
      );
      if (teacherStaffId != null && !staff.contains(teacherStaffId)) {
        staff.add(teacherStaffId);
        staff.sort();
      }
      for (final parentName in parents) {
        if (!MessagingAccessService.canTeacherDirectToParent(parentName)) {
          return [];
        }
      }
      for (final staffId in staff) {
        if (staffId == teacherStaffId) continue;
        if (!MessagingAccessService.canTeacherDirectToStaff(staffId)) {
          return [];
        }
      }
    }

    if (parents.isEmpty && staff.isEmpty) return [];

    final conversationId = openOrCreateGroupConversation(
      parentNames: parents,
      staffIds: staff,
      groupName: groupName.trim(),
      photoPath: photoPath,
    );
    final groupConversation = getConversation(conversationId);
    if (groupConversation != null) {
      for (final parentName in parents) {
        final recipient = MessagingAccessService.findParentRecipient(
          parentName,
          schoolId: AuthService.activeSchoolId,
        );
        if (recipient == null) continue;
        _mergeConversationParticipants(
          groupConversation,
          studentIds: recipient.studentIds,
          parentUsernames: MessagingAccessService.usernamesOf(recipient),
        );
      }
    }
    return _postAdminMessage(
      conversationId: conversationId,
      body: trimmedBody.isEmpty ? 'Voice message' : trimmedBody,
      subject: subject,
      attachments: attachments,
    );
  }

  List<String> sendAdminDirectMessage({
    required String body,
    String? subject,
    String? parentName,
    String? staffId,
    String? studentId,
    List<AnnouncementAttachment> attachments = const [],
  }) {
    final trimmedBody = body.trim();
    if (trimmedBody.isEmpty && attachments.isEmpty) return [];

    final trimmedParent = parentName?.trim();
    final trimmedStaff = staffId?.trim();
    final hasParent = trimmedParent != null && trimmedParent.isNotEmpty;
    final hasStaff = trimmedStaff != null && trimmedStaff.isNotEmpty;
    if (hasParent == hasStaff) return [];

    AuthService.alignTeacherSessionWithRegistry();
    final senderRole =
        AuthService.currentUser?.roleKey ?? AuthService.roleAdmin;
    if (senderRole == AuthService.roleStudent) return [];
    if (hasParent &&
        !MessagingAccessService.canTeacherDirectToParent(trimmedParent)) {
      return [];
    }
    if (hasStaff &&
        !MessagingAccessService.canTeacherDirectToStaff(trimmedStaff)) {
      return [];
    }

    final String conversationId;
    final parentParticipant =
        AuthService.currentUser?.roleKey == AuthService.roleParent
        ? AuthService.currentUser?.fullName
        : null;
    if (hasParent) {
      final recipient = MessagingAccessService.findParentRecipient(
        trimmedParent,
        schoolId: AuthService.activeSchoolId,
      );
      final senderStaffId = StaffMemberOption.viewerCompositeStaffId(
        senderRole,
      );
      final lookupStudentIds = _normalizeStudentIds([
        if (studentId != null) studentId,
        ...?recipient?.studentIds,
      ]);
      conversationId = openOrCreateConversation(
        contactName: trimmedParent,
        role: 'Parent',
        parentParticipantName: trimmedParent,
        staffParticipantId: senderStaffId,
        staffSubjectName: senderStaffId == null
            ? null
            : MessagingAccessService.staffSubjectLabelFor(
                staffParticipantId: senderStaffId,
                linkedStudentIds: lookupStudentIds,
              ),
        linkedStudentIds: lookupStudentIds,
        parentParticipantUsernames: [
          ...MessagingAccessService.usernamesOf(recipient),
          ...MessagingAccessService.parentLoginKeysForStudentIds(
            lookupStudentIds,
            parentName: trimmedParent,
          ),
        ],
      );
    } else {
      final member = StaffMemberOption.resolve(trimmedStaff!);
      if (member == null) return [];
      final threadIds = _staffToStaffThreadIds(
        senderRole: senderRole,
        recipient: member,
      );
      conversationId = openOrCreateConversation(
        contactName: threadIds.contactName,
        role: threadIds.role,
        staffParticipantId: threadIds.staffId,
        counterpartyStaffId: threadIds.peerId,
        parentParticipantName: parentParticipant,
      );
    }

    return _postAdminMessage(
      conversationId: conversationId,
      body: trimmedBody.isEmpty ? 'Voice message' : trimmedBody,
      subject: subject,
      attachments: attachments,
    );
  }

  List<String> _postAdminMessage({
    required String conversationId,
    required String body,
    String? subject,
    List<AnnouncementAttachment> attachments = const [],
    String? relationshipStudentId,
  }) {
    final conversation = getConversation(conversationId);
    if (conversation == null) return [];

    final senderRole =
        AuthService.currentUser?.roleKey ?? AuthService.roleAdmin;
    final msgSubject = subject?.trim().isEmpty == true ? null : subject?.trim();
    final senderMeta = _messageSenderMeta(
      senderRole,
      relationshipStudentId: relationshipStudentId,
    );
    final senderName =
        senderMeta.senderDisplayName ??
        AuthService.displayNameForRole(senderRole);
    final preview = _messagePreviewBody(body, attachments);

    conversation.messages.add(
      ChatMessage(
        text: body,
        subject: msgSubject,
        senderRole: senderRole,
        time: DateTime.now(),
        senderStaffId: senderMeta.senderStaffId,
        senderDisplayName: senderMeta.senderDisplayName,
        senderUsername: senderMeta.senderUsername,
        senderRelationshipLabel: senderMeta.senderRelationshipLabel,
        attachments: List.unmodifiable(attachments),
      ),
    );

    if (conversation.isGroup) {
      _notifyGroupParticipants(
        conversation: conversation,
        senderRole: senderRole,
        senderName: senderName,
        title: msgSubject ?? 'New message from $senderName',
        body: preview,
      );
    } else {
      final recipientRole = _recipientRoleForConversation(
        conversation,
        senderRole,
      );
      final targeting = _directMessageNotificationTargets(
        conversation,
        recipientRole,
      );
      NotificationService.instance.push(
        title: msgSubject ?? 'New message from $senderName',
        body: preview,
        type: NotificationType.message,
        fromRole: senderRole,
        fromName: senderName,
        recipientRole: recipientRole,
        recipientStaffId: targeting.recipientStaffId,
        recipientUsernames: targeting.recipientUsernames,
        targetStudentId: targeting.targetStudentId,
      );
    }

    _stampDirectParentThread(conversation);
    _persistConversation(conversationId);
    return [conversationId];
  }

  String _messagePreviewBody(
    String text,
    List<AnnouncementAttachment> attachments,
  ) {
    final trimmed = text.trim();
    if (trimmed.isNotEmpty) return trimmed;
    if (attachments.isEmpty) return '';
    if (attachments.every((a) {
      final lower = a.fileName.toLowerCase();
      return lower.endsWith('.m4a') ||
          lower.endsWith('.aac') ||
          lower.endsWith('.wav') ||
          lower.startsWith('voice_');
    })) {
      return 'Voice message';
    }
    if (attachments.length == 1) {
      return attachments.first.fileName;
    }
    return '${attachments.length} attachments';
  }

  ({
    String? senderStaffId,
    String? senderDisplayName,
    String? senderUsername,
    String? senderRelationshipLabel,
  })
  _messageSenderMeta(String senderRole, {String? relationshipStudentId}) {
    final user = AuthService.currentUser;
    final username = user?.username.trim();
    final senderUsername = username == null || username.isEmpty
        ? null
        : username;

    if (senderRole == AuthService.roleTeacher) {
      final record = TeacherRegistryService.instance.resolveForAuthUser(
        linkedTeacherId: user?.linkedTeacherId,
        username: user?.username,
        phone: user?.phone,
        schoolId: AuthService.activeSchoolId ?? user?.schoolId,
      );
      final teacherId = record?.teacherId.trim().isNotEmpty == true
          ? record!.teacherId
          : user?.linkedTeacherId;
      final teacherName = record?.fullName.trim().isNotEmpty == true
          ? record!.fullName.trim()
          : (user?.fullName?.trim() ?? 'Teacher');
      return (
        senderStaffId: teacherId == null || teacherId.trim().isEmpty
            ? null
            : StaffMemberOption.teacherKey(teacherId),
        senderDisplayName: teacherName,
        senderUsername: senderUsername,
        senderRelationshipLabel: null,
      );
    }
    if (senderRole == AuthService.roleDriver) {
      final record = DriverRegistryService.instance.resolveForAuthUser(
        linkedDriverId: user?.linkedDriverId,
        username: user?.username,
        phone: user?.phone,
        schoolId: AuthService.activeSchoolId ?? user?.schoolId,
      );
      final driverId = record?.driverId.trim().isNotEmpty == true
          ? record!.driverId
          : user?.linkedDriverId;
      final driverName = record?.fullName.trim().isNotEmpty == true
          ? record!.fullName.trim()
          : (user?.fullName?.trim() ?? 'Driver');
      return (
        senderStaffId: driverId == null || driverId.trim().isEmpty
            ? null
            : StaffMemberOption.driverKey(driverId),
        senderDisplayName: driverName,
        senderUsername: senderUsername,
        senderRelationshipLabel: null,
      );
    }
    if (senderRole == AuthService.roleAdmin) {
      final adminId = user?.linkedAdminId?.trim();
      AdminStaffRecord? adminRecord;
      if (adminId != null && adminId.isNotEmpty) {
        adminRecord = AdminRegistryService.instance.lookupById(adminId);
      } else {
        final schoolId = AuthService.activeSchoolId ?? user?.schoolId;
        for (final admin in AdminRegistryService.instance.getAllAdmins()) {
          if (schoolId != null &&
              admin.schoolId.trim().toUpperCase() !=
                  schoolId.trim().toUpperCase()) {
            continue;
          }
          final phone = user?.phone?.trim();
          if (phone != null &&
              phone.isNotEmpty &&
              admin.phone?.trim() == phone) {
            adminRecord = admin;
            break;
          }
        }
      }
      if (adminRecord != null) {
        final sessionName = user?.fullName?.trim();
        final registryName = adminRecord.fullName.trim();
        final senderName =
            (sessionName != null &&
                sessionName.isNotEmpty &&
                !isGenericRoleOwnerName(sessionName))
            ? sessionName
            : (registryName.isNotEmpty ? registryName : sessionName);
        return (
          senderStaffId: StaffMemberOption.adminKey(adminRecord.adminId),
          senderDisplayName: senderName,
          senderUsername: senderUsername,
          senderRelationshipLabel: null,
        );
      }
    }
    if (senderRole == AuthService.roleParent) {
      final studentId =
          relationshipStudentId ??
          (AuthService.activeLinkedStudentIds().isNotEmpty
              ? AuthService.activeLinkedStudentIds().first
              : null);
      final relationship = studentId != null
          ? MessagingAccessService.relationshipLabelForStudent(studentId)
          : MessagingAccessService.relationshipLabelForCurrentParent();
      return (
        senderStaffId: null,
        senderDisplayName: user?.fullName ?? 'Parent',
        senderUsername: senderUsername,
        senderRelationshipLabel: relationship,
      );
    }
    return (
      senderStaffId: null,
      senderDisplayName: AuthService.displayNameForRole(senderRole),
      senderUsername: senderUsername,
      senderRelationshipLabel: null,
    );
  }

  void _notifyGroupParticipants({
    required Conversation conversation,
    required String senderRole,
    required String senderName,
    required String title,
    required String body,
  }) {
    final me = StaffMemberOption.viewerCompositeStaffId(senderRole);
    final senderUsername =
        AuthService.currentUser?.username.trim().toLowerCase() ?? '';
    final discussion = conversation.isClassDiscussion;
    final type = discussion
        ? NotificationType.classDiscussion
        : NotificationType.message;
    final className = conversation.classDiscussionClassName;
    final alertTitle = discussion
        ? 'Class discussion — ${className ?? conversation.name}'
        : title;
    final myStudentId =
        AuthService.currentUser?.linkedStudentId?.trim().toUpperCase() ?? '';

    for (final staffId in conversation.groupStaffIds) {
      if (StaffMemberOption.idsEqual(me, staffId)) continue;
      final member = StaffMemberOption.resolve(staffId);
      NotificationService.instance.push(
        title: alertTitle,
        body: body,
        type: type,
        fromRole: senderRole,
        fromName: senderName,
        recipientRole: member?.roleKey ?? AuthService.roleTeacher,
        recipientStaffId: staffId,
        targetClassName: className,
        showOnMessagesBadge: !discussion,
      );
    }

    if (discussion &&
        (className != null || conversation.linkedStudentIds.isNotEmpty)) {
      NotificationService.instance.push(
        title: alertTitle,
        body: body,
        type: type,
        fromRole: senderRole,
        fromName: senderName,
        recipientRole: AuthService.roleParent,
        targetClassName: className,
        showOnMessagesBadge: false,
      );
    } else if (conversation.groupParentNames.isNotEmpty) {
      final usernames = <String>{};
      for (final name in conversation.groupParentNames) {
        final recipient = MessagingAccessService.findParentRecipient(
          name,
          schoolId: AuthService.activeSchoolId,
        );
        usernames.addAll(MessagingAccessService.usernamesOf(recipient));
      }
      usernames.removeWhere(
        (u) => u.trim().isEmpty || u.trim().toLowerCase() == senderUsername,
      );
      if (usernames.isNotEmpty) {
        NotificationService.instance.push(
          title: alertTitle,
          body: body,
          type: type,
          fromRole: senderRole,
          fromName: senderName,
          recipientRole: AuthService.roleParent,
          recipientUsernames: usernames.toList(),
          targetClassName: className,
          showOnMessagesBadge: !discussion,
        );
      }
    }

    for (final studentId in conversation.linkedStudentIds) {
      if (studentId.trim().isEmpty) continue;
      if (myStudentId.isNotEmpty &&
          studentId.trim().toUpperCase() == myStudentId) {
        continue;
      }
      NotificationService.instance.push(
        title: alertTitle,
        body: body,
        type: type,
        fromRole: senderRole,
        fromName: senderName,
        recipientRole: AuthService.roleStudent,
        targetStudentId: studentId,
        targetClassName: className,
        showOnMessagesBadge: !discussion,
      );
    }
  }

  String openOrCreateGroupConversation({
    required List<String> parentNames,
    required List<String> staffIds,
    String? groupName,
    String? photoPath,
  }) {
    final sortedParents = [...parentNames]
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final sortedStaffIds = [...staffIds]
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    try {
      return _conversations
          .firstWhere(
            (c) =>
                c.isGroup &&
                _sameIdList(c.groupParentNames, sortedParents) &&
                _sameIdList(c.groupStaffIds, sortedStaffIds),
          )
          .id;
    } catch (_) {
      final staffMembers = sortedStaffIds
          .map(StaffMemberOption.resolve)
          .whereType<StaffMemberOption>()
          .toList();
      final trimmedName = groupName?.trim() ?? '';
      final customName = trimmedName.isNotEmpty;
      final id = 'group-${DateTime.now().millisecondsSinceEpoch}';
      _conversations.insert(
        0,
        Conversation(
          id: id,
          name: customName
              ? trimmedName
              : _groupConversationName(sortedParents, staffMembers),
          role: 'Group',
          isGroup: true,
          groupParentNames: sortedParents,
          groupStaffIds: sortedStaffIds,
          messages: [],
          photoPath: photoPath,
          usesCustomGroupName: customName,
        ),
      );
      return id;
    }
  }

  String ensureNamedGroupConversation({
    required String groupName,
    required List<String> parentNames,
    required List<String> staffIds,
    List<String>? linkedStudentIds,
    List<String>? parentParticipantUsernames,
  }) {
    final title = groupName.trim();
    if (title.isEmpty) {
      final id = openOrCreateGroupConversation(
        parentNames: parentNames,
        staffIds: staffIds,
      );
      _persistConversation(id);
      return id;
    }
    for (final conversation in _conversations) {
      if (conversation.isGroup &&
          conversation.name.trim().toLowerCase() == title.toLowerCase()) {
        var changed = false;
        for (final id in staffIds) {
          if (id.trim().isEmpty) continue;
          if (!conversation.groupStaffIds.contains(id)) {
            conversation.groupStaffIds.add(id);
            changed = true;
          }
        }
        for (final id in parentNames) {
          if (id.trim().isEmpty) continue;
          if (!conversation.groupParentNames.contains(id)) {
            conversation.groupParentNames.add(id);
            changed = true;
          }
        }
        for (final id in linkedStudentIds ?? const <String>[]) {
          final studentId = id.trim().toUpperCase();
          if (studentId.isEmpty) continue;
          if (!conversation.linkedStudentIds.any(
            (existing) => existing.toUpperCase() == studentId,
          )) {
            conversation.linkedStudentIds.add(studentId);
            changed = true;
          }
        }
        for (final raw in parentParticipantUsernames ?? const <String>[]) {
          final username = raw.trim();
          if (username.isEmpty) continue;
          if (!conversation.parentParticipantUsernames.any(
            (existing) =>
                existing.trim().toLowerCase() == username.toLowerCase(),
          )) {
            conversation.parentParticipantUsernames.add(username);
            changed = true;
          }
        }
        if (changed) _persistConversation(conversation.id);
        return conversation.id;
      }
    }
    final sortedParents = [...parentNames]
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final sortedStaffIds = [...staffIds]
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final slug = title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    final id = 'group-$slug';
    _conversations.insert(
      0,
      Conversation(
        id: id,
        name: title,
        role: 'Group',
        isGroup: true,
        groupParentNames: sortedParents,
        groupStaffIds: sortedStaffIds,
        linkedStudentIds: linkedStudentIds,
        parentParticipantUsernames: parentParticipantUsernames,
        messages: [],
        usesCustomGroupName: true,
      ),
    );
    _persistConversation(id);
    return id;
  }

  bool _sameIdList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].trim().toUpperCase() != b[i].trim().toUpperCase()) {
        return false;
      }
    }
    return true;
  }

  String _groupConversationName(
    List<String> parentNames,
    List<StaffMemberOption> staffMembers,
  ) {
    final parts = <String>[];
    if (parentNames.length == 1) {
      parts.add(parentNames.first);
    } else if (parentNames.isNotEmpty) {
      parts.add('${parentNames.length} parents');
    }
    if (staffMembers.length == 1) {
      parts.add(staffMembers.first.displayName);
    } else if (staffMembers.isNotEmpty) {
      parts.add('${staffMembers.length} staff');
    }
    if (parts.isEmpty) return 'Group chat';
    if (parts.length == 1) return parts.first;
    return parts.join(' · ');
  }

  String _broadcastLabelForKeys(List<String> keys) {
    if (keys.length == 1) {
      return switch (keys.first) {
        AnnouncementAudiences.parents => 'All Parents',
        AnnouncementAudiences.teachers => 'All Teachers',
        AnnouncementAudiences.transport => 'All Drivers',
        _ => 'Broadcast',
      };
    }
    final parts = keys.map(
      (k) => switch (k) {
        AnnouncementAudiences.parents => 'Parents',
        AnnouncementAudiences.teachers => 'Teachers',
        AnnouncementAudiences.transport => 'Drivers',
        _ => k,
      },
    );
    return 'Broadcast · ${parts.join(' & ')}';
  }

  Conversation? getConversation(String id) {
    try {
      return _conversations.firstWhere((c) => c.id == id);
    } catch (_) {
      return null;
    }
  }

  void markConversationRead(String conversationId) {
    markMessagesSeenByViewer(conversationId);
  }

  /// Marks incoming messages as read and flags outgoing messages as seen by the viewer.
  void markMessagesSeenByViewer(String conversationId) {
    final conversation = getConversation(conversationId);
    final viewerRole = AuthService.currentUser?.roleKey;
    if (conversation == null || viewerRole == null) return;

    final now = DateTime.now();
    final viewerStaffId = viewerRole == AuthService.roleAdmin
        ? StaffMemberOption.viewerAdminStaffId(viewerRole)
        : StaffMemberOption.viewerStaffId(viewerRole);
    final viewerUsername = AuthService.currentUser?.username;
    for (final message in conversation.messages) {
      if (message.isOutgoingFor(
        viewerRole,
        viewerStaffId: viewerStaffId,
        viewerUsername: viewerUsername,
      )) {
        continue;
      }
      message.seenAt ??= now;
    }
    conversation.unread = 0;
    NotificationService.instance.refreshBadges();
    _persistSchoolContent();
  }

  bool deleteMessage(String conversationId, int messageIndex) {
    final conversation = getConversation(conversationId);
    if (conversation == null) return false;
    if (messageIndex < 0 || messageIndex >= conversation.messages.length) {
      return false;
    }

    final viewerRole = AuthService.currentUser?.roleKey;
    final viewerStaffId = viewerRole == AuthService.roleAdmin
        ? StaffMemberOption.viewerAdminStaffId(viewerRole)
        : StaffMemberOption.viewerStaffId(viewerRole);
    final viewerUsername = AuthService.currentUser?.username;
    final message = conversation.messages[messageIndex];
    if (!message.isOutgoingFor(
      viewerRole,
      viewerStaffId: viewerStaffId,
      viewerUsername: viewerUsername,
    )) {
      return false;
    }

    conversation.messages.removeAt(messageIndex);
    return true;
  }

  void sendMessage(
    String conversationId,
    String text, {
    List<AnnouncementAttachment> attachments = const [],
    MessageReplyQuote? replyTo,
  }) {
    final existing = getConversation(conversationId);
    final trimmed = text.trim();
    if (existing == null || (trimmed.isEmpty && attachments.isEmpty)) {
      return;
    }
    final conversation = existing;

    final senderRole =
        AuthService.currentUser?.roleKey ?? AuthService.roleTeacher;
    AuthService.alignTeacherSessionWithRegistry();
    if (!MessagingAccessService.canView(conversation, senderRole)) {
      return;
    }
    _stampDirectParentThread(conversation);
    final persistTarget = _linkedParentTeacherThreadToPersist(conversation);
    final senderMeta = _messageSenderMeta(
      senderRole,
      relationshipStudentId: conversation.linkedStudentIds.isNotEmpty
          ? conversation.linkedStudentIds.first
          : persistTarget.linkedStudentIds.isNotEmpty
          ? persistTarget.linkedStudentIds.first
          : null,
    );
    final preview = _messagePreviewBody(trimmed, attachments);
    final senderName =
        senderMeta.senderDisplayName ??
        AuthService.displayNameForRole(senderRole);

    final message = ChatMessage(
      text: trimmed,
      senderRole: senderRole,
      time: DateTime.now(),
      senderStaffId: senderMeta.senderStaffId,
      senderDisplayName: senderMeta.senderDisplayName,
      senderUsername: senderMeta.senderUsername,
      senderRelationshipLabel: senderMeta.senderRelationshipLabel,
      attachments: List.unmodifiable(attachments),
      replyTo: replyTo,
    );
    conversation.messages.add(message);
    if (persistTarget.id != conversation.id) {
      _copyMessageIfMissing(persistTarget, message);
    }

    if (conversation.isGroup) {
      _notifyGroupParticipants(
        conversation: conversation,
        senderRole: senderRole,
        senderName: senderName,
        title: 'New message from $senderName',
        body: preview,
      );
      _persistConversation(persistTarget.id);
      return;
    }

    final recipientRole = _recipientRoleForConversation(
      conversation,
      senderRole,
    );
    final targeting = _directMessageNotificationTargets(
      conversation,
      recipientRole,
    );

    NotificationService.instance.push(
      title: 'New message from $senderName',
      body: preview,
      type: NotificationType.message,
      fromRole: senderRole,
      fromName: senderName,
      recipientRole: recipientRole,
      recipientStaffId: targeting.recipientStaffId,
      recipientUsernames: targeting.recipientUsernames,
      targetStudentId: targeting.targetStudentId,
    );
    _persistConversation(persistTarget.id);
  }

  void _copyMessageIfMissing(Conversation? target, ChatMessage message) {
    if (target == null) return;
    final key = _messageMergeKey(message);
    if (target.messages.any((existing) => _messageMergeKey(existing) == key)) {
      return;
    }
    target.messages.add(message);
  }

  void _stampDirectParentThread(Conversation conversation) {
    if (conversation.isGroup || conversation.isBroadcast) return;
    if (conversation.isStaffOnlyDirectThread) return;

    final role = AuthService.currentUser?.roleKey;
    if ((conversation.staffParticipantId == null ||
            conversation.staffParticipantId!.trim().isEmpty) &&
        (role == AuthService.roleTeacher ||
            role == AuthService.roleAdmin ||
            role == AuthService.roleDriver)) {
      final viewer = StaffMemberOption.viewerCompositeStaffId(role);
      if (viewer != null && viewer.trim().isNotEmpty) {
        conversation.staffParticipantId = viewer;
      }
    }

    final threadStudents = _conversationStudentIds(conversation);
    if (threadStudents.isEmpty) {
      final parentName = conversation.parentParticipantName?.trim();
      if (parentName != null && parentName.isNotEmpty) {
        final recipient = MessagingAccessService.findParentRecipient(
          parentName,
          schoolId: AuthService.activeSchoolId,
        );
        threadStudents.addAll(
          _normalizeStudentIds(recipient?.studentIds ?? const []),
        );
      }
    }

    final parentName = conversation.parentParticipantName?.trim();
    final usernames = <String>[...conversation.parentParticipantUsernames];
    if (role == AuthService.roleParent) {
      final username = AuthService.currentUser?.username.trim();
      if (username != null && username.isNotEmpty) {
        usernames.add(username);
      }
    }
    if (parentName != null && parentName.isNotEmpty) {
      final recipient = MessagingAccessService.findParentRecipient(
        parentName,
        schoolId: AuthService.activeSchoolId,
      );
      usernames.addAll(MessagingAccessService.usernamesOf(recipient));
    }
    usernames.addAll(
      MessagingAccessService.parentLoginKeysForStudentIds(
        threadStudents,
        parentName: parentName,
      ),
    );

    _mergeConversationParticipants(
      conversation,
      studentIds: threadStudents,
      parentUsernames: usernames,
    );
  }

  ({
    String? recipientStaffId,
    List<String>? recipientUsernames,
    String? targetStudentId,
  })
  _directMessageNotificationTargets(
    Conversation conversation,
    String recipientRole,
  ) {
    if (recipientRole == AuthService.roleParent) {
      final usernames = conversation.parentParticipantUsernames
          .map((u) => u.trim())
          .where((u) => u.isNotEmpty)
          .toList();
      final studentId = conversation.linkedStudentIds.isNotEmpty
          ? conversation.linkedStudentIds.first
          : null;
      return (
        recipientStaffId: null,
        recipientUsernames: usernames.isEmpty ? null : usernames,
        targetStudentId: studentId,
      );
    }

    final senderStaff = StaffMemberOption.viewerCompositeStaffId(
      AuthService.currentUser?.roleKey,
    );
    final staff = conversation.staffParticipantId?.trim();
    final peer = conversation.counterpartyStaffId?.trim();
    String? recipientStaff;
    if (staff != null && staff.isNotEmpty && peer != null && peer.isNotEmpty) {
      if (StaffMemberOption.idsEqual(senderStaff, staff)) {
        recipientStaff = peer;
      } else if (StaffMemberOption.idsEqual(senderStaff, peer)) {
        recipientStaff = staff;
      } else {
        recipientStaff = staff;
      }
    } else if (staff != null && staff.isNotEmpty) {
      recipientStaff = staff;
    }
    return (
      recipientStaffId: recipientStaff == null || recipientStaff.isEmpty
          ? null
          : recipientStaff,
      recipientUsernames: null,
      targetStudentId: null,
    );
  }

  String _recipientRoleForConversation(
    Conversation conversation,
    String senderRole,
  ) {
    final senderStaff = StaffMemberOption.viewerCompositeStaffId(senderRole);
    final staff = conversation.staffParticipantId?.trim();
    final peer = conversation.counterpartyStaffId?.trim();
    String? recipientStaffId;
    if (staff != null && staff.isNotEmpty && peer != null && peer.isNotEmpty) {
      recipientStaffId = StaffMemberOption.idsEqual(senderStaff, staff)
          ? peer
          : staff;
    }
    final member = recipientStaffId == null
        ? null
        : StaffMemberOption.resolve(recipientStaffId);
    if (member != null) return member.roleKey;

    final contactRole = conversation.role.toLowerCase();
    if (contactRole.contains('parent')) return AuthService.roleParent;
    if (contactRole.contains('driver')) return AuthService.roleDriver;
    if (contactRole.contains('admin')) return AuthService.roleAdmin;
    if (contactRole.contains('teacher')) return AuthService.roleTeacher;

    if (senderRole == AuthService.roleTeacher) {
      return switch (contactRole) {
        'parent' => AuthService.roleParent,
        'admin' => AuthService.roleAdmin,
        'driver' => AuthService.roleDriver,
        _ => AuthService.roleParent,
      };
    }
    if (senderRole == AuthService.roleParent) {
      return switch (contactRole) {
        'teacher' => AuthService.roleTeacher,
        'admin' => AuthService.roleAdmin,
        'driver' => AuthService.roleDriver,
        _ => AuthService.roleTeacher,
      };
    }
    if (senderRole == AuthService.roleAdmin) {
      return switch (contactRole) {
        'teacher' => AuthService.roleTeacher,
        'parent' => AuthService.roleParent,
        'driver' => AuthService.roleDriver,
        _ => AuthService.roleTeacher,
      };
    }
    return switch (contactRole) {
      'admin' => AuthService.roleAdmin,
      'parent' => AuthService.roleParent,
      'teacher' => AuthService.roleTeacher,
      _ => AuthService.roleAdmin,
    };
  }

  void _notifyParentsInClass({
    required String className,
    required String title,
    required String body,
    required NotificationType type,
    required String fromRole,
    required String fromName,
  }) {
    _notifyParentTeacherAdmin(
      title: title,
      body: body,
      type: type,
      fromRole: fromRole,
      fromName: fromName,
      targetClassName: className,
    );
  }

  void _notifyParentTeacherAdmin({
    required String title,
    required String body,
    required NotificationType type,
    required String fromRole,
    required String fromName,
    String? targetClassName,
    String? targetStudentId,
  }) {
    for (final role in [
      AuthService.roleParent,
      AuthService.roleTeacher,
      AuthService.roleAdmin,
      AuthService.roleStudent,
    ]) {
      // Child-named toasts belong to the family, not every teacher desk.
      if (role == AuthService.roleTeacher &&
          notificationNamesOneStudent(type)) {
        continue;
      }
      NotificationService.instance.push(
        title: title,
        body: body,
        type: type,
        fromRole: fromRole,
        fromName: fromName,
        recipientRole: role,
        targetClassName: targetClassName,
        targetStudentId:
            role == AuthService.roleParent || role == AuthService.roleStudent
            ? targetStudentId
            : null,
        showOnMessagesBadge: type == NotificationType.message,
      );
    }
  }

  void _notifyByAudiences({
    required List<String> audienceKeys,
    required String title,
    required String body,
    required NotificationType type,
    required String fromRole,
    required String fromName,
    bool? showOnMessagesBadge,
  }) {
    final roles = <String>{};
    for (final key in audienceKeys) {
      roles.addAll(_rolesForAudienceKey(key));
    }
    for (final role in roles) {
      NotificationService.instance.push(
        title: title,
        body: body,
        type: type,
        fromRole: fromRole,
        fromName: fromName,
        recipientRole: role,
        showOnMessagesBadge:
            showOnMessagesBadge ??
            (type == NotificationType.message &&
                (role == AuthService.roleParent ||
                    role == AuthService.roleTeacher)),
      );
    }
  }

  Set<String> _rolesForAudienceKey(String key) {
    switch (AnnouncementAudiences.normalizeLegacy(key)) {
      case AnnouncementAudiences.parents:
        return {AuthService.roleParent};
      case AnnouncementAudiences.teachers:
        return {AuthService.roleTeacher};
      case AnnouncementAudiences.students:
        return {AuthService.roleStudent};
      case AnnouncementAudiences.transport:
        return {AuthService.roleDriver};
      case AnnouncementAudiences.admin:
        return {AuthService.roleAdmin};
      case AnnouncementAudiences.all:
      default:
        return {
          AuthService.roleParent,
          AuthService.roleTeacher,
          AuthService.roleAdmin,
          AuthService.roleDriver,
          AuthService.roleStudent,
        };
    }
  }

  /// Every homeroom teacher assigned to [className] (schools may have more
  /// than one). Registry assignments are the source of truth.
  List<String> homeroomTeacherIdsForClass(String className) {
    final ids = <String>[];
    final seen = <String>{};

    void add(String raw) {
      final id = raw.trim().toUpperCase();
      if (id.isEmpty || !seen.add(id)) return;
      ids.add(id);
    }

    bool inThisSchool(String teacherId) {
      return TeacherRegistryService.instance.lookupById(teacherId) != null;
    }

    for (final teacher in TeacherRegistryService.instance.visibleTeachers()) {
      if (!teacher.isActive) continue;
      for (final assignment in teacher.classAssignments) {
        if (_classNamesMatch(assignment.className, className) &&
            assignment.role == TeacherStaffRole.homeroomTeacher) {
          add(teacher.teacherId);
        }
      }
    }

    for (final link in _teacherAssignments) {
      if (link['role'] != ClassTeacherRole.homeroom) continue;
      if (!_classNamesMatch('${link['className'] ?? ''}', className)) continue;
      final id = '${link['teacherId'] ?? ''}';
      if (inThisSchool(id)) add(id);
    }

    final cached = _homeroomTeacherIds[className];
    if (cached != null && inThisSchool(cached)) add(cached);

    return ids;
  }

  String? homeroomTeacherIdForClass(String className) {
    final ids = homeroomTeacherIdsForClass(className);
    return ids.isEmpty ? null : ids.first;
  }

  List<String> homeroomTeacherNamesForClass(String className) {
    final names = <String>[];
    final seen = <String>{};
    for (final id in homeroomTeacherIdsForClass(className)) {
      final teacher = TeacherRegistryService.instance.lookupById(id);
      final name = teacher?.fullName.trim() ?? '';
      if (name.isEmpty || !seen.add(name.toLowerCase())) continue;
      names.add(name);
    }
    if (names.isEmpty) {
      final cached = _homeroomTeacherNames[className]?.trim() ?? '';
      if (cached.isNotEmpty) names.add(cached);
    }
    return names;
  }

  String? homeroomTeacherNameForClass(String className) {
    final names = homeroomTeacherNamesForClass(className);
    if (names.isEmpty) return null;
    return names.join(' · ');
  }

  /// Classes where this teacher is the assigned homeroom teacher.
  List<String> homeroomClassNamesForTeacher(String teacherId) {
    final id = teacherId.trim().toUpperCase();
    final names = <String>{};
    for (final entry in _homeroomTeacherIds.entries) {
      if (entry.value.toUpperCase() == id) names.add(entry.key);
    }
    for (final link in _teacherAssignments) {
      if (link['role'] != ClassTeacherRole.homeroom) continue;
      if ('${link['teacherId'] ?? ''}'.trim().toUpperCase() != id) continue;
      final className = '${link['className'] ?? ''}'.trim();
      if (className.isNotEmpty) names.add(className);
    }
    return names.toList();
  }

  String? _senderCounterpartyStaffId(String senderRole) {
    return StaffMemberOption.viewerCompositeStaffId(senderRole);
  }

  bool _staffPeerPairMatches(
    Conversation conversation,
    String staffId,
    String peerStaffId,
  ) {
    final existingStaff = conversation.staffParticipantId?.trim();
    final existingPeer = conversation.counterpartyStaffId?.trim();
    if (existingStaff == null ||
        existingStaff.isEmpty ||
        existingPeer == null ||
        existingPeer.isEmpty) {
      return existingStaff == staffId.trim() &&
          existingPeer == peerStaffId.trim();
    }
    final pair = {existingStaff, existingPeer};
    return pair.contains(staffId.trim()) && pair.contains(peerStaffId.trim());
  }

  void _canonicalizeStaffToStaffThread(Conversation conversation) {
    final staffId = conversation.staffParticipantId?.trim();
    final peerId = conversation.counterpartyStaffId?.trim();
    if (staffId == null || peerId == null) return;

    final staffMember = StaffMemberOption.resolve(staffId);
    final peerMember = StaffMemberOption.resolve(peerId);
    if (staffMember?.roleKey == AuthService.roleAdmin &&
        peerMember != null &&
        peerMember.roleKey != AuthService.roleAdmin) {
      conversation.staffParticipantId = peerId;
      conversation.counterpartyStaffId = staffId;
      conversation.name = peerMember.labeledName;
    }
  }

  ({String staffId, String peerId, String contactName, String role})
  _staffToStaffThreadIds({
    required String senderRole,
    required StaffMemberOption recipient,
  }) {
    final senderStaffId = _senderCounterpartyStaffId(senderRole);
    if (senderStaffId == null || senderStaffId.isEmpty) {
      return (
        staffId: recipient.id,
        peerId: recipient.id,
        contactName: recipient.labeledName,
        role: recipient.conversationRole,
      );
    }

    if (senderRole == AuthService.roleAdmin) {
      return (
        staffId: recipient.id,
        peerId: senderStaffId,
        contactName: recipient.labeledName,
        role: recipient.conversationRole,
      );
    }

    if (recipient.roleKey == AuthService.roleAdmin) {
      return (
        staffId: senderStaffId,
        peerId: recipient.id,
        contactName: recipient.labeledName,
        role: recipient.conversationRole,
      );
    }

    return (
      staffId: senderStaffId,
      peerId: recipient.id,
      contactName: recipient.labeledName,
      role: recipient.conversationRole,
    );
  }

  String _deterministicDirectConversationId({
    required String contactName,
    String? staffParticipantId,
    String? counterpartyStaffId,
    List<String> studentIds = const [],
    List<String> parentUsernames = const [],
    String? parentParticipantName,
  }) {
    final staffId = staffParticipantId?.trim().toUpperCase();
    final peerStaffId = counterpartyStaffId?.trim().toUpperCase();
    final hasStaff = staffId != null && staffId.isNotEmpty;
    final isStaffToStaff =
        hasStaff &&
        peerStaffId != null &&
        peerStaffId.isNotEmpty &&
        (parentParticipantName == null ||
            parentParticipantName.trim().isEmpty) &&
        studentIds.isEmpty &&
        parentUsernames.isEmpty;

    if (isStaffToStaff) {
      final pair = [staffId, peerStaffId]..sort();
      return 'direct-staff-${pair[0]}-${pair[1]}';
    }

    final primaryStudent = _primaryStudentId(studentIds);
    if (hasStaff && primaryStudent != null) {
      return _canonicalDirectParentTeacherConversationId(
        staffParticipantId: staffId,
        studentId: primaryStudent,
      );
    }

    // Last-resort fallback when a parent/teacher thread has no student id yet.
    if (hasStaff) {
      final parentKey = _fallbackParentThreadKey(
        parentUsernames: parentUsernames,
        parentParticipantName: parentParticipantName,
        contactName: contactName,
      );
      return 'direct-$staffId-$parentKey';
    }

    final parentKey = _fallbackParentThreadKey(
      parentUsernames: parentUsernames,
      parentParticipantName: parentParticipantName,
      contactName: contactName,
    );
    final roleSlug = contactName.trim().toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9]+'),
      '-',
    );
    return 'direct-$roleSlug-$parentKey';
  }

  String _canonicalDirectParentTeacherConversationId({
    required String staffParticipantId,
    required String studentId,
  }) {
    return 'direct-${staffParticipantId.trim().toUpperCase()}'
        '-stu-${studentId.trim().toUpperCase()}';
  }

  String? _studentIdFromParentTeacherConversationId(String id) {
    final upper = id.trim().toUpperCase();
    if (!upper.startsWith('DIRECT-') || upper.startsWith('DIRECT-STAFF-')) {
      return null;
    }
    const marker = '-STU-';
    final index = upper.lastIndexOf(marker);
    if (index < 0) return null;
    final student = upper.substring(index + marker.length).trim();
    return student.isEmpty ? null : student;
  }

  List<String> _normalizeStudentIds(Iterable<String> raw) {
    final seen = <String>{};
    final ids = <String>[];
    for (final value in raw) {
      final id = value.trim().toUpperCase();
      if (id.isEmpty || !seen.add(id)) continue;
      ids.add(id);
    }
    return ids;
  }

  String? _primaryStudentId(Iterable<String> studentIds) {
    final ids = _normalizeStudentIds(studentIds);
    return ids.isEmpty ? null : ids.first;
  }

  List<String> _conversationStudentIds(Conversation conversation) {
    final fromId = _studentIdFromParentTeacherConversationId(conversation.id);
    return _normalizeStudentIds([
      ...conversation.linkedStudentIds,
      if (fromId != null) fromId,
    ]);
  }

  String _fallbackParentThreadKey({
    required List<String> parentUsernames,
    String? parentParticipantName,
    required String contactName,
  }) {
    final named = parentParticipantName?.trim();
    if (named != null && named.isNotEmpty) {
      return 'name-${named.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}';
    }
    if (parentUsernames.isNotEmpty) {
      return 'user-${parentUsernames.first.trim().toLowerCase()}';
    }
    return 'name-${contactName.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}';
  }

  bool _sameStaffParticipant(String? left, String? right) {
    return StaffMemberOption.idsEqual(left, right);
  }

  bool _parentUsernamesOverlap(Iterable<String> left, Iterable<String> right) {
    final existing = left
        .map((u) => u.trim().toLowerCase())
        .where((u) => u.isNotEmpty)
        .toList();
    final incoming = right
        .map((u) => u.trim().toLowerCase())
        .where((u) => u.isNotEmpty)
        .toList();
    if (existing.isEmpty || incoming.isEmpty) return false;
    for (final a in incoming) {
      for (final b in existing) {
        if (a == b || PhoneUtils.matches(a, b)) return true;
      }
    }
    return false;
  }

  List<Conversation> _findParentTeacherThreads({
    required String staffParticipantId,
    required List<String> studentIds,
    List<String> parentUsernames = const [],
  }) {
    final wantedStudents = _normalizeStudentIds(studentIds).toSet();
    final candidates = <Conversation>[];
    for (final conversation in _conversations) {
      if (conversation.isGroup ||
          conversation.isBroadcast ||
          conversation.isStaffOnlyDirectThread) {
        continue;
      }
      if (!_sameStaffParticipant(
        conversation.staffParticipantId,
        staffParticipantId,
      )) {
        continue;
      }
      final existingStudents = _conversationStudentIds(conversation).toSet();
      final studentHit =
          wantedStudents.isNotEmpty &&
          existingStudents.any(wantedStudents.contains);
      if (studentHit) {
        candidates.add(conversation);
        continue;
      }
      if (existingStudents.isEmpty &&
          _parentUsernamesOverlap(
            conversation.parentParticipantUsernames,
            parentUsernames,
          )) {
        candidates.add(conversation);
      }
    }
    candidates.sort((a, b) {
      final aHasParent =
          a.messages.any((m) => m.senderRole == AuthService.roleParent) ? 0 : 1;
      final bHasParent =
          b.messages.any((m) => m.senderRole == AuthService.roleParent) ? 0 : 1;
      if (aHasParent != bHasParent) {
        return aHasParent.compareTo(bHasParent);
      }
      if (b.messages.length != a.messages.length) {
        return b.messages.length.compareTo(a.messages.length);
      }
      final aTime = a.messages.isEmpty
          ? DateTime.fromMillisecondsSinceEpoch(0)
          : a.messages.first.time;
      final bTime = b.messages.isEmpty
          ? DateTime.fromMillisecondsSinceEpoch(0)
          : b.messages.first.time;
      return aTime.compareTo(bTime);
    });
    return candidates;
  }

  Conversation _linkedParentTeacherThreadToPersist(Conversation open) {
    if (open.isGroup || open.isBroadcast || open.isStaffOnlyDirectThread) {
      return open;
    }
    final staffId = open.staffParticipantId?.trim();
    if (staffId == null || staffId.isEmpty) return open;
    final matches = _findParentTeacherThreads(
      staffParticipantId: staffId,
      studentIds: _conversationStudentIds(open),
      parentUsernames: open.parentParticipantUsernames,
    );
    if (matches.isEmpty) return open;
    final best = matches.first;
    if (best.id == open.id) return open;
    for (final message in open.messages) {
      _copyMessageIfMissing(best, message);
    }
    _mergeConversationParticipants(
      best,
      studentIds: open.linkedStudentIds,
      parentUsernames: open.parentParticipantUsernames,
      staffParticipantId: staffId,
      staffSubjectName: open.staffSubjectName,
    );
    return best;
  }

  bool _isWeakerDuplicateParentTeacherThread(Conversation conversation) {
    if (conversation.isGroup ||
        conversation.isBroadcast ||
        conversation.isStaffOnlyDirectThread) {
      return false;
    }
    final staffId = conversation.staffParticipantId?.trim();
    if (staffId == null || staffId.isEmpty) return false;
    final matches = _findParentTeacherThreads(
      staffParticipantId: staffId,
      studentIds: _conversationStudentIds(conversation),
      parentUsernames: conversation.parentParticipantUsernames,
    );
    if (matches.length < 2) return false;
    return matches.first.id != conversation.id;
  }

  String openOrCreateConversation({
    required String contactName,
    required String role,
    String? parentParticipantName,
    String? staffParticipantId,
    String? counterpartyStaffId,
    String? staffSubjectName,
    List<String>? linkedStudentIds,
    List<String>? parentParticipantUsernames,
  }) {
    final normalizedRole = role.trim().toLowerCase();
    final staffId = staffParticipantId?.trim();
    final peerStaffId = counterpartyStaffId?.trim();
    final hasStaffThread = staffId != null && staffId.isNotEmpty;
    final studentIds = _normalizeStudentIds(linkedStudentIds ?? const []);
    final parentUsernames =
        parentParticipantUsernames
            ?.map((u) => u.trim().toLowerCase())
            .where((u) => u.isNotEmpty)
            .toList() ??
        const <String>[];
    final isStaffToStaff =
        hasStaffThread &&
        peerStaffId != null &&
        peerStaffId.isNotEmpty &&
        (parentParticipantName == null ||
            parentParticipantName.trim().isEmpty) &&
        studentIds.isEmpty &&
        parentUsernames.isEmpty;

    if (hasStaffThread && !isStaffToStaff) {
      return _openOrCreateParentTeacherConversation(
        contactName: contactName,
        role: role,
        staffId: staffId,
        parentParticipantName: parentParticipantName,
        staffSubjectName: staffSubjectName,
        studentIds: studentIds,
        parentUsernames: parentUsernames,
      );
    }

    for (final conversation in _conversations) {
      if (conversation.isGroup || conversation.isBroadcast) continue;

      if (isStaffToStaff) {
        if (!_staffPeerPairMatches(conversation, staffId, peerStaffId)) {
          continue;
        }
        _mergeConversationParticipants(
          conversation,
          staffParticipantId: staffId,
          counterpartyStaffId: peerStaffId,
          staffSubjectName: staffSubjectName,
        );
        _canonicalizeStaffToStaffThread(conversation);
        return conversation.id;
      }

      if (parentParticipantName != null &&
          conversation.parentParticipantName?.trim().toLowerCase() ==
              parentParticipantName.trim().toLowerCase() &&
          conversation.role.trim().toLowerCase() == normalizedRole &&
          !hasStaffThread) {
        _mergeConversationParticipants(
          conversation,
          studentIds: studentIds,
          parentUsernames: parentUsernames,
          staffSubjectName: staffSubjectName,
        );
        return conversation.id;
      }

      if (conversation.name == contactName &&
          conversation.role.trim().toLowerCase() == normalizedRole &&
          !hasStaffThread) {
        _mergeConversationParticipants(
          conversation,
          studentIds: studentIds,
          parentUsernames: parentUsernames,
          staffSubjectName: staffSubjectName,
        );
        return conversation.id;
      }
    }

    final id = _deterministicDirectConversationId(
      contactName: contactName,
      staffParticipantId: staffId,
      counterpartyStaffId: peerStaffId,
      studentIds: studentIds,
      parentUsernames: parentUsernames,
      parentParticipantName: parentParticipantName,
    );
    final existingById = _conversations.indexWhere((c) => c.id == id);
    if (existingById >= 0) {
      _mergeConversationParticipants(
        _conversations[existingById],
        studentIds: studentIds,
        parentUsernames: parentUsernames,
        staffParticipantId: staffId,
        counterpartyStaffId: peerStaffId,
        staffSubjectName: staffSubjectName,
      );
      return id;
    }

    _conversations.insert(
      0,
      Conversation(
        id: id,
        name: contactName,
        role: role,
        messages: [],
        parentParticipantName: parentParticipantName?.trim(),
        staffParticipantId: staffId,
        counterpartyStaffId: peerStaffId,
        staffSubjectName: staffSubjectName?.trim(),
        linkedStudentIds: studentIds,
        parentParticipantUsernames: List.from(parentUsernames),
      ),
    );
    return id;
  }

  String _openOrCreateParentTeacherConversation({
    required String contactName,
    required String role,
    required String staffId,
    String? parentParticipantName,
    String? staffSubjectName,
    required List<String> studentIds,
    required List<String> parentUsernames,
  }) {
    var lookupStudents = List<String>.from(studentIds);
    if (lookupStudents.isEmpty &&
        parentParticipantName != null &&
        parentParticipantName.trim().isNotEmpty) {
      final recipient = MessagingAccessService.findParentRecipient(
        parentParticipantName,
        schoolId: AuthService.activeSchoolId,
      );
      lookupStudents = _normalizeStudentIds(recipient?.studentIds ?? const []);
    }

    final matches = _findParentTeacherThreads(
      staffParticipantId: staffId,
      studentIds: lookupStudents,
      parentUsernames: parentUsernames,
    );

    if (matches.isNotEmpty) {
      final match = matches.first;
      _mergeConversationParticipants(
        match,
        studentIds: lookupStudents,
        parentUsernames: parentUsernames,
        staffParticipantId: staffId,
        staffSubjectName: staffSubjectName,
      );
      for (final other in matches.skip(1)) {
        for (final message in other.messages) {
          _copyMessageIfMissing(match, message);
        }
        _mergeConversationParticipants(
          match,
          studentIds: other.linkedStudentIds,
          parentUsernames: other.parentParticipantUsernames,
        );
      }
      return match.id;
    }

    final threadStudent = _primaryStudentId(lookupStudents);
    final id = _deterministicDirectConversationId(
      contactName: contactName,
      staffParticipantId: staffId,
      studentIds: threadStudent == null ? const [] : [threadStudent],
      parentUsernames: parentUsernames,
      parentParticipantName: parentParticipantName,
    );
    final existingById = _conversations.indexWhere((c) => c.id == id);
    if (existingById >= 0) {
      _mergeConversationParticipants(
        _conversations[existingById],
        studentIds: lookupStudents,
        parentUsernames: parentUsernames,
        staffParticipantId: staffId,
        staffSubjectName: staffSubjectName,
      );
      return id;
    }

    final created = Conversation(
      id: id,
      name: contactName,
      role: role,
      messages: [],
      parentParticipantName: parentParticipantName?.trim(),
      staffParticipantId: staffId,
      staffSubjectName: staffSubjectName?.trim(),
      linkedStudentIds: lookupStudents,
      parentParticipantUsernames: List.from(parentUsernames),
    );
    _conversations.insert(0, created);
    return created.id;
  }

  void _mergeConversationParticipants(
    Conversation conversation, {
    List<String> studentIds = const [],
    List<String> parentUsernames = const [],
    String? staffParticipantId,
    String? counterpartyStaffId,
    String? staffSubjectName,
  }) {
    final mergedStudents = {
      ...conversation.linkedStudentIds,
      ...studentIds,
    }.toList();
    conversation.linkedStudentIds
      ..clear()
      ..addAll(mergedStudents);

    final mergedUsernames = {
      ...conversation.parentParticipantUsernames.map((u) => u.toLowerCase()),
      ...parentUsernames,
    }.toList();
    conversation.parentParticipantUsernames
      ..clear()
      ..addAll(mergedUsernames);

    final staffId = staffParticipantId?.trim();
    if (staffId != null &&
        staffId.isNotEmpty &&
        (conversation.staffParticipantId == null ||
            conversation.staffParticipantId!.trim().isEmpty)) {
      conversation.staffParticipantId = staffId;
    }

    final peerId = counterpartyStaffId?.trim();
    if (peerId != null &&
        peerId.isNotEmpty &&
        (conversation.counterpartyStaffId == null ||
            conversation.counterpartyStaffId!.trim().isEmpty)) {
      conversation.counterpartyStaffId = peerId;
    }

    final subject = staffSubjectName?.trim();
    if (subject != null &&
        subject.isNotEmpty &&
        (conversation.staffSubjectName == null ||
            conversation.staffSubjectName!.trim().isEmpty)) {
      conversation.staffSubjectName = subject;
    }
  }

  List<SchoolClass> getTeacherClasses([String? teacherId]) {
    final id =
        teacherId ?? AuthService.currentUser?.linkedTeacherId ?? 'TCH-1001';
    return getClassAssignmentsForTeacher(id)
        .map(
          (assignment) => SchoolClass(
            name: assignment.className,
            subject: assignment.subject?.trim().isNotEmpty == true
                ? assignment.subject!
                : (assignment.isHomeroom ? 'Homeroom' : 'Subject'),
            schedule: assignment.schedule,
            room: assignment.room,
            students: assignment.students
                .map(
                  (student) => Student(
                    name: student.name,
                    grade: student.grade,
                    parentName: student.parentName,
                  ),
                )
                .toList(),
          ),
        )
        .toList();
  }

  List<ClassAssignment> getClassAssignmentsForTeacher(String teacherId) {
    final id = teacherId.trim().toUpperCase();
    final teacher = TeacherRegistryService.instance.lookupById(id);
    if (teacher != null) {
      if (teacher.classAssignments.isNotEmpty) {
        return teacher.classAssignments
            .map(
              (assignment) => _classAssignmentForTeacher(teacher, assignment),
            )
            .toList();
      }
      final parsed = _parseAssignedClasses(teacher.assignedClass);
      if (parsed.isNotEmpty) {
        final hasHomeroom = teacher.roles.contains(
          TeacherStaffRole.homeroomTeacher,
        );
        final hasSubject = teacher.roles.contains(
          TeacherStaffRole.subjectTeacher,
        );
        return [
          for (var i = 0; i < parsed.length; i++)
            _classAssignmentForTeacher(
              teacher,
              TeacherClassAssignment(
                className: parsed[i],
                role: (i == 0 && hasHomeroom)
                    ? TeacherStaffRole.homeroomTeacher
                    : TeacherStaffRole.subjectTeacher,
              ),
              subjectOverride: hasSubject ? teacher.subject : null,
            ),
        ];
      }
    }

    final links = _teacherAssignments
        .where((link) => (link['teacherId'] as String).toUpperCase() == id)
        .toList();

    return links.map((link) {
      final className = link['className'] as String;
      final role = link['role'] as ClassTeacherRole;
      return ClassAssignment(
        className: className,
        role: role,
        subject: link['subject'] as String?,
        room: _classRooms[className] ?? '',
        schedule: _classSchedules[className] ?? '',
        students: getStudentsForClass(className),
        homeroomTeacherName: _homeroomTeacherNames[className],
      );
    }).toList();
  }

  ClassAssignment _classAssignmentForTeacher(
    AdminTeacherRecord teacher,
    TeacherClassAssignment assignment, {
    String? subjectOverride,
  }) {
    final className = assignment.className;
    _ensureClassShell(className);
    final isHomeroom = assignment.role == TeacherStaffRole.homeroomTeacher;
    if (isHomeroom) {
      _homeroomTeacherIds.putIfAbsent(className, () => teacher.teacherId);
      _homeroomTeacherNames.putIfAbsent(className, () => teacher.fullName);
    }
    return ClassAssignment(
      className: className,
      role: isHomeroom ? ClassTeacherRole.homeroom : ClassTeacherRole.subject,
      // Homeroom/ST is authority; subjects taught are independent.
      subject: _subjectLabelForAssignment(teacher, assignment, subjectOverride),
      room: _classRooms[className] ?? '',
      schedule: _classSchedules[className] ?? '',
      students: getStudentsForClass(className, schoolId: teacher.schoolId),
      homeroomTeacherName: _homeroomTeacherNames[className],
    );
  }

  String? _subjectLabelForAssignment(
    AdminTeacherRecord teacher,
    TeacherClassAssignment assignment,
    String? subjectOverride,
  ) {
    final slots = _subjectSlotsForAssignment(teacher, assignment);
    if (slots.isNotEmpty) {
      return slots.map((slot) => slot.subjectName).join(', ');
    }
    final fallback = subjectOverride ?? teacher.subject;
    return fallback.trim().isEmpty ? null : fallback;
  }

  List<ClassSubjectTeacher> getSubjectsForClass(String className) {
    final merged = <ClassSubjectTeacher>[];
    final seen = <String>{};
    for (final entry in _classSubjectTeachers.entries) {
      if (!_classNamesMatch(entry.key, className)) continue;
      for (final item in entry.value) {
        final key = '${item.teacherId}|${item.subject}';
        if (seen.add(key)) merged.add(item);
      }
    }
    return List.unmodifiable(merged);
  }

  List<StudentRef> getStudentsForClass(String className, {String? schoolId}) {
    final normalized = className.trim();
    final registryStudents = StudentRegistryService.instance.studentsForClass(
      normalized,
      schoolId: schoolId ?? AuthService.activeSchoolId,
    );
    final rosterCache = <StudentRef>[
      for (final entry in _classRosters.entries)
        if (_classNamesMatch(entry.key, normalized)) ...entry.value,
    ];

    if (registryStudents.isNotEmpty) {
      return registryStudents.map((record) {
        final ref = _studentRefFromRecord(record);
        for (final cached in rosterCache) {
          if (cached.registryStudentId?.toUpperCase() ==
                  record.studentId.toUpperCase() ||
              cached.name == record.fullName) {
            ref.photoPath ??= cached.photoPath ?? record.photoPath;
            break;
          }
        }
        ref.photoPath ??= record.photoPath;
        return ref;
      }).toList();
    }

    final sid = schoolId ?? AuthService.activeSchoolId;
    if (sid != null &&
        sid.trim().isNotEmpty &&
        StudentRegistryService.instance.studentsForSchool(sid).isNotEmpty) {
      return const [];
    }

    return List.unmodifiable(rosterCache);
  }

  List<String> getTeacherClassNames([String? teacherId]) {
    final id =
        teacherId ?? AuthService.currentUser?.linkedTeacherId ?? 'TCH-1001';
    return getClassAssignmentsForTeacher(id).map((a) => a.className).toList();
  }

  StudentRef? getStudentById(String studentId) {
    final id = studentId.trim();
    for (final roster in _classRosters.values) {
      for (final student in roster) {
        if (student.id == id ||
            student.registryStudentId?.toUpperCase() == id.toUpperCase()) {
          return student;
        }
      }
    }
    return null;
  }

  String? classNameForStudent(String studentId) {
    final db = SchoolDatabaseService.instance;
    if (db.isInitialized) {
      final fromDb = db.classNameForStudent(studentId);
      if (fromDb != null) return fromDb;
    }

    final normalized = studentId.trim().toUpperCase();
    for (final entry in _classRosters.entries) {
      if (entry.value.any(
        (student) =>
            student.id == studentId ||
            student.registryStudentId?.toUpperCase() == normalized,
      )) {
        return entry.key;
      }
    }
    final record = StudentRegistryService.instance.lookupById(studentId);
    return record?.className;
  }

  List<DailyActivityOption> getDailyActivityOptions() => [
    DailyActivityOption(id: 'great_day', label: 'He/She had a great day'),
    DailyActivityOption(
      id: 'fell_down',
      label: 'He/She fell down during play time today',
    ),
    DailyActivityOption(
      id: 'no_lunch',
      label: 'He/She did not finish snack/lunch',
    ),
    DailyActivityOption(
      id: 'was_sick',
      label: 'He/She was ill/sick at school today',
    ),
    DailyActivityOption(
      id: 'came_late',
      label: 'He/She came late to school today',
    ),
    DailyActivityOption(
      id: 'no_materials',
      label: 'He/She did not bring full school materials',
    ),
    DailyActivityOption(
      id: 'did_well_test',
      label: 'He/She did well on the test/exam',
    ),
    DailyActivityOption(
      id: 'no_homework',
      label: 'He/She did not finish homework yesterday',
    ),
    DailyActivityOption(
      id: 'extra_help',
      label: 'Please give extra help at home',
    ),
    DailyActivityOption(
      id: 'positive_behavior',
      label: 'Showed excellent behavior and teamwork',
    ),
    DailyActivityOption(
      id: 'needs_rest',
      label: 'Seemed tired — may need more rest at home',
    ),
  ];

  DailyActivityReport? getDailyActivityForStudent(
    String studentId,
    DateTime date, {
    String? studentName,
  }) {
    try {
      return _dailyActivities.firstWhere(
        (report) =>
            _dailyActivityMatchesStudent(
              report,
              studentId,
              studentName: studentName,
            ) &&
            report.date.year == date.year &&
            report.date.month == date.month &&
            report.date.day == date.day,
      );
    } catch (_) {
      return null;
    }
  }

  /// Canonical registry id (or roster slug) used to link teacher + parent views.
  String resolveDailyActivityStudentKey({
    required String studentId,
    String? studentName,
  }) {
    final trimmed = studentId.trim();
    if (trimmed.isEmpty && studentName != null) {
      return _canonicalStudentId(studentName: studentName) ?? studentName;
    }

    final byRegistry = StudentRegistryService.instance.lookupById(trimmed);
    if (byRegistry != null) return byRegistry.studentId;

    for (final roster in _classRosters.values) {
      for (final student in roster) {
        if (student.id == trimmed ||
            student.registryStudentId?.toUpperCase() == trimmed.toUpperCase() ||
            (studentName != null && student.name == studentName)) {
          return student.registryStudentId ?? student.id;
        }
      }
    }

    if (studentName != null) {
      final byName = StudentRegistryService.instance.lookupByName(studentName);
      if (byName != null) return byName.studentId;
      for (final roster in _classRosters.values) {
        for (final student in roster) {
          if (student.name == studentName) {
            return student.registryStudentId ?? student.id;
          }
        }
      }
    }

    try {
      final profile = _studentQrProfiles.firstWhere(
        (p) =>
            p.id == trimmed ||
            p.qrCode.toLowerCase() == trimmed.toLowerCase() ||
            (studentName != null && p.name == studentName),
      );
      final record = StudentRegistryService.instance.lookupByName(profile.name);
      return record?.studentId ?? profile.id;
    } catch (_) {}

    return trimmed;
  }

  bool parentCanAccessDailyActivity(String studentId, {String? studentName}) {
    if (AuthService.currentUser?.roleKey != AuthService.roleParent) return true;
    final key = resolveDailyActivityStudentKey(
      studentId: studentId,
      studentName: studentName,
    );
    final linked = AuthService.activeLinkedStudentIds()
        .map((id) => id.trim().toUpperCase())
        .toSet();
    return linked.contains(key.toUpperCase());
  }

  List<DailyActivityReport> dailyActivitiesSnapshot() =>
      List.unmodifiable(_dailyActivities);

  void applyPersistedDailyActivities(List<DailyActivityReport> reports) {
    for (final persisted in reports) {
      final canonicalId = resolveDailyActivityStudentKey(
        studentId: persisted.studentId,
        studentName: persisted.studentName,
      );
      final normalized = DailyActivityReport(
        id: persisted.id,
        studentId: canonicalId,
        studentName: persisted.studentName,
        className: persisted.className,
        date: persisted.date,
        selectedOptionIds: List<String>.from(persisted.selectedOptionIds),
        teacherComment: persisted.teacherComment,
        teacherName: persisted.teacherName,
        parentComment: persisted.parentComment,
        parentSeenAt: persisted.parentSeenAt,
        parentSeenBy: persisted.parentSeenBy,
      );

      final index = _dailyActivities.indexWhere(
        (item) =>
            _dailyActivityMatchesStudent(
              item,
              normalized.studentId,
              studentName: normalized.studentName,
            ) &&
            item.date.year == normalized.date.year &&
            item.date.month == normalized.date.month &&
            item.date.day == normalized.date.day,
      );
      if (index >= 0) {
        _dailyActivities[index] = normalized;
      } else {
        _dailyActivities.add(normalized);
        final key = _dailyActivityNotifyKey(
          normalized.studentId,
          normalized.date,
        );
        final shouldNotify =
            _dailyActivityApplyPrimed &&
            !_notifiedDailyActivityKeys.contains(key) &&
            !_currentUserAuthoredName(normalized.teacherName);
        _notifiedDailyActivityKeys.add(key);
        if (shouldNotify) {
          _notifyParentForDailyActivity(
            studentId: normalized.studentId,
            studentName: normalized.studentName,
            className: normalized.className,
            teacherName: normalized.teacherName,
          );
        }
      }

      final numeric = RegExp(r'act-(\d+)').firstMatch(normalized.id);
      if (numeric != null) {
        final value = int.tryParse(numeric.group(1)!);
        if (value != null && value >= _nextActivityId) {
          _nextActivityId = value + 1;
        }
      }
    }
    _dailyActivityApplyPrimed = true;
  }

  String _dailyActivityNotifyKey(String studentId, DateTime date) =>
      '${studentId.trim().toUpperCase()}|${date.year}-${date.month}-${date.day}';

  bool _currentUserAuthoredName(String authorName) {
    final user = AuthService.currentUser;
    if (user == null) return false;
    final from = authorName.trim().toLowerCase();
    if (from.isEmpty) return false;
    final fullName = (user.fullName ?? '').trim().toLowerCase();
    if (fullName.isNotEmpty && fullName == from) return true;
    return user.username.trim().toLowerCase() == from;
  }

  bool _dailyActivityMatchesStudent(
    DailyActivityReport report,
    String studentId, {
    String? studentName,
  }) {
    final queryKey = resolveDailyActivityStudentKey(
      studentId: studentId,
      studentName: studentName ?? report.studentName,
    );
    final reportKey = resolveDailyActivityStudentKey(
      studentId: report.studentId,
      studentName: report.studentName,
    );
    if (queryKey.toUpperCase() == reportKey.toUpperCase()) return true;
    if (studentName != null && report.studentName == studentName) return true;
    return report.studentId.toUpperCase() == studentId.trim().toUpperCase();
  }

  String? _canonicalStudentId({String? studentId, String? studentName}) {
    if (studentId != null && studentId.trim().isNotEmpty) {
      return resolveDailyActivityStudentKey(
        studentId: studentId,
        studentName: studentName,
      );
    }
    if (studentName != null) {
      return resolveDailyActivityStudentKey(
        studentId: '',
        studentName: studentName,
      );
    }
    return null;
  }

  List<DailyActivityReport> getDailyActivitiesForClass(String className) {
    return _dailyActivities
        .where((report) => _classNamesMatch(report.className, className))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  void saveDailyActivity({
    required String studentId,
    required String studentName,
    required String className,
    required DateTime date,
    required List<String> selectedOptionIds,
    required String teacherComment,
    required String teacherName,
  }) {
    final canonicalId = resolveDailyActivityStudentKey(
      studentId: studentId,
      studentName: studentName,
    );
    final existing = getDailyActivityForStudent(
      canonicalId,
      date,
      studentName: studentName,
    );
    if (existing != null) {
      existing.selectedOptionIds.clear();
      existing.selectedOptionIds.addAll(selectedOptionIds);
      existing.teacherComment = teacherComment;
    } else {
      _dailyActivities.insert(
        0,
        DailyActivityReport(
          id: 'act-${_nextActivityId++}',
          studentId: canonicalId,
          studentName: studentName,
          className: className,
          date: date,
          selectedOptionIds: List<String>.from(selectedOptionIds),
          teacherComment: teacherComment,
          teacherName: teacherName,
        ),
      );
    }

    _notifiedDailyActivityKeys.add(_dailyActivityNotifyKey(canonicalId, date));
    _notifyParentForDailyActivity(
      studentId: canonicalId,
      studentName: studentName,
      className: className,
      teacherName: teacherName,
    );
    _persistDailyActivities();
  }

  void markDailyActivitySeen({
    required String reportId,
    required String parentName,
    String? parentComment,
  }) {
    final report = _dailyActivities.cast<DailyActivityReport?>().firstWhere(
      (item) => item!.id == reportId,
      orElse: () => null,
    );
    if (report == null) return;
    if (!parentCanAccessDailyActivity(
      report.studentId,
      studentName: report.studentName,
    )) {
      return;
    }

    report.parentSeenAt = DateTime.now();
    report.parentSeenBy = parentName;
    if (parentComment != null && parentComment.trim().isNotEmpty) {
      report.parentComment = parentComment.trim();
    }

    NotificationService.instance.push(
      title: 'Parent viewed daily report',
      body:
          '$parentName viewed the daily activity report for ${report.studentName}.',
      type: NotificationType.dailyActivitySeen,
      fromRole: AuthService.roleParent,
      fromName: parentName,
      recipientRole: AuthService.roleTeacher,
      targetStudentId: report.studentId,
    );
    _persistDailyActivities();
  }

  void _notifyParentForDailyActivity({
    required String studentId,
    required String studentName,
    required String className,
    required String teacherName,
  }) {
    _notifyParentTeacherAdmin(
      title: 'Daily activity report',
      body: '$teacherName posted today\'s activities for $studentName.',
      type: NotificationType.dailyActivity,
      fromRole: AuthService.roleTeacher,
      fromName: teacherName,
      targetClassName: className,
      targetStudentId: studentId,
    );
  }

  void _persistDailyActivities() {
    DailyActivityPersistenceService.instance.saveFromService();
  }

  List<String> homeworkClassOptionsForViewer() {
    return {
      ...getChildren().map((child) => child.className),
      ...AuthService.accessClassNamesForSync(),
    }.where((name) => name.trim().isNotEmpty).toSet().toList();
  }

  List<HomeworkItem> getHomeworkForParent() {
    final classes = homeworkClassOptionsForViewer().toSet();
    return homeworkForSchool()
        .where(
          (item) => classes.any((c) => _classNamesMatch(c, item.className)),
        )
        .toList()
      ..sort((a, b) => b.postedAt.compareTo(a.postedAt));
  }

  List<HomeworkItem> getHomeworkForClass(String className) {
    return homeworkForSchool()
        .where((item) => _classNamesMatch(className, item.className))
        .toList()
      ..sort((a, b) => b.postedAt.compareTo(a.postedAt));
  }

  List<HomeworkItem> getHomeworkForTeacher(String teacherId) {
    final classNames = getTeacherClassNames(teacherId);
    return homeworkForSchool()
        .where(
          (item) => classNames.any((c) => _classNamesMatch(c, item.className)),
        )
        .toList()
      ..sort((a, b) => b.postedAt.compareTo(a.postedAt));
  }

  List<HomeworkItem> homeworkSnapshot() => List.unmodifiable(_homework);

  /// Homework the signed-in school may see. Other schools' posts stay hidden.
  List<HomeworkItem> homeworkForSchool([String? schoolId]) {
    final sid = (schoolId ?? AuthService.activeSchoolId ?? '')
        .trim()
        .toUpperCase();
    final items = _homework.where(
      (item) => _homeworkBelongsToSchool(item, sid),
    );
    return List.unmodifiable(items);
  }

  bool _homeworkBelongsToSchool(HomeworkItem item, String schoolId) {
    if (schoolId.isEmpty) return true;
    // A school created today must not show June/July posts from another campus.
    if (_postedBeforeSchoolOpened(item, schoolId)) return false;

    final itemSchool = (item.schoolId ?? '').trim().toUpperCase();
    if (itemSchool.isNotEmpty) return itemSchool == schoolId;

    // Old rows with no school id: keep only if this school's teacher/admin
    // posted them. Matching Grade 1A is not enough — many schools share names.
    return _homeworkAuthorBelongsToSchool(item, schoolId);
  }

  bool _postedBeforeSchoolOpened(HomeworkItem item, String schoolId) {
    return _dateBeforeSchoolOpened(item.postedAt, schoolId);
  }

  bool _dateBeforeSchoolOpened(DateTime at, String schoolId) {
    final opened = SchoolRegistryService.instance
        .lookup(schoolId)
        ?.registeredAt;
    if (opened == null) return false;
    final posted = DateTime(at.year, at.month, at.day);
    final start = DateTime(opened.year, opened.month, opened.day);
    return posted.isBefore(start);
  }

  bool _homeworkAuthorBelongsToSchool(HomeworkItem item, String schoolId) {
    final tid = item.teacherId.trim();
    final name = item.teacherName.trim().toLowerCase();
    for (final teacher in TeacherRegistryService.instance.teachersForSchool(
      schoolId,
    )) {
      if (tid.isNotEmpty) {
        if (teacher.teacherId.toUpperCase() == tid.toUpperCase()) return true;
        if (StaffMemberOption.idsEqual(
          StaffMemberOption.teacherKey(teacher.teacherId),
          tid,
        )) {
          return true;
        }
        final login = (teacher.loginUsername ?? '').trim();
        if (login.isNotEmpty && login.toLowerCase() == tid.toLowerCase()) {
          return true;
        }
      }
      if (name.isNotEmpty && teacher.fullName.trim().toLowerCase() == name) {
        return true;
      }
    }
    final user = AuthService.currentUser;
    if (user != null &&
        (user.schoolId ?? '').trim().toUpperCase() == schoolId) {
      if (tid.isNotEmpty &&
          user.username.trim().toLowerCase() == tid.toLowerCase()) {
        return true;
      }
      final fullName = (user.fullName ?? '').trim().toLowerCase();
      if (name.isNotEmpty && fullName == name) return true;
    }
    return false;
  }

  void applyPersistedHomework(List<HomeworkItem> items) {
    for (final persisted in items) {
      final normalized = HomeworkItem(
        id: persisted.id,
        className: _canonicalClassName(persisted.className),
        subject: persisted.subject,
        description: persisted.description,
        teacherName: persisted.teacherName,
        teacherId: persisted.teacherId,
        schoolId: persisted.schoolId,
        postedAt: persisted.postedAt,
        subjectId: persisted.subjectId,
        teachingSlotId: persisted.teachingSlotId,
        dueDate: persisted.dueDate,
        title: persisted.title,
        taskType: persisted.taskType,
        learningObjective: persisted.learningObjective,
        successCriteria: persisted.successCriteria,
        estimatedMinutes: persisted.estimatedMinutes,
        submissionMethod: persisted.submissionMethod,
        resources: persisted.resources,
        supportNote: persisted.supportNote,
        extensionNote: persisted.extensionNote,
        maxScore: persisted.maxScore,
        attachmentPaths: List<String>.from(persisted.attachmentPaths),
        studentWorksheetPaths: persisted.studentWorksheetPaths.map(
          (key, value) => MapEntry(key, List<String>.from(value)),
        ),
        studentScores: Map<String, double>.from(persisted.studentScores),
        teacherComments: Map<String, String>.from(persisted.teacherComments),
        dueReminderSent: persisted.dueReminderSent,
        overdueReminderSent: persisted.overdueReminderSent,
      );

      final index = _homework.indexWhere((item) => item.id == normalized.id);
      if (index >= 0) {
        _homework[index] = normalized;
      } else {
        _homework.add(normalized);
        final recent =
            DateTime.now().difference(normalized.postedAt).abs() <=
            const Duration(minutes: 30);
        final shouldNotify =
            _homeworkApplyPrimed &&
            recent &&
            !_notifiedHomeworkIds.contains(normalized.id) &&
            !_isCurrentUserHomeworkAuthor(normalized);
        _notifiedHomeworkIds.add(normalized.id);
        if (shouldNotify) {
          _notifyParentsInClass(
            className: normalized.className,
            title: 'New homework — ${normalized.subject}',
            body: '${normalized.teacherName}: ${normalized.description}',
            type: NotificationType.homework,
            fromRole: AuthService.roleTeacher,
            fromName: normalized.teacherName,
          );
        }
      }

      final numeric = RegExp(r'hw-(\d+)').firstMatch(normalized.id);
      if (numeric != null) {
        final value = int.tryParse(numeric.group(1)!);
        if (value != null && value >= _nextHomeworkId) {
          _nextHomeworkId = value + 1;
        }
      }
    }
    _homeworkApplyPrimed = true;
  }

  bool _isCurrentUserHomeworkAuthor(HomeworkItem item) {
    if (_currentUserAuthoredName(item.teacherName)) return true;
    final user = AuthService.currentUser;
    if (user == null) return false;
    final tid = item.teacherId.trim().toLowerCase();
    if (tid.isEmpty) return false;
    if (tid == user.username.trim().toLowerCase()) return true;
    final teacherKey = user.linkedTeacherId?.trim().toLowerCase() ?? '';
    return teacherKey.isNotEmpty &&
        (tid == teacherKey || tid == 'teacher:$teacherKey');
  }

  void addHomework({
    required String className,
    required String subject,
    required String description,
    required String teacherName,
    required String teacherId,
    String? subjectId,
    String? teachingSlotId,
    DateTime? dueDate,
    List<String> attachmentPaths = const [],
    String title = '',
    String taskType = '',
    String learningObjective = '',
    String successCriteria = '',
    int? estimatedMinutes,
    String submissionMethod = '',
    String resources = '',
    String supportNote = '',
    String extensionNote = '',
    double maxScore = 100,
  }) {
    final canonicalClass = _canonicalClassName(className);
    final schoolId = (AuthService.activeSchoolId ?? '').trim().toUpperCase();
    final headline = title.trim().isNotEmpty
        ? title.trim()
        : description.trim();
    _homework.insert(
      0,
      HomeworkItem(
        id: 'hw-${_nextHomeworkId++}',
        className: canonicalClass,
        subject: subject,
        description: description.trim(),
        teacherName: teacherName,
        teacherId: teacherId,
        schoolId: schoolId.isEmpty ? null : schoolId,
        postedAt: DateTime.now(),
        subjectId: subjectId,
        teachingSlotId: teachingSlotId,
        dueDate: dueDate,
        attachmentPaths: List.from(attachmentPaths),
        title: title.trim(),
        taskType: taskType.trim(),
        learningObjective: learningObjective.trim(),
        successCriteria: successCriteria.trim(),
        estimatedMinutes: estimatedMinutes,
        submissionMethod: submissionMethod.trim(),
        resources: resources.trim(),
        supportNote: supportNote.trim(),
        extensionNote: extensionNote.trim(),
        maxScore: maxScore <= 0 ? 100 : maxScore,
      ),
    );
    SchoolContentSyncService.instance.markDataChanged();

    _notifiedHomeworkIds.add(_homework.first.id);
    _notifyParentsInClass(
      className: canonicalClass,
      title: 'New homework — $subject',
      body: '$teacherName: $headline',
      type: NotificationType.homework,
      fromRole: AuthService.roleTeacher,
      fromName: teacherName,
    );
    _persistHomework();
  }

  bool updateHomework({
    required String id,
    required String description,
    List<String>? attachmentPaths,
    DateTime? dueDate,
    bool clearDueDate = false,
    String? title,
    String? taskType,
    String? learningObjective,
    String? successCriteria,
    int? estimatedMinutes,
    bool updateEstimatedMinutes = false,
    String? submissionMethod,
    String? resources,
    String? supportNote,
    String? extensionNote,
    double? maxScore,
  }) {
    try {
      final item = _homework.firstWhere((hw) => hw.id == id);
      item.description = description.trim();
      if (title != null) item.title = title.trim();
      if (taskType != null) item.taskType = taskType.trim();
      if (learningObjective != null) {
        item.learningObjective = learningObjective.trim();
      }
      if (successCriteria != null) {
        item.successCriteria = successCriteria.trim();
      }
      if (updateEstimatedMinutes) item.estimatedMinutes = estimatedMinutes;
      if (submissionMethod != null) {
        item.submissionMethod = submissionMethod.trim();
      }
      if (resources != null) item.resources = resources.trim();
      if (supportNote != null) item.supportNote = supportNote.trim();
      if (extensionNote != null) item.extensionNote = extensionNote.trim();
      if (maxScore != null) item.maxScore = maxScore <= 0 ? 100 : maxScore;
      if (clearDueDate) {
        item.dueDate = null;
      } else if (dueDate != null) {
        if (item.dueDate != dueDate) {
          item.dueReminderSent = false;
          item.overdueReminderSent = false;
        }
        item.dueDate = dueDate;
      }
      if (attachmentPaths != null) {
        item.attachmentPaths
          ..clear()
          ..addAll(attachmentPaths);
      }
      SchoolContentSyncService.instance.markDataChanged();
      _persistHomework();
      return true;
    } catch (_) {
      return false;
    }
  }

  HomeworkItem? homeworkById(String id) {
    try {
      return _homework.firstWhere((hw) => hw.id == id);
    } catch (_) {
      return null;
    }
  }

  bool recordHomeworkScore({
    required String homeworkId,
    required String studentId,
    required double score,
  }) {
    final item = homeworkById(homeworkId);
    if (item == null) return false;
    item.studentScores[studentId.trim().toUpperCase()] = score
        .clamp(0, item.scoreCap)
        .toDouble();
    _persistHomework();
    return true;
  }

  bool commentOnHomework({
    required String homeworkId,
    required String studentId,
    required String comment,
  }) {
    final item = homeworkById(homeworkId);
    if (item == null) return false;
    final key = studentId.trim().toUpperCase();
    final text = comment.trim();
    if (text.isEmpty) {
      item.teacherComments.remove(key);
    } else {
      item.teacherComments[key] = text;
      final student = StudentRegistryService.instance.lookupAnyById(key);
      NotificationService.instance.push(
        title: 'Homework comment — ${item.subject}',
        body: '${item.teacherName}: $text',
        type: NotificationType.homework,
        fromRole: AuthService.roleTeacher,
        fromName: item.teacherName,
        recipientRole: AuthService.roleParent,
        targetStudentId: key,
        targetClassName: item.className,
      );
      if (student != null) {
        NotificationService.instance.push(
          title: 'Homework comment — ${item.subject}',
          body: '${item.teacherName}: $text',
          type: NotificationType.homework,
          fromRole: AuthService.roleTeacher,
          fromName: item.teacherName,
          recipientRole: AuthService.roleStudent,
          targetStudentId: key,
          targetClassName: item.className,
        );
      }
    }
    _persistHomework();
    return true;
  }

  bool pushHomeworkScoreToMarkbook({
    required String homeworkId,
    required String studentId,
    String? teacherId,
  }) {
    final item = homeworkById(homeworkId);
    if (item == null) return false;
    final key = studentId.trim().toUpperCase();
    final score = item.studentScores[key];
    if (score == null) return false;
    final student = StudentRegistryService.instance.lookupAnyById(key);
    final studentName = student?.fullName ?? key;
    final data = this;
    data.addSubjectToGradeReport(
      studentName: studentName,
      className: item.className,
      subject: item.subject,
      teacherId: teacherId ?? item.teacherId,
    );
    SubjectGrade? grade;
    final report = data.getGradeReportForStudent(studentName);
    if (report != null) {
      for (final row in report.subjects) {
        if (row.subject == item.subject) {
          grade = row;
          break;
        }
      }
    }
    if (grade == null || !grade.canTeacherEdit) return false;
    final marks = MarkbookService.instance.marksForSubject(grade);
    const category = 'homework';
    final next = [
      for (final mark in marks)
        AssessmentMark(
          categoryId: mark.categoryId,
          label: mark.label,
          weightPercent: mark.weightPercent,
          score: mark.categoryId == category ? score : mark.score,
          maxScore: mark.maxScore,
          enteredAt: mark.categoryId == category
              ? DateTime.now()
              : mark.enteredAt,
        ),
    ];
    if (!next.any((m) => m.categoryId == category)) {
      next.add(
        AssessmentMark(
          categoryId: category,
          label: 'Homework',
          weightPercent: 10,
          score: score,
          enteredAt: DateTime.now(),
        ),
      );
    }
    return data.updateSubjectGrade(
      studentName: studentName,
      className: item.className,
      subject: item.subject,
      score: MarkbookMath.weightedPercentage(
        next,
        missingCountsAsZero: MarkbookService.instance
            .settingsForSchool()
            .missingCountsAsZero,
      ),
      assessments: next,
      enteredByTeacherId: teacherId ?? item.teacherId,
    );
  }

  int publishHomeworkReminders({DateTime? now}) {
    final stamp = now ?? DateTime.now();
    final today = DateTime(stamp.year, stamp.month, stamp.day);
    var count = 0;
    for (final item in _homework) {
      final due = item.dueDate;
      if (due == null) continue;
      final dueDay = DateTime(due.year, due.month, due.day);
      final days = dueDay.difference(today).inDays;
      if (!item.dueReminderSent && days >= 0 && days <= 1) {
        _notifyParentsInClass(
          className: item.className,
          title: days == 0
              ? 'Homework due today — ${item.subject}'
              : 'Homework due tomorrow — ${item.subject}',
          body: '${item.teacherName}: ${item.description}',
          type: NotificationType.homework,
          fromRole: AuthService.roleTeacher,
          fromName: item.teacherName,
        );
        item.dueReminderSent = true;
        count++;
      }
      if (!item.overdueReminderSent && dueDay.isBefore(today)) {
        _notifyParentsInClass(
          className: item.className,
          title: 'Homework overdue — ${item.subject}',
          body: '${item.teacherName}: ${item.description}',
          type: NotificationType.homework,
          fromRole: AuthService.roleTeacher,
          fromName: item.teacherName,
        );
        item.overdueReminderSent = true;
        count++;
      }
    }
    if (count > 0) _persistHomework();
    return count;
  }

  List<String> studentWorksheetsFor({
    required String homeworkId,
    required String studentId,
  }) {
    try {
      final item = _homework.firstWhere((hw) => hw.id == homeworkId);
      return item.worksheetsForStudent(studentId);
    } catch (_) {
      return const [];
    }
  }

  bool addStudentWorksheets({
    required String homeworkId,
    required String studentId,
    required List<String> paths,
  }) {
    if (paths.isEmpty) return false;
    try {
      final item = _homework.firstWhere((hw) => hw.id == homeworkId);
      final key = studentId.trim().toUpperCase();
      final existing = item.studentWorksheetPaths[key] ?? <String>[];
      item.studentWorksheetPaths[key] = [...existing, ...paths];
      final student = StudentRegistryService.instance.lookupAnyById(key);
      NotificationService.instance.push(
        title: 'Homework submitted — ${item.subject}',
        body:
            '${student?.fullName ?? key} uploaded work for ${item.className}.',
        type: NotificationType.homework,
        fromRole: AuthService.roleStudent,
        fromName: student?.fullName ?? key,
        recipientRole: AuthService.roleTeacher,
        recipientStaffId: item.teacherId,
        recipientUsername: item.teacherId,
        targetClassName: item.className,
      );
      _persistHomework();
      return true;
    } catch (_) {
      return false;
    }
  }

  bool removeStudentWorksheet({
    required String homeworkId,
    required String studentId,
    required String path,
  }) {
    try {
      final item = _homework.firstWhere((hw) => hw.id == homeworkId);
      final key = studentId.trim().toUpperCase();
      final existing = List<String>.from(item.studentWorksheetPaths[key] ?? []);
      existing.remove(path);
      if (existing.isEmpty) {
        item.studentWorksheetPaths.remove(key);
      } else {
        item.studentWorksheetPaths[key] = existing;
      }
      _persistHomework();
      return true;
    } catch (_) {
      return false;
    }
  }

  void _persistHomework() {
    unawaited(_saveHomeworkBestEffort());
  }

  Future<void> _saveHomeworkBestEffort() async {
    try {
      await HomeworkPersistenceService.instance.saveFromService();
    } catch (_) {}
  }

  List<LearningMaterialItem> getLearningMaterialsForClass(String className) {
    return learningMaterialsForSchool()
        .where((item) => _classNamesMatch(item.className, className))
        .toList()
      ..sort((a, b) => b.postedAt.compareTo(a.postedAt));
  }

  List<LearningMaterialItem> getLearningMaterialsForParent() {
    final classNames = getChildren().map((child) => child.className).toSet();
    return learningMaterialsForSchool()
        .where(
          (item) => classNames.any((c) => _classNamesMatch(c, item.className)),
        )
        .toList()
      ..sort((a, b) => b.postedAt.compareTo(a.postedAt));
  }

  List<LearningMaterialItem> learningMaterialsSnapshot() =>
      List.unmodifiable(_learningMaterials);

  /// Books this school may show. Sample catalog and other campuses stay hidden.
  List<LearningMaterialItem> learningMaterialsForSchool([String? schoolId]) {
    final sid = (schoolId ?? AuthService.activeSchoolId ?? '')
        .trim()
        .toUpperCase();
    return List.unmodifiable(
      _learningMaterials.where(
        (item) => _learningMaterialBelongsToSchool(item, sid),
      ),
    );
  }

  bool _learningMaterialBelongsToSchool(
    LearningMaterialItem item,
    String schoolId,
  ) {
    if (schoolId.isEmpty) return false;
    if (DemoContent.isRealSchool(schoolId) &&
        DemoContent.isSampleLearningMaterial(
          id: item.id,
          bookName: item.bookName,
          teacherId: item.teacherId,
          teacherName: item.teacherName,
        )) {
      return false;
    }
    if (_dateBeforeSchoolOpened(item.postedAt, schoolId)) return false;
    return schoolRecordMatchesViewer(item.schoolId, viewerSchoolId: schoolId);
  }

  void applyPersistedLearningMaterials(List<LearningMaterialItem> items) {
    for (final persisted in items) {
      final normalized = LearningMaterialItem(
        id: persisted.id,
        className: _canonicalClassName(persisted.className),
        subject: persisted.subject,
        bookName: persisted.bookName,
        materialName: persisted.materialName,
        filePath: persisted.filePath,
        teacherId: persisted.teacherId,
        teacherName: persisted.teacherName,
        postedAt: persisted.postedAt,
        subjectId: persisted.subjectId,
        teachingSlotId: persisted.teachingSlotId,
        isFree: persisted.isFree,
        price: persisted.price,
        schoolId: persisted.schoolId,
      );

      final index = _learningMaterials.indexWhere(
        (item) => item.id == normalized.id,
      );
      if (index >= 0) {
        _learningMaterials[index] = normalized;
      } else {
        _learningMaterials.add(normalized);
      }

      final numeric = RegExp(r'lm-(\d+)').firstMatch(normalized.id);
      if (numeric != null) {
        final value = int.tryParse(numeric.group(1)!);
        if (value != null && value >= _nextLearningMaterialId) {
          _nextLearningMaterialId = value + 1;
        }
      }
    }
  }

  void addLearningMaterial({
    required String className,
    required String subject,
    required String bookName,
    required String materialName,
    required String filePath,
    required String teacherName,
    required String teacherId,
    String? subjectId,
    String? teachingSlotId,
    bool isFree = true,
    double? price,
  }) {
    _learningMaterials.insert(
      0,
      LearningMaterialItem(
        id: 'lm-${_nextLearningMaterialId++}',
        className: _canonicalClassName(className),
        subject: subject.trim(),
        bookName: bookName.trim(),
        materialName: materialName.trim(),
        filePath: filePath,
        teacherName: teacherName,
        teacherId: teacherId,
        postedAt: DateTime.now(),
        subjectId: subjectId,
        teachingSlotId: teachingSlotId,
        isFree: isFree,
        price: isFree ? null : price,
        schoolId: AuthService.activeSchoolId,
      ),
    );
    _persistLearningMaterials();
  }

  bool updateLearningMaterial({
    required String id,
    required String bookName,
    required String materialName,
    String? filePath,
    bool? isFree,
    double? price,
  }) {
    try {
      final item = _learningMaterials.firstWhere((entry) => entry.id == id);
      item.bookName = bookName.trim();
      item.materialName = materialName.trim();
      if (filePath != null && filePath.trim().isNotEmpty) {
        item.filePath = filePath.trim();
      }
      if (isFree != null) {
        item.isFree = isFree;
        item.price = isFree ? null : price;
      }
      _persistLearningMaterials();
      return true;
    } catch (_) {
      return false;
    }
  }

  bool deleteLearningMaterial(String id) {
    final index = _learningMaterials.indexWhere((item) => item.id == id);
    if (index < 0) return false;
    _learningMaterials.removeAt(index);
    _persistLearningMaterials();
    unawaited(LearningMaterialsPersistenceService.instance.deleteFromCloud(id));
    return true;
  }

  void _persistLearningMaterials() {
    LearningMaterialsPersistenceService.instance.saveFromService();
  }

  String _canonicalClassName(String className) {
    final parts = StudentRegistryService.parseClassNameParts(className);
    if (parts != null) {
      return StudentRegistryService.buildClassName(parts.grade, parts.section);
    }
    return className.trim().replaceAll(RegExp(r'\s+'), ' ');
  }

  bool _classNamesMatch(String a, String b) {
    return StudentRegistryService.classNamesMatch(a, b);
  }

  bool _gradeReportMatches(
    StudentGradeReport report,
    String studentName,
    String className,
  ) {
    return report.studentName == studentName &&
        _classNamesMatch(report.className, className);
  }

  bool _gradeReportIdsMatch(String? left, String? right) {
    final a = left?.trim();
    final b = right?.trim();
    if (a == null || a.isEmpty || b == null || b.isEmpty) return false;
    return a.toUpperCase() == b.toUpperCase();
  }

  bool _gradeReportNamesMatch(String left, String right) {
    return left.trim().toLowerCase() == right.trim().toLowerCase();
  }

  bool _gradeReportMatchesRosterStudent(
    StudentGradeReport report, {
    required String studentName,
    String? studentId,
  }) {
    final reportId = report.studentId?.trim();
    if (reportId != null && reportId.isNotEmpty) {
      if (!_gradeReportIdsMatch(reportId, studentId)) return false;
      final reportName = report.studentName.trim().toLowerCase();
      final rosterName = studentName.trim().toLowerCase();
      if (reportName.isEmpty || rosterName.isEmpty) return true;
      return reportName == rosterName;
    }
    return _gradeReportNamesMatch(report.studentName, studentName);
  }

  bool _gradeReportOnActiveSchool(StudentGradeReport report) {
    return _gradeReportVisibleOnSchool(report, AuthService.activeSchoolId);
  }

  bool _gradeReportVisibleOnSchool(
    StudentGradeReport report,
    String? schoolId,
  ) {
    final sid = (schoolId ?? '').trim().toUpperCase();
    if (sid.isEmpty) return false;
    if (DemoContent.isRealSchool(sid) &&
        DemoContent.isSampleGradeReport(
          studentName: report.studentName,
          studentId: report.studentId,
        )) {
      return false;
    }
    return _studentForAdminGradeQueue(report, schoolId: sid) != null;
  }

  StudentGradeReport? _findGradeReport({
    required String studentName,
    required String className,
    String? term,
    String? academicYear,
  }) {
    final matches = _gradeReports.where(
      (item) => _gradeReportMatches(item, studentName, className),
    );
    final wantTerm = (term ?? '').trim().toLowerCase();
    final wantYear = (academicYear ?? '').trim().toLowerCase();
    if (wantTerm.isNotEmpty) {
      for (final item in matches) {
        if (item.term.trim().toLowerCase() != wantTerm) continue;
        if (wantYear.isNotEmpty &&
            (item.academicYear ?? '').trim().toLowerCase() != wantYear) {
          continue;
        }
        return item;
      }
      return null;
    }
    return matches.isEmpty ? null : matches.first;
  }

  /// Opens or creates a term/year report without merging into another term.
  StudentGradeReport openTermGradeReport({
    required String studentName,
    required String className,
    required String term,
    String? academicYear,
  }) {
    final canonicalClass = _canonicalClassName(className);
    final existing = _findGradeReport(
      studentName: studentName,
      className: canonicalClass,
      term: term,
      academicYear: academicYear,
    );
    if (existing != null) return existing;
    final created = StudentGradeReport(
      studentName: studentName,
      className: canonicalClass,
      term: term.trim().isEmpty ? 'Term 1' : term.trim(),
      academicYear: academicYear?.trim().isEmpty == true
          ? null
          : academicYear?.trim(),
      subjects: [],
      studentId:
          _studentIdForGrade(
            studentName: studentName,
            className: canonicalClass,
          ) ??
          StudentRegistryService.instance.lookupByName(studentName)?.studentId,
    );
    _gradeReports.add(created);
    _persistGradeReports();
    return created;
  }

  SubjectGrade? _findSubjectGrade({
    required String studentName,
    required String className,
    required String subject,
  }) {
    final report = _findGradeReport(
      studentName: studentName,
      className: className,
    );
    if (report == null) return null;
    try {
      return report.subjects.firstWhere((item) => item.subject == subject);
    } catch (_) {
      return null;
    }
  }

  List<GalleryPost> getGalleryForClass(String className) {
    return galleryForSchool()
        .where((post) => _classNamesMatch(post.className, className))
        .toList()
      ..sort((a, b) => b.postedAt.compareTo(a.postedAt));
  }

  List<String> galleryClassOptionsForViewer() {
    ensureLinkedChildrenVisible();
    return {
      ...getChildren().map((child) => child.className),
      ...AuthService.accessClassNamesForSync(),
      ..._linkedStudentClassNames(),
    }.where((name) => name.trim().isNotEmpty).toSet().toList();
  }

  List<String> _linkedStudentClassNames() {
    final names = <String>{};
    for (final id in AuthService.activeLinkedStudentIds()) {
      final student =
          StudentRegistryService.instance.lookupById(id) ??
          StudentRegistryService.instance.lookupAnyById(id);
      final className = student?.className.trim() ?? '';
      if (className.isNotEmpty) names.add(className);
    }
    final studentId = AuthService.currentUser?.linkedStudentId?.trim();
    if (studentId != null && studentId.isNotEmpty) {
      final student = StudentRegistryService.instance.lookupAnyById(studentId);
      final className = student?.className.trim() ?? '';
      if (className.isNotEmpty) names.add(className);
    }
    return names.toList();
  }

  List<GalleryPost> getGalleryForParent() {
    ensureLinkedChildrenVisible();
    final classNames = galleryClassOptionsForViewer().toSet();
    final linkedIds = <String>{
      ...AuthService.activeLinkedStudentIds().map(
        (id) => id.trim().toUpperCase(),
      ),
      if ((AuthService.currentUser?.linkedStudentId ?? '').trim().isNotEmpty)
        AuthService.currentUser!.linkedStudentId!.trim().toUpperCase(),
    }..removeWhere((id) => id.isEmpty);
    return galleryForSchool()
        .where((post) => _galleryVisibleToFamily(post, classNames, linkedIds))
        .toList()
      ..sort((a, b) => b.postedAt.compareTo(a.postedAt));
  }

  bool _galleryVisibleToFamily(
    GalleryPost post,
    Set<String> classNames,
    Set<String> linkedStudentIds,
  ) {
    if (classNames.any((name) => _classNamesMatch(name, post.className))) {
      return true;
    }
    if (linkedStudentIds.isEmpty) return false;
    if (post.studentIds.any(
      (id) => linkedStudentIds.contains(id.trim().toUpperCase()),
    )) {
      return true;
    }
    for (final id in linkedStudentIds) {
      final student =
          StudentRegistryService.instance.lookupById(id) ??
          StudentRegistryService.instance.lookupAnyById(id);
      if (student != null &&
          _classNamesMatch(student.className, post.className)) {
        return true;
      }
    }
    return false;
  }

  List<GalleryPost> galleryForSchool([String? schoolId]) {
    final sid = (schoolId ?? AuthService.activeSchoolId ?? '')
        .trim()
        .toUpperCase();
    return List.unmodifiable(
      _galleryPosts.where((post) => _galleryBelongsToSchool(post, sid)),
    );
  }

  bool _galleryBelongsToSchool(GalleryPost post, String schoolId) {
    if (schoolId.isEmpty) return true;
    if (_galleryPostedBeforeSchoolOpened(post, schoolId)) return false;
    final itemSchool = (post.schoolId ?? '').trim().toUpperCase();
    if (itemSchool.isNotEmpty) return itemSchool == schoolId;
    return _galleryAuthorBelongsToSchool(post, schoolId);
  }

  bool _galleryPostedBeforeSchoolOpened(GalleryPost post, String schoolId) {
    final opened = SchoolRegistryService.instance
        .lookup(schoolId)
        ?.registeredAt;
    if (opened == null) return false;
    final posted = DateTime(
      post.postedAt.year,
      post.postedAt.month,
      post.postedAt.day,
    );
    final start = DateTime(opened.year, opened.month, opened.day);
    return posted.isBefore(start);
  }

  bool _galleryAuthorBelongsToSchool(GalleryPost post, String schoolId) {
    final name = post.authorName.trim().toLowerCase();
    if (name.isEmpty) return false;
    for (final teacher in TeacherRegistryService.instance.teachersForSchool(
      schoolId,
    )) {
      if (teacher.fullName.trim().toLowerCase() == name) return true;
    }
    final user = AuthService.currentUser;
    if (user != null &&
        (user.schoolId ?? '').trim().toUpperCase() == schoolId) {
      final fullName = (user.fullName ?? '').trim().toLowerCase();
      if (fullName.isNotEmpty && fullName == name) return true;
    }
    return false;
  }

  List<String> _studentIdsForGalleryClass(String className, String schoolId) {
    return StudentRegistryService.instance
        .studentsForClass(
          className,
          schoolId: schoolId.isEmpty ? null : schoolId,
        )
        .map((s) => s.studentId.trim())
        .where((id) => id.isNotEmpty)
        .toList();
  }

  void addGalleryPost({
    required String className,
    required GalleryPostType type,
    required String title,
    required String caption,
    required String authorName,
    String? mediaLabel,
    String? mediaPath,
    List<String> attachmentPaths = const [],
  }) {
    final canonicalClass = _canonicalClassName(className);
    final schoolId = (AuthService.activeSchoolId ?? '').trim().toUpperCase();
    final post = GalleryPost(
      id: 'gal-${_nextGalleryId++}',
      className: canonicalClass,
      type: type,
      title: title.trim(),
      caption: caption.trim(),
      authorName: authorName,
      postedAt: DateTime.now(),
      mediaLabel: mediaLabel,
      mediaPath: mediaPath,
      schoolId: schoolId.isEmpty ? null : schoolId,
      attachmentPaths: List<String>.from(attachmentPaths),
      studentIds: _studentIdsForGalleryClass(canonicalClass, schoolId),
    );
    _galleryPosts.insert(0, post);

    _notifyParentsInClass(
      className: canonicalClass,
      title: 'New gallery post',
      body: '$authorName shared "$title" with $canonicalClass.',
      type: NotificationType.gallery,
      fromRole: AuthService.roleTeacher,
      fromName: authorName,
    );
    SchoolContentSyncService.instance.markDataChanged();
    _persistGallery();
    unawaited(CloudAppStore.instance.pushGalleryPost(post));
  }

  DateTime _calendarDay(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  bool _isSameDay(DateTime a, DateTime b) {
    if (a.year == b.year && a.month == b.month && a.day == b.day) {
      return true;
    }
    final left = a.toLocal();
    final right = b.toLocal();
    return left.year == right.year &&
        left.month == right.month &&
        left.day == right.day;
  }

  String _normalizeAttendancePeriodKey(String? periodKey) =>
      (periodKey ?? '').trim();

  DateTime _attendanceWriteTime(DateTime? previous) {
    final now = DateTime.now();
    if (previous == null || now.isAfter(previous)) return now;
    return previous.add(const Duration(milliseconds: 1));
  }

  String _attendanceSchoolStamp(String? incoming) {
    final have = (incoming ?? '').trim().toUpperCase();
    if (have.isNotEmpty) return have;
    return (AuthService.activeSchoolId ?? '').trim().toUpperCase();
  }

  /// Untagged local/cloud rows must not inherit the viewer school unless that
  /// school's register actually has the students. Otherwise Mayu leftovers
  /// would be retagged as Fenote (or any other live school) on hydrate.
  String _attendanceSchoolStampForLoad(AttendanceSession incoming) {
    final have = incoming.schoolId.trim().toUpperCase();
    if (have.isNotEmpty) return have;
    final active = (AuthService.activeSchoolId ?? '').trim().toUpperCase();
    if (active.isEmpty) return '';
    if (!DemoContent.isRealSchool(active)) return active;
    final enrolled = StudentRegistryService.instance.studentsForClass(
      incoming.className,
      schoolId: active,
    );
    if (enrolled.isEmpty) return '';
    final names = {
      for (final entry in incoming.entries)
        entry.studentName.trim().toLowerCase(),
    };
    final ids = {
      for (final entry in incoming.entries)
        if ((entry.studentId ?? '').trim().isNotEmpty)
          entry.studentId!.trim().toUpperCase(),
    };
    for (final student in enrolled) {
      if (names.contains(student.fullName.trim().toLowerCase())) return active;
      if (ids.contains(student.studentId.trim().toUpperCase())) return active;
    }
    return '';
  }

  AttendanceSession? getAttendanceSession(
    String className,
    DateTime date, {
    String? periodKey,
    String? schoolId,
  }) {
    final key = _normalizeAttendancePeriodKey(periodKey);
    try {
      return _attendanceSessions.firstWhere(
        (session) =>
            schoolRecordMatchesViewer(
              session.schoolId,
              viewerSchoolId: schoolId ?? AuthService.activeSchoolId,
            ) &&
            _classNamesMatch(session.className, className) &&
            _isSameDay(session.date, date) &&
            session.periodKey.trim() == key,
      );
    } catch (_) {
      return null;
    }
  }

  List<AttendanceSession> getAttendanceSessionsForDate(DateTime date) {
    return _sessionsForDailyReport(date)
      ..sort((a, b) => a.className.compareTo(b.className));
  }

  bool _hideSampleAttendance(AttendanceSession session) {
    if (!DemoContent.isRealSchool(AuthService.activeSchoolId)) return false;
    return DemoContent.isSampleAttendance(
      className: session.className,
      conductedBy: session.conductedBy,
      studentNames: session.entries.map((entry) => entry.studentName),
    );
  }

  bool _attendanceSessionInDailyReport(AttendanceSession session) {
    if (_hideSampleAttendance(session)) return false;
    final schoolId = AuthService.activeSchoolId?.trim();
    if (schoolId == null || schoolId.isEmpty) return true;
    // A school with nobody on the register has no attendance. The sample
    // Grade 4A / 5B sessions must not fill that empty register.
    if (StudentRegistryService.instance.studentsForSchool(schoolId).isEmpty) {
      return false;
    }
    return getAllClassNames().any(
      (className) => _classNamesMatch(className, session.className),
    );
  }

  List<AttendanceSession> _sessionsForDailyReport(DateTime date) {
    final byClass = <String, AttendanceSession>{};
    for (final session in _attendanceSessions) {
      if (!schoolRecordMatchesViewer(session.schoolId)) continue;
      if (!_isSameDay(session.date, date)) continue;
      if (!_attendanceSessionInDailyReport(session)) continue;
      final key = session.className.trim().toLowerCase();
      final current = byClass[key];
      if (current == null) {
        byClass[key] = session;
        continue;
      }
      if (current.isDaily) continue;
      if (session.isDaily) byClass[key] = session;
    }
    return byClass.values.toList();
  }

  List<StudentAttendanceEntry> _reportEntriesForSession(
    AttendanceSession session,
  ) {
    final roster = getStudentsForClass(session.className);
    if (roster.isEmpty) {
      return [for (final entry in session.entries) _copyAttendanceEntry(entry)];
    }
    final seen = <String>{};
    final entries = <StudentAttendanceEntry>[];
    for (final student in roster) {
      StudentAttendanceEntry? match;
      for (final entry in session.entries) {
        if (entry.matches(
          studentId: student.inviteStudentId,
          studentName: student.name,
        )) {
          match = entry;
          break;
        }
      }
      entries.add(
        StudentAttendanceEntry(
          studentName: student.name,
          studentId: student.inviteStudentId,
          status: match == null
              ? AttendanceStatus.unmarked
              : effectiveAttendanceStatus(match, session.date),
          updatedAt: match?.updatedAt,
          taken: match?.taken ?? false,
        ),
      );
      seen.add(_attendanceEntryKey(entries.last));
      if (match != null) seen.add(_attendanceEntryKey(match));
    }
    for (final entry in session.entries) {
      final named = entry.studentName.trim().toLowerCase();
      final alreadyNamed =
          named.isNotEmpty &&
          entries.any((e) => e.studentName.trim().toLowerCase() == named);
      if (alreadyNamed) continue;
      if (!_attendanceEntryOnRoster(entry, roster)) continue;
      if (seen.add(_attendanceEntryKey(entry))) {
        final copy = _copyAttendanceEntry(entry);
        copy.status = effectiveAttendanceStatus(copy, session.date);
        entries.add(copy);
      }
    }
    return entries;
  }

  String _gradeForStudent(String studentName, String className) {
    final student = StudentRegistryService.instance.lookupByName(studentName);
    if (student != null && student.grade.trim().isNotEmpty) {
      return student.grade.trim();
    }
    for (final grade in [
      'Grade 1',
      'Grade 2',
      'Grade 3',
      'Grade 4',
      'Grade 5',
      'Grade 6',
      'Grade 7',
      'Grade 8',
    ]) {
      if (className.startsWith(grade)) return grade;
    }
    return className.trim();
  }

  DailyAttendanceReport buildDailyAttendanceReport(DateTime date) {
    lockClosedDailyAttendance(date);
    final sessions = getAttendanceSessionsForDate(date);
    final records = <StudentAttendanceRecord>[];
    final summaries = <AttendanceSessionSummary>[];

    var present = 0;
    var late = 0;
    var absent = 0;
    var excused = 0;

    for (final session in sessions) {
      final reportEntries = _reportEntriesForSession(session);
      if (reportEntries.isEmpty) continue;
      var sessionPresent = 0;
      var sessionLate = 0;
      var sessionAbsent = 0;
      var sessionExcused = 0;

      for (final entry in reportEntries) {
        if (entry.status == AttendanceStatus.unmarked) continue;
        switch (entry.status) {
          case AttendanceStatus.present:
            sessionPresent++;
            present++;
          case AttendanceStatus.late:
            sessionLate++;
            late++;
          case AttendanceStatus.absent:
            sessionAbsent++;
            absent++;
          case AttendanceStatus.excused:
            sessionExcused++;
            excused++;
          case AttendanceStatus.unmarked:
            break;
        }
        records.add(
          StudentAttendanceRecord(
            studentName: entry.studentName,
            grade: _gradeForStudent(entry.studentName, session.className),
            className: session.className,
            status: entry.status,
            conductedBy: session.conductedBy,
            date: _calendarDay(date),
          ),
        );
      }

      if (sessionPresent + sessionLate + sessionAbsent + sessionExcused == 0) {
        continue;
      }

      summaries.add(
        AttendanceSessionSummary(
          className: session.className,
          conductedBy: session.conductedBy,
          presentCount: sessionPresent,
          lateCount: sessionLate,
          absentCount: sessionAbsent,
          excusedCount: sessionExcused,
        ),
      );
    }

    return DailyAttendanceReport(
      date: DateTime(date.year, date.month, date.day),
      presentCount: present,
      lateCount: late,
      absentCount: absent,
      excusedCount: excused,
      sessions: summaries,
      records: records,
    );
  }

  AttendanceDateRangeReport buildAttendanceReportForRange({
    required DateTime fromDate,
    required DateTime toDate,
  }) {
    final from = DateTime(fromDate.year, fromDate.month, fromDate.day);
    final to = DateTime(toDate.year, toDate.month, toDate.day);
    final start = from.isBefore(to) ? from : to;
    final end = from.isBefore(to) ? to : from;

    final dailyReports = <DailyAttendanceReport>[];
    final records = <StudentAttendanceRecord>[];
    var present = 0;
    var late = 0;
    var absent = 0;
    var excused = 0;

    for (
      var day = start;
      !day.isAfter(end);
      day = day.add(const Duration(days: 1))
    ) {
      final daily = buildDailyAttendanceReport(day);
      dailyReports.add(daily);
      present += daily.presentCount;
      late += daily.lateCount;
      absent += daily.absentCount;
      excused += daily.excusedCount;
      records.addAll(daily.records);
    }

    return AttendanceDateRangeReport(
      fromDate: start,
      toDate: end,
      presentCount: present,
      lateCount: late,
      absentCount: absent,
      excusedCount: excused,
      dailyReports: dailyReports,
      records: records,
    );
  }

  List<AttendanceSession> getAttendanceHistory(
    String className, {
    bool dailyOnly = true,
  }) {
    return _attendanceSessions
        .where(
          (session) =>
              schoolRecordMatchesViewer(session.schoolId) &&
              !_hideSampleAttendance(session) &&
              _classNamesMatch(session.className, className) &&
              (!dailyOnly || session.isDaily),
        )
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  bool _attendanceEntryOnRoster(
    StudentAttendanceEntry entry,
    List<StudentRef> roster,
  ) {
    for (final student in roster) {
      if (entry.matches(
        studentId: student.inviteStudentId,
        studentName: student.name,
      )) {
        return true;
      }
    }
    return false;
  }

  List<StudentAttendanceEntry> _keepIncomingAndRosterEntries(
    String className, {
    required List<StudentAttendanceEntry> incoming,
    required List<StudentAttendanceEntry> merged,
  }) {
    final roster = getStudentsForClass(className);
    if (roster.isEmpty) return merged;
    final incomingKeys = {
      for (final entry in incoming) _attendanceEntryKey(entry),
    };
    return [
      for (final entry in merged)
        if (incomingKeys.contains(_attendanceEntryKey(entry)) ||
            _attendanceEntryOnRoster(entry, roster))
          entry,
    ];
  }

  /// Class list is the register. Saved marks overlay matching students;
  /// leftover names from another school or demo seed are dropped.
  ({
    List<StudentAttendanceEntry> entries,
    String? conductedBy,
    bool locked,
    String periodLabel,
  })
  attendanceRegisterView({
    required String className,
    required DateTime date,
    String periodKey = '',
  }) {
    final roster = getStudentsForClass(className);
    final session = getAttendanceSession(className, date, periodKey: periodKey);
    if (roster.isEmpty) {
      return (
        entries: [
          for (final entry
              in session?.entries ?? const <StudentAttendanceEntry>[])
            _copyAttendanceEntry(entry),
        ],
        conductedBy: session?.conductedBy,
        locked: session?.locked ?? false,
        periodLabel: session?.periodLabel ?? '',
      );
    }
    final belongs =
        session != null &&
        session.entries.any((entry) => _attendanceEntryOnRoster(entry, roster));
    final entries = roster.map((student) {
      StudentAttendanceEntry? match;
      if (session != null) {
        for (final entry in session.entries) {
          if (entry.matches(
            studentId: student.inviteStudentId,
            studentName: student.name,
          )) {
            match = entry;
            break;
          }
        }
      }
      return StudentAttendanceEntry(
        studentName: student.name,
        studentId: student.inviteStudentId,
        status: match == null
            ? AttendanceStatus.unmarked
            : effectiveAttendanceStatus(match, date),
        updatedAt: match?.updatedAt,
        taken: match?.taken ?? false,
      );
    }).toList();
    final conducted = entries.any(
      (entry) => entry.status != AttendanceStatus.unmarked,
    );
    return (
      entries: entries,
      conductedBy: belongs && conducted ? session!.conductedBy : null,
      locked: belongs && session!.locked,
      periodLabel: belongs ? session!.periodLabel : '',
    );
  }

  /// Tests pin the clock. Release builds use the phone's local time.
  @visibleForTesting
  DateTime? debugAttendanceNow;

  /// Tests turn the school hours on. Debug builds leave them off so older
  /// fixtures can still save a register. Release builds always enforce them.
  @visibleForTesting
  bool? debugEnforceAttendanceWindow;

  DateTime attendanceClock() => debugAttendanceNow ?? DateTime.now();

  bool get attendanceWindowEnforced {
    final override = debugEnforceAttendanceWindow;
    if (override != null) return override;
    return !kDebugMode;
  }

  /// Hours set by the school admin. Defaults to 08:30–09:00 until they change it.
  AttendanceWindowSettings activeAttendanceWindow() {
    final id = AuthService.activeSchoolId?.trim();
    if (id == null || id.isEmpty) return const AttendanceWindowSettings();
    return SchoolRegistryService.instance.lookup(id)?.attendanceWindow ??
        const AttendanceWindowSettings();
  }

  AttendanceWindowPhase attendanceWindowPhase(
    DateTime date, {
    String periodKey = '',
  }) {
    if (!attendanceWindowEnforced) return AttendanceWindowPhase.open;
    if (_normalizeAttendancePeriodKey(periodKey).isNotEmpty) {
      return AttendanceWindowPhase.open;
    }
    final clock = attendanceClock();
    final day = _calendarDay(date);
    final today = _calendarDay(clock);
    if (day != today) return AttendanceWindowPhase.closed;
    final window = activeAttendanceWindow();
    final minute = clock.hour * 60 + clock.minute;
    if (minute < window.openMinutes) return AttendanceWindowPhase.beforeOpen;
    if (minute >= window.closeMinutes) return AttendanceWindowPhase.closed;
    return AttendanceWindowPhase.open;
  }

  bool attendanceTakingOpen(DateTime date, {String periodKey = ''}) {
    return attendanceWindowPhase(date, periodKey: periodKey) ==
        AttendanceWindowPhase.open;
  }

  bool _canWriteDailyAttendance(
    DateTime date, {
    required String periodKey,
    required bool autoLock,
  }) {
    if (attendanceTakingOpen(date, periodKey: periodKey)) return true;
    if (canUnlockAttendanceRegister()) return true;
    return autoLock;
  }

  /// Lock daily registers whose taking window has passed and that the
  /// teacher left open.
  void lockClosedDailyAttendance(DateTime date) {
    if (!attendanceWindowEnforced) return;
    final day = _calendarDay(date);
    final today = _calendarDay(attendanceClock());
    if (day.isAfter(today)) return;
    if (attendanceWindowPhase(date) != AttendanceWindowPhase.closed) return;
    final pending = _attendanceSessions
        .where(
          (session) =>
              schoolRecordMatchesViewer(session.schoolId) &&
              session.isDaily &&
              !session.locked &&
              _isSameDay(session.date, date),
        )
        .toList();
    for (final session in pending) {
      lockAttendanceSession(
        className: session.className,
        date: session.date,
        lockedBy: session.lockedBy ?? session.conductedBy,
        periodKey: session.periodKey,
      );
    }
  }

  /// Classes that still have no present, late, absent, or excused mark.
  List<String> classesWithoutConductedAttendance(DateTime date) {
    lockClosedDailyAttendance(date);
    final conducted = <String>[];
    for (final session in _attendanceSessions) {
      if (!schoolRecordMatchesViewer(session.schoolId)) continue;
      if (!_isSameDay(session.date, date)) continue;
      if (!_attendanceSessionInDailyReport(session)) continue;
      final taken = session.entries.any(
        (entry) => attendanceMarkCounts(entry, session.date),
      );
      if (!taken) continue;
      conducted.add(session.className);
    }
    return [
      for (final name in getAllClassNames())
        if (getStudentsForClass(name).isNotEmpty &&
            !conducted.any((saved) => _classNamesMatch(saved, name)))
          name,
    ];
  }

  bool canWriteAttendanceRegister(String className) {
    final user = AuthService.currentUser;
    if (user == null) return true;
    if (user.roleKey == AuthService.roleParent ||
        user.roleKey == AuthService.roleStudent ||
        user.roleKey == AuthService.roleDriver) {
      return false;
    }
    if (AuthService.mayReadAllSchoolData ||
        ModuleAccess.canManage('attendance')) {
      return true;
    }
    final access = TeacherAccessService.instance;
    if (access.teacherId.isNotEmpty) {
      return access.canTakeAttendance(className);
    }
    if (user.roleKey == AuthService.roleTeacher) return true;
    return ModuleAccess.canView('attendance');
  }

  bool canUnlockAttendanceRegister() {
    final user = AuthService.currentUser;
    if (user == null) return true;
    return AuthService.mayReadAllSchoolData ||
        ModuleAccess.canManage('attendance');
  }

  StudentAttendanceEntry _hydrateAttendanceEntry(
    StudentAttendanceEntry entry,
    String className,
  ) {
    var id = entry.studentId?.trim();
    if (id == null || id.isEmpty) {
      id = StudentRegistryService.instance
          .lookupByName(entry.studentName)
          ?.studentId;
    }
    if (id == null || id.isEmpty) {
      for (final student in getStudentsForClass(className)) {
        if (student.name.trim().toLowerCase() ==
            entry.studentName.trim().toLowerCase()) {
          id = student.inviteStudentId;
          break;
        }
      }
    }
    return StudentAttendanceEntry(
      studentName: entry.studentName,
      studentId: (id == null || id.trim().isEmpty) ? null : id,
      status: entry.status,
      updatedAt: entry.updatedAt ?? DateTime.now(),
      taken: entry.taken,
    );
  }

  /// Presents saved before this day still count. From 14 Oct 2026 a Present
  /// counts only when someone actually marked that student.
  static final DateTime implicitPresentCutoff = DateTime(2026, 10, 14);

  AttendanceStatus effectiveAttendanceStatus(
    StudentAttendanceEntry entry,
    DateTime sessionDate,
  ) {
    if (entry.status != AttendanceStatus.present || entry.taken) {
      return entry.status;
    }
    final day = _calendarDay(sessionDate);
    if (day.isBefore(implicitPresentCutoff)) return entry.status;
    return AttendanceStatus.unmarked;
  }

  bool attendanceMarkCounts(
    StudentAttendanceEntry entry,
    DateTime sessionDate,
  ) {
    return effectiveAttendanceStatus(entry, sessionDate) !=
        AttendanceStatus.unmarked;
  }

  bool _resolveAttendanceTaken({
    required StudentAttendanceEntry incoming,
    required StudentAttendanceEntry? existing,
  }) {
    if (incoming.status == AttendanceStatus.unmarked) return false;
    if (incoming.taken || existing?.taken == true) return true;
    if (existing == null) return true;
    if (existing.status != incoming.status) return true;
    return false;
  }

  StudentAttendanceEntry? _existingAttendanceEntry(
    Map<String, StudentAttendanceEntry> byKey,
    StudentAttendanceEntry entry,
  ) {
    return byKey[_attendanceEntryKey(entry)] ??
        byKey['name:${entry.studentName.trim().toLowerCase()}'];
  }

  String _attendanceEntryKey(StudentAttendanceEntry entry) {
    final id = entry.studentId?.trim();
    if (id != null && id.isNotEmpty) return 'id:${id.toUpperCase()}';
    return 'name:${entry.studentName.trim().toLowerCase()}';
  }

  StudentAttendanceEntry _copyAttendanceEntry(StudentAttendanceEntry entry) {
    return StudentAttendanceEntry(
      studentName: entry.studentName,
      studentId: entry.studentId,
      status: entry.status,
      updatedAt: entry.updatedAt,
      taken: entry.taken,
    );
  }

  StudentAttendanceEntry _pickAttendanceEntry(
    StudentAttendanceEntry? existing,
    StudentAttendanceEntry incoming,
  ) {
    if (existing == null) return incoming;
    if (existing.taken && !incoming.taken) {
      final newer =
          incoming.updatedAt != null &&
          (existing.updatedAt == null ||
              incoming.updatedAt!.isAfter(existing.updatedAt!));
      final realChange =
          incoming.status != AttendanceStatus.present &&
          incoming.status != existing.status;
      if (!(newer && realChange)) return existing;
    }
    if (incoming.updatedAt == null) {
      return StudentAttendanceEntry(
        studentName: incoming.studentName,
        studentId: incoming.studentId ?? existing.studentId,
        status: incoming.status,
        updatedAt: existing.updatedAt,
        taken: incoming.taken || existing.taken,
      );
    }
    if (existing.updatedAt == null ||
        incoming.updatedAt!.isAfter(existing.updatedAt!)) {
      return incoming;
    }
    return existing;
  }

  List<StudentAttendanceEntry> _mergeAttendanceEntries(
    List<StudentAttendanceEntry> existing,
    List<StudentAttendanceEntry> incoming,
  ) {
    final byKey = <String, StudentAttendanceEntry>{
      for (final entry in existing) _attendanceEntryKey(entry): entry,
    };
    for (final entry in incoming) {
      final key = _attendanceEntryKey(entry);
      byKey[key] = _pickAttendanceEntry(byKey[key], entry);
    }
    final seen = <String>{};
    final merged = <StudentAttendanceEntry>[];
    for (final entry in incoming) {
      final key = _attendanceEntryKey(entry);
      if (seen.add(key)) merged.add(byKey[key]!);
    }
    for (final entry in existing) {
      final key = _attendanceEntryKey(entry);
      if (seen.add(key)) merged.add(byKey[key]!);
    }
    return merged;
  }

  void overlayApprovedLeaveOnEntries({
    required List<StudentAttendanceEntry> entries,
    required String className,
    required DateTime date,
    String periodKey = '',
  }) {
    if (_normalizeAttendancePeriodKey(periodKey).isNotEmpty) return;
    final leaves = LeaveRequestService.instance.approvedCovering(
      className: className,
      date: date,
    );
    if (leaves.isEmpty) return;
    for (final entry in entries) {
      if (entry.status == AttendanceStatus.late ||
          entry.status == AttendanceStatus.excused) {
        continue;
      }
      final covered = leaves.any(
        (leave) => entry.matches(
          studentId: leave.studentId,
          studentName: leave.studentName,
        ),
      );
      if (!covered) continue;
      if (entry.status == AttendanceStatus.present ||
          entry.status == AttendanceStatus.absent ||
          entry.status == AttendanceStatus.unmarked) {
        entry.status = AttendanceStatus.excused;
        entry.updatedAt = _attendanceWriteTime(entry.updatedAt);
      }
    }
  }

  void applyApprovedLeave(LeaveRequest leave) {
    if (leave.status != LeaveRequestStatus.approved) return;
    final start = DateTime(
      leave.startDate.year,
      leave.startDate.month,
      leave.startDate.day,
    );
    final end = DateTime(
      leave.endDate.year,
      leave.endDate.month,
      leave.endDate.day,
    );
    for (
      var day = start;
      !day.isAfter(end);
      day = day.add(const Duration(days: 1))
    ) {
      final session = getAttendanceSession(leave.className, day);
      if (session == null || session.locked) continue;
      final entries = session.entries.map(_copyAttendanceEntry).toList();
      var changed = false;
      for (final entry in entries) {
        if (!entry.matches(
          studentId: leave.studentId,
          studentName: leave.studentName,
        )) {
          continue;
        }
        if (entry.status == AttendanceStatus.late ||
            entry.status == AttendanceStatus.excused) {
          continue;
        }
        if (entry.status == AttendanceStatus.present ||
            entry.status == AttendanceStatus.absent ||
            entry.status == AttendanceStatus.unmarked) {
          entry.status = AttendanceStatus.excused;
          entry.updatedAt = _attendanceWriteTime(entry.updatedAt);
          changed = true;
        }
      }
      if (!changed) continue;
      saveAttendanceSession(
        className: session.className,
        date: session.date,
        conductedBy: session.conductedBy,
        entries: entries,
        notifyParents: false,
        periodKey: session.periodKey,
        periodLabel: session.periodLabel,
      );
    }
  }

  bool saveAttendanceSession({
    required String className,
    required DateTime date,
    required String conductedBy,
    required List<StudentAttendanceEntry> entries,
    bool notifyParents = true,
    bool? locked,
    String? lockedBy,
    String periodKey = '',
    String periodLabel = '',
  }) {
    if (!canWriteAttendanceRegister(className)) return false;
    final key = _normalizeAttendancePeriodKey(periodKey);
    final existing = getAttendanceSession(className, date, periodKey: key);
    if (existing != null && existing.locked && !canUnlockAttendanceRegister()) {
      return false;
    }
    final autoLock = locked == true && existing != null && !existing.locked;
    if (!_canWriteDailyAttendance(date, periodKey: key, autoLock: autoLock)) {
      return false;
    }

    final previousByKey = {
      for (final entry in existing?.entries ?? const <StudentAttendanceEntry>[])
        _attendanceEntryKey(entry): entry.status,
    };
    final existingByKey = {
      for (final entry in existing?.entries ?? const <StudentAttendanceEntry>[])
        _attendanceEntryKey(entry): entry,
    };

    final nextLocked = locked ?? existing?.locked ?? false;
    final hydrated = entries.map((entry) {
      final base = _hydrateAttendanceEntry(entry, className);
      final prior = _existingAttendanceEntry(existingByKey, base);
      return StudentAttendanceEntry(
        studentName: base.studentName,
        studentId: base.studentId,
        status: base.status,
        updatedAt: base.updatedAt,
        taken: _resolveAttendanceTaken(incoming: base, existing: prior),
      );
    }).toList();
    final merged = existing == null
        ? hydrated
        : _mergeAttendanceEntries(existing.entries, hydrated);
    final rosterAligned = _keepIncomingAndRosterEntries(
      className,
      incoming: hydrated,
      merged: merged,
    );
    final sessionDay = _calendarDay(date);
    overlayApprovedLeaveOnEntries(
      entries: rosterAligned,
      className: className,
      date: date,
      periodKey: key,
    );
    if (existing != null) {
      _attendanceSessions.remove(existing);
    }
    final session = AttendanceSession(
      className: className,
      date: sessionDay,
      conductedBy: conductedBy,
      entries: rosterAligned,
      locked: nextLocked,
      lockedBy: nextLocked
          ? (lockedBy ?? existing?.lockedBy ?? conductedBy)
          : null,
      lockedAt: nextLocked ? (existing?.lockedAt ?? DateTime.now()) : null,
      periodKey: key,
      periodLabel: periodLabel.trim().isNotEmpty
          ? periodLabel.trim()
          : (existing?.periodLabel ?? ''),
      schoolId: _attendanceSchoolStamp(existing?.schoolId),
    );
    _attendanceSessions.add(session);

    if (notifyParents) {
      _notifyParentsOfAttendanceChanges(
        className: className,
        conductedBy: conductedBy,
        entries: rosterAligned,
        previousByKey: previousByKey,
      );
      if (existing == null) {
        _notifyParentTeacherAdmin(
          title: 'Attendance taken',
          body: '$conductedBy recorded attendance for $className.',
          type: NotificationType.attendance,
          fromRole: AuthService.roleTeacher,
          fromName: conductedBy,
          targetClassName: className,
        );
      }
    }
    _alertStaffWhenAbsenceStreakStarts(
      className: className,
      conductedBy: conductedBy,
      entries: rosterAligned,
    );
    _persistAttendance(session);
    return true;
  }

  bool lockAttendanceSession({
    required String className,
    required DateTime date,
    String? lockedBy,
    String periodKey = '',
  }) {
    final existing = getAttendanceSession(
      className,
      date,
      periodKey: periodKey,
    );
    if (existing == null) return false;
    final now = DateTime.now();
    final entries = [
      for (final entry in existing.entries)
        if (entry.status == AttendanceStatus.present &&
            !attendanceMarkCounts(entry, existing.date))
          StudentAttendanceEntry(
            studentName: entry.studentName,
            studentId: entry.studentId,
            status: AttendanceStatus.unmarked,
            updatedAt: now,
          )
        else
          _copyAttendanceEntry(entry),
    ];
    return saveAttendanceSession(
      className: className,
      date: date,
      conductedBy:
          entries.any((entry) => attendanceMarkCounts(entry, existing.date))
          ? existing.conductedBy
          : '',
      entries: entries,
      notifyParents: false,
      locked: true,
      lockedBy: lockedBy,
      periodKey: existing.periodKey,
      periodLabel: existing.periodLabel,
    );
  }

  bool unlockAttendanceSession({
    required String className,
    required DateTime date,
    String periodKey = '',
  }) {
    if (!canUnlockAttendanceRegister()) return false;
    final existing = getAttendanceSession(
      className,
      date,
      periodKey: periodKey,
    );
    if (existing == null) return false;
    return saveAttendanceSession(
      className: className,
      date: date,
      conductedBy: existing.conductedBy,
      entries: existing.entries,
      notifyParents: false,
      locked: false,
      periodKey: existing.periodKey,
      periodLabel: existing.periodLabel,
    );
  }

  void _notifyParentsOfAttendanceChanges({
    required String className,
    required String conductedBy,
    required List<StudentAttendanceEntry> entries,
    required Map<String, AttendanceStatus> previousByKey,
  }) {
    for (final entry in entries) {
      if (entry.status != AttendanceStatus.absent &&
          entry.status != AttendanceStatus.late) {
        continue;
      }
      final previous =
          previousByKey[_attendanceEntryKey(entry)] ??
          previousByKey['name:${entry.studentName.trim().toLowerCase()}'];
      if (previous == entry.status) continue;

      final student =
          entry.studentId != null && entry.studentId!.trim().isNotEmpty
          ? StudentRegistryService.instance.lookupById(entry.studentId!)
          : StudentRegistryService.instance.lookupByName(entry.studentName);
      final late = entry.status == AttendanceStatus.late;
      final targetId = (student?.studentId ?? entry.studentId)?.trim();
      if (targetId == null || targetId.isEmpty) continue;
      NotificationService.instance.push(
        title: late ? 'Late arrival recorded' : 'Absence recorded',
        body: late
            ? '$conductedBy marked ${entry.studentName} late in $className.'
            : '$conductedBy marked ${entry.studentName} absent in $className.',
        type: NotificationType.attendance,
        fromRole: AuthService.roleTeacher,
        fromName: conductedBy,
        recipientRole: AuthService.roleParent,
        targetStudentId: targetId,
        targetClassName: className,
      );
    }
  }

  void _alertStaffWhenAbsenceStreakStarts({
    required String className,
    required String conductedBy,
    required List<StudentAttendanceEntry> entries,
  }) {
    const threshold =
        AttendanceIntelligenceThresholds.consecutiveAbsenceThreshold;
    for (final entry in entries) {
      if (entry.status != AttendanceStatus.absent) continue;
      final streak = _consecutiveAbsences(
        studentName: entry.studentName,
        className: className,
        studentId: entry.studentId,
      );
      if (streak != threshold) continue;
      NotificationService.instance.push(
        title: 'Absence pattern detected',
        body:
            '${entry.studentName} in $className has $streak consecutive absences.',
        type: NotificationType.attendance,
        fromRole: AuthService.roleTeacher,
        fromName: conductedBy,
        recipientRole: AuthService.roleAdmin,
        targetClassName: className,
        showOnMessagesBadge: false,
      );
    }
  }

  int _consecutiveAbsences({
    required String studentName,
    required String className,
    String? studentId,
  }) {
    var streak = 0;
    for (final session in getAttendanceHistory(className)) {
      StudentAttendanceEntry? match;
      for (final entry in session.entries) {
        if (entry.matches(studentId: studentId, studentName: studentName)) {
          match = entry;
          break;
        }
      }
      if (match == null) continue;
      if (match.status != AttendanceStatus.absent) break;
      streak++;
    }
    return streak;
  }

  bool updateSubjectGrade({
    required String studentName,
    required String className,
    required double score,
    required String subject,
    String? comment,
    List<String>? markPhotoPaths,
    List<String>? attachmentPaths,
    String? enteredByTeacherId,
    String? subjectId,
    String? teachingSlotId,
    List<AssessmentMark>? assessments,
  }) {
    final subjectGrade = _findSubjectGrade(
      studentName: studentName,
      className: className,
      subject: subject,
    );
    final report = _findGradeReport(
      studentName: studentName,
      className: className,
    );
    if (subjectGrade == null || report == null) return false;
    if (!subjectGrade.canTeacherEdit) return false;
    _normalizeSubjectWorkflow(subjectGrade);
    if (!subjectGrade.canTeacherEdit) return false;
    if (subjectGrade.status == SubjectGradeStatus.rejected ||
        subjectGrade.status == SubjectGradeStatus.changesRequested) {
      subjectGrade.status = SubjectGradeStatus.draft;
    }
    subjectGrade.score = score;
    if (assessments != null) {
      subjectGrade.assessments
        ..clear()
        ..addAll(assessments.map((m) => m.copy()));
      if (subjectGrade.assessments.any((m) => m.isEntered)) {
        subjectGrade.applyWeightedScore(
          missingCountsAsZero: _markbookMissingCountsAsZero(),
        );
      }
    }
    if (comment != null) subjectGrade.comment = comment;
    if (markPhotoPaths != null) {
      subjectGrade.markPhotoPaths
        ..clear()
        ..addAll(markPhotoPaths);
    }
    if (attachmentPaths != null) {
      subjectGrade.attachmentPaths
        ..clear()
        ..addAll(attachmentPaths);
    }
    if (enteredByTeacherId != null && enteredByTeacherId.isNotEmpty) {
      subjectGrade.enteredByTeacherId = enteredByTeacherId;
    }
    if (subjectId != null && subjectId.isNotEmpty) {
      subjectGrade.subjectId = subjectId;
    }
    if (teachingSlotId != null && teachingSlotId.isNotEmpty) {
      subjectGrade.teachingSlotId = teachingSlotId;
    }

    if (subjectGrade.isVisibleToParent) {
      _notifyLinkedParentsForGrade(
        report: report,
        subject: subject,
        score: score,
        maxScore: subjectGrade.maxScore,
        updated: true,
        teacherId: enteredByTeacherId ?? subjectGrade.enteredByTeacherId,
      );
    }
    _persistGradeReports();
    return true;
  }

  bool publishSubjectGrade({
    required String studentName,
    required String className,
    required String subject,
    String? teacherId,
  }) {
    final schoolId = AuthService.activeSchoolId;
    if (GradeWorkflowService.requireApproval(schoolId) ||
        !GradeWorkflowService.canPublishOrApprove()) {
      return submitSubjectGradeForApproval(
        studentName: studentName,
        className: className,
        subject: subject,
        teacherId: teacherId,
      );
    }
    return _publishSubjectGradeDirect(
      studentName: studentName,
      className: className,
      subject: subject,
      teacherId: teacherId,
    );
  }

  bool submitSubjectGradeForApproval({
    required String studentName,
    required String className,
    required String subject,
    String? teacherId,
  }) {
    final subjectGrade = _findSubjectGrade(
      studentName: studentName,
      className: className,
      subject: subject,
    );
    if (subjectGrade == null) return false;
    if (!subjectGrade.canTeacherEdit) return false;
    _normalizeSubjectWorkflow(subjectGrade);
    if (!subjectGrade.canTeacherEdit) return false;

    final report = _findGradeReport(
      studentName: studentName,
      className: className,
    );
    if (report == null) return false;
    _ensureGradeReportStudentId(report);

    final schoolId = AuthService.activeSchoolId ?? '';
    final settings = GradeWorkflowService.settingsForSchool(schoolId);
    final before = subjectGrade.status;

    if (!settings.requireApproval &&
        GradeWorkflowService.canPublishOrApprove()) {
      return _finalizeGradeApproval(
        report: report,
        subjectGrade: subjectGrade,
        subject: subject,
        reviewerId: teacherId,
        reviewerName: _actorName(teacherId),
        reviewerRole: AuthService.roleTeacher,
      );
    }

    subjectGrade.status = SubjectGradeStatus.pendingApproval;
    subjectGrade.approvalLevelIndex = 0;
    subjectGrade.submittedAt = DateTime.now();
    subjectGrade.submittedByTeacherId = teacherId;
    subjectGrade.reviewComment = null;
    subjectGrade.publishedToParents = false;
    subjectGrade.publishedAt = null;

    unawaited(
      GradeAuditService.instance.log(
        action: GradeAuditAction.submitted,
        schoolId: schoolId,
        className: className,
        subject: subject,
        studentName: studentName,
        studentId: report.studentId,
        actorId: teacherId,
        actorName: _actorName(teacherId),
        actorRole: AuthService.roleTeacher,
        statusBefore: before,
        statusAfter: subjectGrade.status,
      ),
    );

    if (settings.notifyApproversOnSubmit) {
      _notifyGradeApprovers(
        report: report,
        subject: subject,
        subjectGrade: subjectGrade,
      );
    }

    _persistGradeReports();
    return true;
  }

  bool approveSubjectGrade({
    required String studentName,
    required String className,
    required String subject,
    String? reviewerId,
    String? reviewerName,
    String? reviewerRole,
    String? comment,
  }) {
    final subjectGrade = _findSubjectGrade(
      studentName: studentName,
      className: className,
      subject: subject,
    );
    final report = _findGradeReport(
      studentName: studentName,
      className: className,
    );
    if (subjectGrade == null || report == null) return false;
    if (subjectGrade.status != SubjectGradeStatus.pendingApproval) return false;

    if (!GradeWorkflowService.canUserApprove(
      grade: subjectGrade,
      className: className,
      schoolId: AuthService.activeSchoolId,
      roleKey: reviewerRole ?? AuthService.currentUser?.roleKey,
    )) {
      return false;
    }

    final schoolId = AuthService.activeSchoolId ?? '';
    final settings = GradeWorkflowService.settingsForSchool(schoolId);
    final chain = settings.approvalChain;
    final before = subjectGrade.status;

    subjectGrade.lastReviewedAt = DateTime.now();
    subjectGrade.lastReviewedBy = reviewerName ?? _actorName(reviewerId);
    if (comment != null && comment.trim().isNotEmpty) {
      subjectGrade.reviewComment = comment.trim();
    }

    final isFinal =
        chain.isEmpty || subjectGrade.approvalLevelIndex >= chain.length - 1;

    if (isFinal) {
      _finalizeGradeApproval(
        report: report,
        subjectGrade: subjectGrade,
        subject: subject,
        reviewerId: reviewerId,
        reviewerName: reviewerName,
        reviewerRole: reviewerRole,
      );
      if (settings.notifyTeacherOnDecision) {
        _notifyGradeTeacherDecision(
          report: report,
          subject: subject,
          decision: GradeTeacherDecision.approved,
          comment: comment,
        );
      }
    } else {
      subjectGrade.approvalLevelIndex++;
      unawaited(
        GradeAuditService.instance.log(
          action: GradeAuditAction.approved,
          schoolId: schoolId,
          className: className,
          subject: subject,
          studentName: studentName,
          studentId: report.studentId,
          actorId: reviewerId,
          actorName: reviewerName,
          actorRole: reviewerRole,
          detail:
              'Advanced to ${GradeWorkflowService.pendingApproverRole(subjectGrade, schoolId)?.label ?? 'next level'}',
          statusBefore: before,
          statusAfter: subjectGrade.status,
        ),
      );
      if (settings.notifyApproversOnSubmit) {
        _notifyGradeApprovers(
          report: report,
          subject: subject,
          subjectGrade: subjectGrade,
        );
      }
      _persistGradeReports();
    }

    return true;
  }

  bool rejectSubjectGrade({
    required String studentName,
    required String className,
    required String subject,
    required String reason,
    String? reviewerId,
    String? reviewerName,
    String? reviewerRole,
  }) {
    return _reviewSubjectGradeDecision(
      studentName: studentName,
      className: className,
      subject: subject,
      nextStatus: SubjectGradeStatus.rejected,
      action: GradeAuditAction.rejected,
      reason: reason,
      reviewerId: reviewerId,
      reviewerName: reviewerName,
      reviewerRole: reviewerRole,
    );
  }

  bool requestSubjectGradeChanges({
    required String studentName,
    required String className,
    required String subject,
    required String comment,
    String? reviewerId,
    String? reviewerName,
    String? reviewerRole,
  }) {
    return _reviewSubjectGradeDecision(
      studentName: studentName,
      className: className,
      subject: subject,
      nextStatus: SubjectGradeStatus.changesRequested,
      action: GradeAuditAction.changesRequested,
      reason: comment,
      reviewerId: reviewerId,
      reviewerName: reviewerName,
      reviewerRole: reviewerRole,
    );
  }

  bool adminUnlockSubjectGrade({
    required String studentName,
    required String className,
    required String subject,
    String? adminId,
    String? adminName,
  }) {
    final subjectGrade = _findSubjectGrade(
      studentName: studentName,
      className: className,
      subject: subject,
    );
    final report = _findGradeReport(
      studentName: studentName,
      className: className,
    );
    if (subjectGrade == null || report == null) return false;

    final before = subjectGrade.status;
    subjectGrade.status = SubjectGradeStatus.draft;
    subjectGrade.approvalLevelIndex = 0;
    subjectGrade.publishedToParents = false;
    subjectGrade.publishedAt = null;

    unawaited(
      GradeAuditService.instance.log(
        action: GradeAuditAction.unlocked,
        schoolId: AuthService.activeSchoolId ?? '',
        className: className,
        subject: subject,
        studentName: studentName,
        studentId: report.studentId,
        actorId: adminId,
        actorName: adminName,
        actorRole: AuthService.roleAdmin,
        statusBefore: before,
        statusAfter: subjectGrade.status,
      ),
    );
    _persistGradeReports();
    return true;
  }

  List<SubjectGradePendingItem> pendingGradeApprovals({String? schoolId}) {
    return adminGradeReviewItems(schoolId: schoolId)
        .where(
          (item) =>
              item.subjectGrade.status == SubjectGradeStatus.pendingApproval,
        )
        .toList();
  }

  /// All grade submissions that entered the admin review workflow (any status).
  List<SubjectGradePendingItem> adminGradeReviewItems({String? schoolId}) {
    final normalizedSchool = (schoolId ?? AuthService.activeSchoolId)
        ?.trim()
        .toUpperCase();
    final items = <SubjectGradePendingItem>[];
    for (final report in _gradeReports) {
      // A grade is visible only when the student is on this school's roster.
      // Sample Maya School cards and empty school ids stay off a live campus.
      if (!_gradeReportVisibleOnSchool(report, normalizedSchool)) {
        continue;
      }
      for (final subject in report.subjects) {
        final inWorkflow =
            subject.status != SubjectGradeStatus.draft ||
            subject.submittedAt != null ||
            subject.lastReviewedAt != null;
        if (!inWorkflow) continue;
        items.add(
          SubjectGradePendingItem(report: report, subjectGrade: subject),
        );
      }
    }
    items.sort((a, b) {
      DateTime activityAt(SubjectGrade grade) =>
          grade.lastReviewedAt ??
          grade.submittedAt ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return activityAt(b.subjectGrade).compareTo(activityAt(a.subjectGrade));
    });
    return items;
  }

  bool _publishSubjectGradeDirect({
    required String studentName,
    required String className,
    required String subject,
    String? teacherId,
  }) {
    final report = _findGradeReport(
      studentName: studentName,
      className: className,
    );
    final subjectGrade = _findSubjectGrade(
      studentName: studentName,
      className: className,
      subject: subject,
    );
    if (report == null || subjectGrade == null) return false;
    if (!GradeWorkflowService.canPublishOrApprove()) return false;
    return _finalizeGradeApproval(
      report: report,
      subjectGrade: subjectGrade,
      subject: subject,
      reviewerId: teacherId,
      reviewerName: _actorName(teacherId),
      reviewerRole: AuthService.roleTeacher,
    );
  }

  bool _finalizeGradeApproval({
    required StudentGradeReport report,
    required SubjectGrade subjectGrade,
    required String subject,
    String? reviewerId,
    String? reviewerName,
    String? reviewerRole,
  }) {
    if (!GradeWorkflowService.canPublishOrApprove()) return false;
    final before = subjectGrade.status;
    subjectGrade.status = SubjectGradeStatus.approved;
    subjectGrade.publishedToParents = true;
    subjectGrade.publishedAt = DateTime.now();
    if (reviewerId != null &&
        reviewerId.isNotEmpty &&
        reviewerRole == AuthService.roleTeacher) {
      subjectGrade.enteredByTeacherId ??= reviewerId;
    }

    unawaited(
      GradeAuditService.instance.log(
        action: GradeAuditAction.approved,
        schoolId: AuthService.activeSchoolId ?? '',
        className: report.className,
        subject: subject,
        studentName: report.studentName,
        studentId: report.studentId,
        actorId: reviewerId,
        actorName: reviewerName,
        actorRole: reviewerRole,
        statusBefore: before,
        statusAfter: subjectGrade.status,
      ),
    );

    final settings = GradeWorkflowService.settingsForSchool(
      AuthService.activeSchoolId,
    );
    if (settings.notifyParentsOnPublish) {
      _notifyLinkedParentsForGrade(
        report: report,
        subject: subject,
        score: subjectGrade.score,
        maxScore: subjectGrade.maxScore,
        updated: false,
        teacherId: subjectGrade.enteredByTeacherId,
      );
      _notifyStudentGradePublished(report: report, subject: subject);
    }

    _persistGradeReports();
    return true;
  }

  bool _reviewSubjectGradeDecision({
    required String studentName,
    required String className,
    required String subject,
    required SubjectGradeStatus nextStatus,
    required GradeAuditAction action,
    required String reason,
    String? reviewerId,
    String? reviewerName,
    String? reviewerRole,
  }) {
    final subjectGrade = _findSubjectGrade(
      studentName: studentName,
      className: className,
      subject: subject,
    );
    final report = _findGradeReport(
      studentName: studentName,
      className: className,
    );
    if (subjectGrade == null || report == null) return false;
    if (subjectGrade.status != SubjectGradeStatus.pendingApproval) return false;

    if (!GradeWorkflowService.canUserApprove(
      grade: subjectGrade,
      className: className,
      schoolId: AuthService.activeSchoolId,
      roleKey: reviewerRole ?? AuthService.currentUser?.roleKey,
    )) {
      return false;
    }

    final before = subjectGrade.status;
    subjectGrade.status = nextStatus;
    subjectGrade.reviewComment = reason.trim();
    subjectGrade.lastReviewedAt = DateTime.now();
    subjectGrade.lastReviewedBy = reviewerName ?? _actorName(reviewerId);
    subjectGrade.approvalLevelIndex = 0;
    subjectGrade.publishedToParents = false;
    subjectGrade.publishedAt = null;

    unawaited(
      GradeAuditService.instance.log(
        action: action,
        schoolId: AuthService.activeSchoolId ?? '',
        className: className,
        subject: subject,
        studentName: studentName,
        studentId: report.studentId,
        actorId: reviewerId,
        actorName: reviewerName,
        actorRole: reviewerRole,
        detail: reason.trim(),
        statusBefore: before,
        statusAfter: nextStatus,
      ),
    );

    final settings = GradeWorkflowService.settingsForSchool(
      AuthService.activeSchoolId,
    );
    if (settings.notifyTeacherOnDecision) {
      final decision = nextStatus == SubjectGradeStatus.rejected
          ? GradeTeacherDecision.rejected
          : GradeTeacherDecision.changesRequested;
      _notifyGradeTeacherDecision(
        report: report,
        subject: subject,
        decision: decision,
        comment: reason,
      );
    }

    _persistGradeReports();
    return true;
  }

  int pendingGradeApprovalCount({String? schoolId, String? roleKey}) {
    final role = roleKey ?? AuthService.currentUser?.roleKey;
    return pendingGradeApprovals(schoolId: schoolId)
        .where(
          (item) => GradeWorkflowService.canUserApprove(
            grade: item.subjectGrade,
            className: item.report.className,
            schoolId: schoolId,
            roleKey: role,
          ),
        )
        .length;
  }

  String _actorName(String? id) {
    if (id != null && id.isNotEmpty) {
      final teacher = TeacherRegistryService.instance.lookupById(id);
      if (teacher != null && teacher.fullName.isNotEmpty)
        return teacher.fullName;
    }
    return AuthService.displayNameForRole(
      AuthService.currentUser?.roleKey ?? '',
    );
  }

  void _notifyGradeApprovers({
    required StudentGradeReport report,
    required String subject,
    required SubjectGrade subjectGrade,
  }) {
    final role = GradeWorkflowService.pendingApproverRole(
      subjectGrade,
      AuthService.activeSchoolId,
    );
    if (role == null) return;
    String? staffRole;
    String? staffId;
    if (role == GradeApprovalRole.academicCoordinator) {
      staffRole = StaffRoles.sectionDirector;
    } else if (role == GradeApprovalRole.vicePrincipal) {
      staffRole = StaffRoles.vicePresident;
    } else if (role == GradeApprovalRole.homeroomTeacher) {
      final homeroomId = homeroomTeacherIdForClass(report.className);
      if (homeroomId == null || homeroomId.trim().isEmpty) return;
      staffId = StaffMemberOption.teacherKey(homeroomId);
    }
    NotificationService.instance.push(
      title: 'Grade submission awaiting approval',
      body: '${report.studentName} · $subject (${report.className})',
      type: NotificationType.grade,
      fromRole: AuthService.roleTeacher,
      fromName: _actorName(subjectGrade.submittedByTeacherId),
      recipientRole: role == GradeApprovalRole.admin
          ? AuthService.roleAdmin
          : AuthService.roleTeacher,
      recipientStaffRole: staffRole,
      recipientStaffId: staffId,
      showOnMessagesBadge: false,
      targetStudentId: report.studentId,
      targetClassName: report.className,
    );
  }

  void _notifyGradeTeacherDecision({
    required StudentGradeReport report,
    required String subject,
    required GradeTeacherDecision decision,
    String? comment,
  }) {
    final subjectGrade = report.subjects.firstWhere(
      (item) => item.subject == subject,
    );
    final teacherId =
        subjectGrade.submittedByTeacherId ?? subjectGrade.enteredByTeacherId;

    final title = switch (decision) {
      GradeTeacherDecision.approved => 'Grades approved and published',
      GradeTeacherDecision.rejected => 'Grades rejected',
      GradeTeacherDecision.changesRequested => 'Grade adjustment requested',
    };
    final defaultBody = switch (decision) {
      GradeTeacherDecision.approved =>
        '${report.studentName} · $subject is now visible to parents and students.',
      GradeTeacherDecision.rejected =>
        '${report.studentName} · $subject was rejected. Please review and resubmit.',
      GradeTeacherDecision.changesRequested =>
        '${report.studentName} · $subject needs changes before approval.',
    };

    if (teacherId == null || teacherId.trim().isEmpty) return;
    NotificationService.instance.push(
      title: title,
      body: comment?.trim().isNotEmpty == true ? comment!.trim() : defaultBody,
      type: NotificationType.grade,
      fromRole: AuthService.roleAdmin,
      fromName: AuthService.displayNameForRole(AuthService.roleAdmin),
      recipientRole: AuthService.roleTeacher,
      recipientStaffId: StaffMemberOption.teacherKey(teacherId),
      showOnMessagesBadge: false,
      targetStudentId: report.studentId,
      targetClassName: report.className,
    );
  }

  void _notifyStudentGradePublished({
    required StudentGradeReport report,
    required String subject,
  }) {
    final studentId =
        report.studentId ??
        StudentRegistryService.instance
            .lookupByName(report.studentName)
            ?.studentId;
    if (studentId == null) return;
    NotificationService.instance.push(
      title: 'Report card published',
      body: '$subject grades are now available.',
      type: NotificationType.grade,
      fromRole: AuthService.roleAdmin,
      fromName: AuthService.displayNameForRole(AuthService.roleAdmin),
      recipientRole: AuthService.roleStudent,
      showOnMessagesBadge: false,
      targetStudentId: studentId,
    );
  }

  /// Saves scores for every student in [scoresByStudentName] and optionally publishes.
  SubjectGradesClassEntryResult enterSubjectGradesForClass({
    required String className,
    required String subject,
    required String teacherId,
    required Map<String, double> scoresByStudentName,
    String? subjectId,
    String? teachingSlotId,
    bool publishToParents = false,
    Map<String, String>? commentsByStudentName,
    Map<String, List<String>>? markPhotoPathsByStudentName,
    Map<String, List<String>>? attachmentPathsByStudentName,
    Map<String, List<AssessmentMark>>? assessmentsByStudentName,
  }) {
    final canonicalClass = _canonicalClassName(className);
    var saved = 0;
    var skippedLocked = 0;
    for (final entry in scoresByStudentName.entries) {
      final studentName = entry.key.trim();
      if (studentName.isEmpty) continue;

      final existing = _findSubjectGrade(
        studentName: studentName,
        className: canonicalClass,
        subject: subject,
      );
      if (existing != null && !existing.canTeacherEdit) {
        skippedLocked++;
        continue;
      }

      addSubjectToGradeReport(
        studentName: studentName,
        className: canonicalClass,
        subject: subject,
        teacherId: teacherId,
        subjectId: subjectId,
        teachingSlotId: teachingSlotId,
      );

      final comment = commentsByStudentName?[studentName]?.trim();
      final updated = updateSubjectGrade(
        studentName: studentName,
        className: canonicalClass,
        subject: subject,
        score: entry.value,
        comment: comment != null && comment.isNotEmpty ? comment : null,
        markPhotoPaths: markPhotoPathsByStudentName?[studentName],
        attachmentPaths: attachmentPathsByStudentName?[studentName],
        enteredByTeacherId: teacherId,
        subjectId: subjectId,
        teachingSlotId: teachingSlotId,
        assessments: assessmentsByStudentName?[studentName],
      );
      if (!updated) {
        final existing = _findSubjectGrade(
          studentName: studentName,
          className: canonicalClass,
          subject: subject,
        );
        if (existing != null && !existing.canTeacherEdit) {
          skippedLocked++;
        }
        continue;
      }

      if (publishToParents) {
        final submitted = publishSubjectGrade(
          studentName: studentName,
          className: canonicalClass,
          subject: subject,
          teacherId: teacherId,
        );
        if (!submitted) {
          skippedLocked++;
          continue;
        }
      }
      saved++;
    }
    return SubjectGradesClassEntryResult(
      saved: saved,
      skippedLocked: skippedLocked,
    );
  }

  void _notifyLinkedParentsForGrade({
    required StudentGradeReport report,
    required String subject,
    required double score,
    required double maxScore,
    required bool updated,
    String? teacherId,
  }) {
    final studentId =
        report.studentId ??
        StudentRegistryService.instance
            .lookupByName(report.studentName)
            ?.studentId;
    if (studentId == null || studentId.trim().isEmpty) return;

    final teacherRecord = teacherId != null && teacherId.isNotEmpty
        ? TeacherRegistryService.instance.lookupById(teacherId)
        : null;
    final teacherName = teacherRecord?.fullName.isNotEmpty == true
        ? teacherRecord!.fullName
        : AuthService.displayNameForRole(AuthService.roleTeacher);

    final grade = SubjectGrade(
      subject: subject,
      score: score,
      maxScore: maxScore,
    );
    final letter = grade.letterGrade;
    final scoreInt = score.round();
    final s = AppLocale.instance.strings;

    _notifyParentTeacherAdmin(
      title: updated
          ? s.gradeUpdatedNotificationTitle(subject, report.studentName)
          : s.gradePublishedNotificationTitle(subject, report.studentName),
      body: updated
          ? s.gradeUpdatedNotificationBody(
              teacherName,
              report.studentName,
              subject,
              scoreInt,
              letter,
            )
          : s.gradePublishedNotificationBody(
              teacherName,
              report.studentName,
              subject,
              scoreInt,
              letter,
            ),
      type: NotificationType.grade,
      fromRole: AuthService.roleTeacher,
      fromName: teacherName,
      targetClassName: report.className,
      targetStudentId: studentId,
    );
  }

  void _persistGradeReports() {
    unawaited(_saveGradeReportsBestEffort());
  }

  Future<void> _saveGradeReportsBestEffort() async {
    try {
      await GradePersistenceService.instance.saveFromService();
    } catch (_) {}
  }

  String? _studentIdForGrade({
    required String studentName,
    required String className,
  }) {
    final name = studentName.trim().toLowerCase();
    if (name.isEmpty) return null;
    final roster = StudentRegistryService.instance.visibleStudents();
    AdminStudentRecord? nameOnly;
    for (final student in roster) {
      if (student.fullName.trim().toLowerCase() != name) continue;
      if (_classNamesMatch(student.className, className)) {
        return student.studentId;
      }
      nameOnly ??= student;
    }
    return nameOnly?.studentId;
  }

  void _ensureGradeReportStudentId(StudentGradeReport report) {
    if (report.studentId != null && report.studentId!.trim().isNotEmpty) {
      return;
    }
    final id = _studentIdForGrade(
      studentName: report.studentName,
      className: report.className,
    );
    if (id == null || id.trim().isEmpty) return;
    report.studentId = id;
  }

  AdminStudentRecord? _studentForAdminGradeQueue(
    StudentGradeReport report, {
    required String schoolId,
  }) {
    final wantSchool = schoolId.trim().toUpperCase();
    if (wantSchool.isEmpty) return null;
    final id = report.studentId?.trim();
    final reportName = report.studentName.trim().toLowerCase();
    if (id != null && id.isNotEmpty) {
      final byId = StudentRegistryService.instance.lookupAnyById(
        id,
        schoolId: wantSchool,
      );
      if (byId == null) return null;
      if (byId.schoolId.trim().toUpperCase() != wantSchool) return null;
      final rosterName = byId.fullName.trim().toLowerCase();
      if (reportName.isNotEmpty && rosterName != reportName) return null;
      return byId;
    }
    if (reportName.isEmpty) return null;
    AdminStudentRecord? sameSchool;
    final roster = [
      ...StudentRegistryService.instance.studentsForSchool(wantSchool),
      ...StudentRegistryService.instance.inactiveStudentsForSchool(wantSchool),
    ];
    for (final student in roster) {
      if (student.fullName.trim().toLowerCase() != reportName) continue;
      if (report.className.trim().isEmpty ||
          _classNamesMatch(student.className, report.className)) {
        return student;
      }
      sameSchool ??= student;
    }
    return sameSchool;
  }

  bool _markbookMissingCountsAsZero() {
    final schoolId = AuthService.activeSchoolId;
    if (schoolId == null || schoolId.isEmpty) return false;
    return SchoolRegistryService.instance
            .lookup(schoolId)
            ?.markbookSettings
            .missingCountsAsZero ??
        false;
  }

  StudentAttendanceSnapshot attendanceSnapshotForStudent({
    required String studentName,
    required String className,
    String? studentId,
  }) {
    var present = 0;
    var late = 0;
    var absent = 0;
    var excused = 0;
    for (final session in getAttendanceHistory(className)) {
      for (final entry in session.entries) {
        if (!entry.matches(studentId: studentId, studentName: studentName)) {
          continue;
        }
        switch (effectiveAttendanceStatus(entry, session.date)) {
          case AttendanceStatus.present:
            present++;
          case AttendanceStatus.late:
            late++;
          case AttendanceStatus.absent:
            absent++;
          case AttendanceStatus.excused:
            excused++;
          case AttendanceStatus.unmarked:
            break;
        }
      }
    }
    return StudentAttendanceSnapshot(
      present: present,
      late: late,
      absent: absent,
      excused: excused,
    );
  }

  bool updateTermReportCard({
    required String studentName,
    required String className,
    String? term,
    String? academicYear,
    String? homeroomComment,
    String? principalComment,
    bool? publish,
    bool refreshAttendance = true,
  }) {
    final report = _findGradeReport(
      studentName: studentName,
      className: className,
    );
    if (report == null) return false;
    if (term != null && term.trim().isNotEmpty) {
      report.term = term.trim();
    }
    if (academicYear != null) {
      report.academicYear = academicYear.trim().isEmpty
          ? null
          : academicYear.trim();
    }
    if (homeroomComment != null) {
      report.homeroomComment = homeroomComment.trim().isEmpty
          ? null
          : homeroomComment.trim();
    }
    if (principalComment != null) {
      report.principalComment = principalComment.trim().isEmpty
          ? null
          : principalComment.trim();
    }
    if (refreshAttendance) {
      final snap = attendanceSnapshotForStudent(
        studentName: studentName,
        className: className,
      );
      report.attendancePresent = snap.present;
      report.attendanceLate = snap.late;
      report.attendanceAbsent = snap.absent;
    }
    if (publish != null) {
      if (publish && !GradeWorkflowService.canPublishOrApprove()) {
        // Classroom teachers may draft comments. Publication is an
        // approver/admin action and is also enforced in Postgres.
      } else {
        report.reportCardPublished = publish;
        report.reportCardPublishedAt = publish ? DateTime.now() : null;
      }
    }
    _persistGradeReports();
    return true;
  }

  int unpublishedReportCardCount({String? className}) {
    final reports = className == null || className.isEmpty
        ? getAllGradeReports()
        : getGradeReportsForClass(className).where(_gradeReportOnActiveSchool);
    return reports
        .where(
          (r) =>
              r.subjects.isNotEmpty &&
              !r.reportCardPublished &&
              r.subjects.any((s) => s.status == SubjectGradeStatus.approved),
        )
        .length;
  }

  void applyPersistedGradeReports(List<StudentGradeReport> reports) {
    final incoming = _gradeReportsVisibleToCurrentUser(reports);
    for (final persisted in incoming) {
      final normalized = persisted.copyWith(
        className: _canonicalClassName(persisted.className),
        subjects: persisted.subjects.map(_normalizeSubjectWorkflow).toList(),
      );
      final index = _gradeReports.indexWhere(
        (item) => _gradeReportMatches(
          item,
          normalized.studentName,
          normalized.className,
        ),
      );
      if (index >= 0) {
        _gradeReports[index] = _mergeGradeReports(
          _gradeReports[index],
          normalized,
        );
      } else {
        _gradeReports.add(normalized);
      }
    }
  }

  SubjectGrade _normalizeSubjectWorkflow(SubjectGrade grade) {
    if (grade.publishedToParents && grade.status == SubjectGradeStatus.draft) {
      grade.status = SubjectGradeStatus.approved;
    }
    return grade;
  }

  StudentGradeReport _mergeGradeReports(
    StudentGradeReport local,
    StudentGradeReport incoming,
  ) {
    final mergedBySubject = <String, SubjectGrade>{
      for (final subject in local.subjects) subject.subject: subject,
    };

    for (final incomingSubject in incoming.subjects) {
      final normalizedIncoming = _normalizeSubjectWorkflow(incomingSubject);
      final existing = mergedBySubject[normalizedIncoming.subject];
      if (existing == null) {
        mergedBySubject[normalizedIncoming.subject] = normalizedIncoming;
        continue;
      }
      mergedBySubject[normalizedIncoming.subject] = _pickPreferredSubjectGrade(
        _normalizeSubjectWorkflow(existing),
        normalizedIncoming,
      );
    }

    return local.copyWith(
      studentName: incoming.studentName,
      className: incoming.className,
      term: incoming.term,
      studentId: incoming.studentId ?? local.studentId,
      academicYear: incoming.academicYear ?? local.academicYear,
      homeroomComment: incoming.homeroomComment ?? local.homeroomComment,
      principalComment: incoming.principalComment ?? local.principalComment,
      reportCardPublished:
          incoming.reportCardPublished || local.reportCardPublished,
      reportCardPublishedAt:
          incoming.reportCardPublishedAt ?? local.reportCardPublishedAt,
      attendancePresent: incoming.attendancePresent ?? local.attendancePresent,
      attendanceLate: incoming.attendanceLate ?? local.attendanceLate,
      attendanceAbsent: incoming.attendanceAbsent ?? local.attendanceAbsent,
      subjects: mergedBySubject.values.toList(),
    );
  }

  SubjectGrade _pickPreferredSubjectGrade(
    SubjectGrade local,
    SubjectGrade incoming,
  ) {
    if (local.status == SubjectGradeStatus.approved &&
        incoming.status == SubjectGradeStatus.pendingApproval) {
      // Seed/demo approved rows have no review stamp. A live pending
      // submission from another device must still reach the admin queue.
      // A real approval (lastReviewedAt / publishedAt) stays locked.
      if (local.lastReviewedAt == null && local.publishedAt == null) {
        return incoming;
      }
    }
    if (local.status == SubjectGradeStatus.approved &&
        incoming.status != SubjectGradeStatus.approved) {
      return local;
    }
    if (incoming.status == SubjectGradeStatus.approved &&
        local.status != SubjectGradeStatus.approved) {
      return incoming;
    }

    int rank(SubjectGradeStatus status) {
      return switch (status) {
        SubjectGradeStatus.pendingApproval => 5,
        SubjectGradeStatus.changesRequested => 4,
        SubjectGradeStatus.rejected => 4,
        SubjectGradeStatus.approved => 6,
        SubjectGradeStatus.draft => 2,
      };
    }

    final localRank = rank(local.status);
    final incomingRank = rank(incoming.status);
    if (localRank != incomingRank) {
      return localRank > incomingRank ? local : incoming;
    }

    DateTime? activityAt(SubjectGrade grade) {
      return grade.lastReviewedAt ?? grade.publishedAt ?? grade.submittedAt;
    }

    final localAt = activityAt(local);
    final incomingAt = activityAt(incoming);
    if (localAt != null && incomingAt != null) {
      return localAt.isAfter(incomingAt) ? local : incoming;
    }
    if (localAt != null) return local;
    if (incomingAt != null) return incoming;

    final localFiles =
        local.markPhotoPaths.length + local.attachmentPaths.length;
    final incomingFiles =
        incoming.markPhotoPaths.length + incoming.attachmentPaths.length;
    if (localFiles != incomingFiles) {
      return localFiles > incomingFiles ? local : incoming;
    }

    return incoming;
  }

  List<StudentGradeReport> gradeReportsSnapshot() {
    return _gradeReports
        .where((report) => report.subjects.isNotEmpty)
        .map(
          (report) => report.copyWith(
            subjects: report.subjects
                .map((subject) => subject.clone())
                .toList(),
          ),
        )
        .toList();
  }

  SchoolClass? getClassByName(String name) {
    try {
      return getTeacherClasses().firstWhere((c) => c.name == name);
    } catch (_) {
      return null;
    }
  }

  List<ChildProfile> getChildren() {
    final user = AuthService.currentUser;
    if (user?.roleKey == AuthService.roleStudent) {
      final studentId = user!.linkedStudentId?.trim().toUpperCase();
      if (studentId == null || studentId.isEmpty) return const [];
      ensureLinkedChildrenVisible();
      return _children
          .where((child) => studentIdsMatch(child.studentId, studentId))
          .map(_withLiveAttendance)
          .toList();
    }
    if (user?.roleKey == AuthService.roleParent) {
      EnrollmentService.instance.ensureSeeded();
      ensureLinkedChildrenVisible();
      final ids = AuthService.activeLinkedStudentIds();
      if (ids.isEmpty) return const [];
      return _children
          .where(
            (child) => ids.any((id) => studentIdsMatch(child.studentId, id)),
          )
          .map(_withLiveAttendance)
          .toList();
    }
    return _children.map(_withLiveAttendance).toList(growable: false);
  }

  /// Build My Children from the login token / registry on a fresh phone.
  void ensureLinkedChildrenVisible() {
    final user = AuthService.currentUser;
    if (user == null) return;
    if (user.roleKey != AuthService.roleParent &&
        user.roleKey != AuthService.roleStudent) {
      return;
    }
    final ids = <String>[
      ...AuthService.activeLinkedStudentIds(),
      if (user.roleKey == AuthService.roleStudent)
        user.linkedStudentId?.trim().toUpperCase() ?? '',
    ].where((id) => id.trim().isNotEmpty).toList();
    final names = AuthService.cloudLinkedStudentNames;
    final classNames = AuthService.cloudLinkedClassNames;

    for (var i = 0; i < ids.length; i++) {
      final id = ids[i];
      syncChildFromRegistry(id);
      if (_childIndexForId(id) >= 0) continue;
      final name = _linkedNameAt(names, i, fallback: id);
      final className = _linkedNameAt(classNames, i, fallback: '');
      _children.add(
        ChildProfile(
          studentId: id,
          name: name,
          grade: className,
          className: className,
          section: ChildProfile.sectionFromClassName(className),
          teacher: 'Staff',
          attendanceRate: 0.9,
        ),
      );
    }
  }

  int _childIndexForId(String studentId) {
    return _children.indexWhere(
      (child) => studentIdsMatch(child.studentId, studentId),
    );
  }

  String _linkedNameAt(
    List<String> values,
    int index, {
    required String fallback,
  }) {
    if (index < values.length && values[index].trim().isNotEmpty) {
      return values[index].trim();
    }
    if (values.length == 1 && values.first.trim().isNotEmpty) {
      return values.first.trim();
    }
    return fallback;
  }

  ChildProfile _withLiveAttendance(ChildProfile child) {
    final snap = attendanceSnapshotForStudent(
      studentName: child.name,
      className: child.className,
      studentId: child.studentId,
    );
    if (snap.sessions == 0) return child;
    return child.copyWith(attendanceRate: snap.rate);
  }

  /// Class rank by average grade (1 = highest). Returns null if no report exists.
  int? rankForStudentId(String studentId, String className) {
    final normalized = studentId.trim().toUpperCase();
    final reports = List<StudentGradeReport>.from(
      getGradeReportsForClass(className),
    )..sort((a, b) => b.average.compareTo(a.average));
    for (var i = 0; i < reports.length; i++) {
      final report = reports[i];
      if (report.studentId?.toUpperCase() == normalized) return i + 1;
      if (report.studentName == studentId) return i + 1;
    }
    return null;
  }

  /// Class rank by average grade (1 = highest). Returns null if no report exists.
  int? rankForStudent(String studentName, String className) {
    final record = StudentRegistryService.instance.lookupByName(studentName);
    if (record != null) {
      final byId = rankForStudentId(record.studentId, className);
      if (byId != null) return byId;
    }
    final reports = List<StudentGradeReport>.from(
      getGradeReportsForClass(className),
    )..sort((a, b) => b.average.compareTo(a.average));
    for (var i = 0; i < reports.length; i++) {
      if (reports[i].studentName == studentName) return i + 1;
    }
    return null;
  }

  /// Teachers assigned to a class (homeroom + subject), as messaging contacts.
  List<StaffMemberOption> getTeachersForClass(String className) {
    final db = SchoolDatabaseService.instance;
    if (db.isInitialized) {
      final classId = db.classIdForName(className);
      final assignments = db.resolver.assignmentsForClass(classId);
      final seen = <String>{};
      final contacts = <StaffMemberOption>[];
      for (final assignment in assignments) {
        final teacher = TeacherRegistryService.instance.lookupById(
          assignment.teacherId,
        );
        if (teacher == null || !teacher.isActive) continue;
        final option = StaffMemberOption.fromTeacher(teacher);
        if (option == null || seen.contains(option.id)) continue;
        seen.add(option.id);
        contacts.add(option);
      }
      contacts.sort((a, b) => a.displayName.compareTo(b.displayName));
      if (contacts.isNotEmpty) return contacts;
    }

    final classKey = className.trim();
    final seen = <String>{};
    final contacts = <StaffMemberOption>[];

    for (final teacher in TeacherRegistryService.instance.visibleTeachers()) {
      if (!teacher.isActive) continue;
      final assigned = teacher.classAssignments.any(
        (a) => _classNamesMatch(a.className, classKey),
      );
      if (!assigned) continue;
      final option = StaffMemberOption.fromTeacher(teacher);
      if (option == null || seen.contains(option.id)) continue;
      seen.add(option.id);
      contacts.add(option);
    }
    contacts.sort((a, b) => a.displayName.compareTo(b.displayName));
    return contacts;
  }

  /// School admin contacts parents can message.
  List<StaffMemberOption> getAdminContactsForParent() {
    return MessagingAccessService.adminContactsForParent();
  }

  /// Parent → staff direct message (homeroom teacher or admin only).
  List<String> sendParentDirectMessage({
    required String body,
    required String staffId,
    String? subject,
    String? studentId,
    List<AnnouncementAttachment> attachments = const [],
  }) {
    final trimmedBody = body.trim();
    if (trimmedBody.isEmpty && attachments.isEmpty) return [];

    final member = StaffMemberOption.resolve(staffId.trim());
    if (member == null) return [];

    if (!ParentMessagingPolicy.canMessageStaff(
      staffId: member.id,
      studentId: studentId,
    )) {
      return [];
    }

    final parentName = AuthService.currentUser?.fullName ?? 'Parent';
    final username = AuthService.currentUser?.username;
    final studentIds = _normalizeStudentIds(
      studentId != null ? [studentId] : AuthService.activeLinkedStudentIds(),
    );
    final conversationId = openOrCreateConversation(
      contactName: member.labeledName,
      role: member.conversationRole,
      staffParticipantId: member.id,
      staffSubjectName: MessagingAccessService.staffSubjectLabelFor(
        staffParticipantId: member.id,
        linkedStudentIds: studentIds,
      ),
      parentParticipantName: parentName,
      linkedStudentIds: studentIds,
      parentParticipantUsernames: [
        if (username != null && username.trim().isNotEmpty)
          username.toLowerCase(),
        ...MessagingAccessService.parentLoginKeysForStudentIds(
          studentIds,
          parentName: parentName,
        ),
      ],
    );

    return _postAdminMessage(
      conversationId: conversationId,
      body: trimmedBody.isEmpty ? 'Voice message' : trimmedBody,
      subject: subject,
      attachments: attachments,
      relationshipStudentId: studentIds.isNotEmpty ? studentIds.first : null,
    );
  }

  /// Driver transport issue → school admin (messages) and route parents (messages + alerts).
  void deliverTransportIssueReport({
    required String reporterName,
    required String category,
    required String description,
  }) {
    final driverId = AuthService.resolvedLinkedDriverId;
    if (driverId == null || driverId.trim().isEmpty) return;

    final driver = DriverRegistryService.instance.lookupById(driverId);
    final subject = 'Transport alert: $category';
    final busLabel = driver != null
        ? '${driver.busNumber} · ${driver.routeName}'
        : 'School bus';
    final body = '$description\n\nReported by $reporterName · $busLabel';
    final schoolId = AuthService.activeSchoolId;

    for (final admin in ParentMessagingPolicy.adminContactsForSchool(
      schoolId,
    )) {
      final thread = _staffToStaffThreadIds(
        senderRole: AuthService.roleDriver,
        recipient: admin,
      );
      final conversationId = openOrCreateConversation(
        contactName: thread.contactName,
        role: thread.role,
        staffParticipantId: thread.staffId,
        counterpartyStaffId: thread.peerId,
      );
      _postAdminMessage(
        conversationId: conversationId,
        body: body,
        subject: subject,
      );
    }

    final routeStudentIds = TransportService.instance
        .passengersForDriver(driverId)
        .map((p) => p.studentId.trim().toUpperCase())
        .where((id) => id.isNotEmpty)
        .toSet();
    if (routeStudentIds.isEmpty) return;

    final parentNames = <String>{};
    for (final option in MessagingAccessService.parentsForSchool(schoolId)) {
      final onRoute = option.studentIds.any(
        (id) => routeStudentIds.contains(id.trim().toUpperCase()),
      );
      if (!onRoute) continue;
      parentNames.add(option.parentName);
    }

    if (parentNames.isEmpty) return;

    final driverStaffId = StaffMemberOption.viewerCompositeStaffId(
      AuthService.roleDriver,
    );
    if (driverStaffId == null) return;

    final groupName = driver != null
        ? 'Transport · ${driver.busNumber}'
        : 'Transport alert';
    final conversationId = openOrCreateGroupConversation(
      parentNames: parentNames.toList(),
      staffIds: [driverStaffId],
      groupName: groupName,
    );
    _postAdminMessage(
      conversationId: conversationId,
      body: body,
      subject: subject,
    );
  }

  void syncChildFromRegistry(String studentId) {
    final record = StudentRegistryService.instance.lookupById(studentId);
    if (record == null) return;

    _relocateStudentOnRosters(record);

    if (record.homeroomTeacherId != null &&
        record.homeroomTeacherId!.trim().isNotEmpty) {
      assignHomeroomTeacherForClass(
        className: record.className,
        teacherId: record.homeroomTeacherId!,
        schoolId: record.schoolId,
      );
    }

    _ensureClassShell(record.className);
    _upsertStudentOnRoster(record);

    final existing = _childIndexForId(record.studentId);
    final profile = ChildProfile(
      studentId: record.studentId,
      name: record.fullName,
      grade: record.grade,
      className: record.className,
      section: ChildProfile.sectionFromClassName(record.className),
      teacher: _homeroomTeacherNames[record.className] ?? 'Staff',
      attendanceRate: 0.9,
    );
    if (existing >= 0) {
      _children[existing] = profile;
    } else {
      _children.add(profile);
    }

    syncStudentTransport(studentId);
    upsertStudentQrProfile(
      StudentQrProfile(
        id: record.studentId.toLowerCase(),
        name: record.fullName,
        className: record.className,
        qrCode: 'STUDENT:${record.studentId.toUpperCase()}',
      ),
    );
    if (SchoolDatabaseService.instance.isInitialized) {
      unawaited(
        SchoolDatabaseService.instance.syncStudentFromRegistry(studentId),
      );
    }
  }

  /// Links a transport-enabled student to the bus route for their transport ID.
  void syncStudentTransport(String studentId) {
    final record = StudentRegistryService.instance.lookupById(studentId);
    if (record == null) return;

    _childBusAssignments.removeWhere(
      (a) =>
          a.studentId?.toUpperCase() == record.studentId.toUpperCase() ||
          a.childName == record.fullName,
    );

    if (!record.transportEnabled) {
      SchoolDatabaseService.instance.repository.removeTransportForStudent(
        record.studentId,
      );
      return;
    }

    final driverId = DriverRegistryService.instance
        .driverIdForTransportReference(record.transportId);
    if (driverId != null) {
      final route = routeForDriverId(driverId);
      if (route != null) {
        final stopName = route.stops.isNotEmpty
            ? route.stops.first.name
            : route.routeName;
        _childBusAssignments.add(
          ChildBusAssignment(
            childName: record.fullName,
            studentId: record.studentId,
            routeId: route.id,
            stopName: stopName,
          ),
        );
      }
    }

    final db = SchoolDatabaseService.instance;
    final routeId = db.isInitialized && driverId != null
        ? IdUtils.routeIdForDriver(driverId)
        : db.routeIdForStudent(record.studentId);
    final legacyRouteId = routeId != null
        ? IdUtils.legacyRouteIdForSchemaRoute(routeId)
        : null;

    if (legacyRouteId != null &&
        !_childBusAssignments.any(
          (a) => a.studentId?.toUpperCase() == record.studentId.toUpperCase(),
        )) {
      final matchedRoute = _busRoutes[legacyRouteId];
      if (matchedRoute != null) {
        final stopName = matchedRoute.stops.isNotEmpty
            ? matchedRoute.stops.first.name
            : matchedRoute.routeName;
        _childBusAssignments.add(
          ChildBusAssignment(
            childName: record.fullName,
            studentId: record.studentId,
            routeId: matchedRoute.id,
            stopName: stopName,
          ),
        );
      }
    }

    final transportId = record.transportId?.trim();
    if (transportId != null &&
        transportId.isNotEmpty &&
        db.isInitialized &&
        routeId != null) {
      db.repository.upsertTransportAssignment(
        TransportAssignment(
          assignmentId: 'TR-${record.studentId}',
          studentId: record.studentId,
          routeId: routeId,
        ),
      );
    }
  }

  void removeStudentFromSchool(String studentId) {
    final normalized = studentId.trim().toUpperCase();
    for (final roster in _classRosters.values) {
      roster.removeWhere(
        (student) => student.registryStudentId?.toUpperCase() == normalized,
      );
    }
    _children.removeWhere((c) => c.studentId?.toUpperCase() == normalized);
  }

  /// Deactivates a teacher after homeroom classes are reassigned.
  bool deactivateTeacherWithReplacement({
    required String teacherId,
    required Map<String, String> homeroomReplacementsByClass,
  }) {
    final teacher = TeacherRegistryService.instance.lookupById(teacherId);
    if (teacher == null) return false;

    final homeroomClasses = TeacherRegistryService.instance.homeroomClassesFor(
      teacherId,
    );
    final leavingId = teacherId.trim().toUpperCase();
    for (final className in homeroomClasses) {
      final others = homeroomTeacherIdsForClass(
        className,
      ).where((id) => id.trim().toUpperCase() != leavingId).toList();
      if (others.isNotEmpty) {
        final keepId = others.first;
        for (final student in StudentRegistryService.instance.studentsForClass(
          className,
          schoolId: teacher.schoolId,
        )) {
          if (student.homeroomTeacherId?.trim().toUpperCase() != leavingId) {
            continue;
          }
          StudentRegistryService.instance.updateStudentPlacement(
            studentId: student.studentId,
            grade: student.grade,
            className: student.className,
            homeroomTeacherId: keepId,
          );
          syncChildFromRegistry(student.studentId);
        }
        continue;
      }
      final replacementId = homeroomReplacementsByClass[className];
      if (replacementId == null || replacementId.trim().isEmpty) return false;
      assignHomeroomTeacherForClass(
        className: className,
        teacherId: replacementId.trim(),
        schoolId: teacher.schoolId,
      );
      TeacherRegistryService.instance.assignHomeroomClass(
        replacementId.trim(),
        className,
      );
      SchoolDataService.instance.syncTeacherFromRegistry(
        TeacherRegistryService.instance.lookupById(replacementId.trim())!,
      );
      for (final student in StudentRegistryService.instance.studentsForClass(
        className,
        schoolId: teacher.schoolId,
      )) {
        StudentRegistryService.instance.updateStudentPlacement(
          studentId: student.studentId,
          grade: student.grade,
          className: student.className,
          homeroomTeacherId: replacementId.trim(),
        );
        syncChildFromRegistry(student.studentId);
      }
    }

    _teacherAssignments.removeWhere((link) => link['teacherId'] == teacherId);
    return TeacherRegistryService.instance.deactivateTeacher(teacherId);
  }

  void removeTeacherAssignments(String teacherId) {
    _teacherAssignments.removeWhere((link) => link['teacherId'] == teacherId);
  }

  /// Replaces all runtime class links for a teacher from registry assignments.
  void setTeacherAssignmentsFromRegistry(AdminTeacherRecord teacher) {
    final teacherId = teacher.teacherId.trim().toUpperCase();

    for (final entry in _homeroomTeacherIds.entries.toList()) {
      if (entry.value.trim().toUpperCase() != teacherId) continue;
      final stillHomeroom = teacher.classAssignments.any(
        (assignment) =>
            _classNamesMatch(assignment.className, entry.key) &&
            assignment.role == TeacherStaffRole.homeroomTeacher,
      );
      if (!stillHomeroom) {
        _homeroomTeacherIds.remove(entry.key);
        _homeroomTeacherNames.remove(entry.key);
      }
    }

    _teacherAssignments.removeWhere(
      (link) => (link['teacherId'] as String).trim().toUpperCase() == teacherId,
    );

    for (final assignment in teacher.classAssignments) {
      _ensureClassShell(assignment.className);
      if (assignment.role == TeacherStaffRole.homeroomTeacher) {
        assignHomeroomTeacherForClass(
          className: assignment.className,
          teacherId: teacher.teacherId,
          schoolId: teacher.schoolId,
        );
      }
      // Subjects apply for both homeroom and subject-teacher authority.
      final slots = _subjectSlotsForAssignment(teacher, assignment);
      for (final slot in slots) {
        _addTeacherAssignmentIfMissing(
          teacherId: teacher.teacherId,
          className: assignment.className,
          role: ClassTeacherRole.subject,
          subject: slot.subjectName,
        );
        _upsertClassSubjectTeacher(
          className: assignment.className,
          teacherId: teacher.teacherId,
          teacherName: teacher.fullName,
          subject: slot.subjectName,
        );
      }
    }

    _removeStaleSubjectTeachers(teacher);
    if (SchoolDatabaseService.instance.isInitialized) {
      unawaited(
        SchoolDatabaseService.instance.syncTeacherFromRegistry(
          teacher.teacherId,
        ),
      );
    }
  }

  void _upsertClassSubjectTeacher({
    required String className,
    required String teacherId,
    required String teacherName,
    required String subject,
  }) {
    final list = _classSubjectTeachers.putIfAbsent(className, () => []);
    final index = list.indexWhere((entry) => entry.subject == subject);
    final entry = ClassSubjectTeacher(
      subject: subject,
      teacherId: teacherId,
      teacherName: teacherName,
    );
    if (index >= 0) {
      list[index] = entry;
    } else {
      list.add(entry);
    }
  }

  List<SubjectTeachingSlot> _subjectSlotsForAssignment(
    AdminTeacherRecord teacher,
    TeacherClassAssignment assignment,
  ) {
    if (assignment.teachingSlots.isNotEmpty) {
      return assignment.teachingSlots;
    }
    // Legacy fallback only for subject-teacher rows with empty slots.
    if (assignment.role != TeacherStaffRole.subjectTeacher) {
      return const [];
    }
    return teacher.subjects
        .map(
          (name) => SubjectTeachingSlot(
            slotId: 'STA-LEG-${teacher.teacherId}-$name',
            subjectId: SchoolSubjects.resolveSubjectId(name),
            subjectName: name,
          ),
        )
        .toList();
  }

  void _removeStaleSubjectTeachers(AdminTeacherRecord teacher) {
    final classNames = teacher.classAssignments.map((a) => a.className).toSet();
    for (final className in classNames) {
      final list = _classSubjectTeachers[className];
      if (list == null) continue;
      final allowedSubjects = teacher.classAssignments
          .where(
            (assignment) => _classNamesMatch(assignment.className, className),
          )
          .expand(
            (assignment) => _subjectSlotsForAssignment(teacher, assignment),
          )
          .map((slot) => slot.subjectName)
          .toSet();
      list.removeWhere(
        (entry) =>
            entry.teacherId == teacher.teacherId &&
            !allowedSubjects.contains(entry.subject),
      );
    }
  }

  /// Assigns homeroom teacher to a class and links them in My Classes.
  void assignHomeroomTeacherForClass({
    required String className,
    required String teacherId,
    String? schoolId,
  }) {
    final teacher = TeacherRegistryService.instance.lookupById(teacherId);
    if (teacher == null) return;
    if (schoolId != null &&
        teacher.schoolId.toUpperCase() != schoolId.trim().toUpperCase()) {
      return;
    }

    _homeroomTeacherIds.putIfAbsent(className, () => teacher.teacherId);
    _homeroomTeacherNames.putIfAbsent(className, () => teacher.fullName);
    _ensureClassShell(className);
    _addTeacherAssignmentIfMissing(
      teacherId: teacher.teacherId,
      className: className,
      role: ClassTeacherRole.homeroom,
    );
  }

  void _relocateStudentOnRosters(AdminStudentRecord record) {
    for (final entry in _classRosters.entries) {
      if (entry.key == record.className) continue;
      entry.value.removeWhere(
        (student) =>
            student.registryStudentId?.toUpperCase() ==
            record.studentId.toUpperCase(),
      );
    }
  }

  /// Keeps homeroom class rosters and teacher assignments aligned with registries.
  void syncEnrollmentFromRegistry({String? schoolId}) {
    syncAllStudentsFromRegistry(schoolId: schoolId);
    for (final teacher in TeacherRegistryService.instance.visibleTeachers(
      schoolId: schoolId,
    )) {
      syncTeacherFromRegistry(teacher);
    }
  }

  void syncAllStudentsFromRegistry({String? schoolId}) {
    final students = StudentRegistryService.instance.visibleStudents(
      schoolId: schoolId,
    );
    for (final student in students) {
      syncChildFromRegistry(student.studentId);
    }
  }

  void syncTeacherFromRegistry(AdminTeacherRecord teacher) {
    setTeacherAssignmentsFromRegistry(teacher);
  }

  void _ensureClassShell(String className) {
    _classRosters.putIfAbsent(className, () => []);
    _classSchedules.putIfAbsent(className, () => 'Mon–Fri, 8:00 AM – 3:00 PM');
    _classRooms.putIfAbsent(className, () => 'Room TBD');
  }

  void ensureClassExists(String className) => _ensureClassShell(className);

  /// Drops an empty class shell so Academics no longer lists leftover names.
  void removeEmptyClassShell(String className) {
    final target = className.trim();
    if (target.isEmpty) return;

    bool matches(String raw) => _classNamesMatch(raw, target);

    final rosterKey = _classRosters.keys.where(matches).toList();
    for (final key in rosterKey) {
      if (_classRosters[key]?.isNotEmpty == true) return;
    }

    for (final key in rosterKey) {
      _classRosters.remove(key);
    }
    _classSchedules.removeWhere((key, _) => matches(key));
    _classRooms.removeWhere((key, _) => matches(key));
    _classSubjectTeachers.removeWhere((key, _) => matches(key));
    _homeroomTeacherIds.removeWhere((key, _) => matches(key));
    _homeroomTeacherNames.removeWhere((key, _) => matches(key));
    _teacherAssignments.removeWhere(
      (link) => matches('${link['className'] ?? ''}'),
    );
  }

  List<String> _parseAssignedClasses(String assignedClass) {
    return assignedClass
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
  }

  StudentRef _studentRefFromRecord(AdminStudentRecord record) {
    final roster = _classRosters[record.className] ?? const <StudentRef>[];
    final slug = _slugFromName(record.fullName);
    final shortGrade = _shortGradeLabel(record.className);
    StudentRef? cached;
    for (final student in roster) {
      if (student.registryStudentId?.toUpperCase() ==
              record.studentId.toUpperCase() ||
          student.id == slug ||
          student.name == record.fullName) {
        cached = student;
        break;
      }
    }

    final ref = StudentRef(
      id: slug,
      registryStudentId: record.studentId,
      name: record.fullName,
      grade: shortGrade,
      parentName: record.primaryParentName ?? cached?.parentName,
      parentPhone: record.primaryContactPhone,
    );
    ref.photoPath = record.photoPath ?? cached?.photoPath;
    return ref;
  }

  void _upsertStudentOnRoster(AdminStudentRecord record) {
    final roster = _classRosters[record.className]!;
    final updated = _studentRefFromRecord(record);
    final existingIndex = roster.indexWhere(
      (student) =>
          student.registryStudentId?.toUpperCase() ==
              record.studentId.toUpperCase() ||
          student.id == updated.id ||
          student.name == record.fullName,
    );

    if (existingIndex >= 0) {
      roster[existingIndex] = updated;
    } else {
      roster.add(updated);
    }
  }

  String _slugFromName(String name) => name
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');

  String _shortGradeLabel(String className) {
    final match = RegExp(
      r'Grade\s*(\S+)',
      caseSensitive: false,
    ).firstMatch(className);
    return match?.group(1) ?? className;
  }

  void _addTeacherAssignmentIfMissing({
    required String teacherId,
    required String className,
    required ClassTeacherRole role,
    String? subject,
  }) {
    final exists = _teacherAssignments.any(
      (link) =>
          link['teacherId'] == teacherId &&
          link['className'] == className &&
          link['role'] == role,
    );
    if (exists) return;

    final entry = <String, dynamic>{
      'teacherId': teacherId,
      'className': className,
      'role': role,
    };
    if (subject != null && subject.isNotEmpty) {
      entry['subject'] = subject;
    }
    _teacherAssignments.add(entry);
  }

  List<String> getAllClassNames() {
    final names = <String>[];
    void add(String raw) {
      final className = raw.trim();
      if (className.isEmpty) return;
      if (names.any((existing) => _classNamesMatch(existing, className))) {
        return;
      }
      names.add(className);
    }

    final schoolId = AuthService.activeSchoolId?.trim();
    final sid = (schoolId == null || schoolId.isEmpty) ? null : schoolId;
    for (final className in StudentRegistryService.instance.classNamesForSchool(
      sid,
    )) {
      add(className);
    }
    for (final className in SchoolRegistryService.instance.sectionsForSchool(
      sid,
    )) {
      add(className);
    }
    for (final teacher in TeacherRegistryService.instance.visibleTeachers(
      schoolId: sid,
    )) {
      for (final className in teacher.assignedClassNames) {
        add(className);
      }
    }
    for (final key in _classRosters.keys) {
      add(key);
    }
    names.sort();
    return names;
  }

  ChildProfile? getChildById(String studentId) {
    try {
      return _withLiveAttendance(
        _children.firstWhere((c) => studentIdsMatch(c.studentId, studentId)),
      );
    } catch (_) {
      return null;
    }
  }

  ChildProfile? getChildByName(String name) {
    for (final child in _children) {
      if (child.name == name) return _withLiveAttendance(child);
    }
    final record = StudentRegistryService.instance.lookupByName(name);
    if (record != null) return getChildById(record.studentId);
    return null;
  }

  bool _announcementBelongsToActiveSchool(Announcement item) {
    final sid = (AuthService.activeSchoolId ?? '').trim().toUpperCase();
    if (sid.isEmpty) return false;
    if (DemoContent.isRealSchool(sid) &&
        DemoContent.isSampleAnnouncement(
          id: item.id,
          title: item.title,
          author: item.author,
        )) {
      return false;
    }
    if (DemoContent.isRealSchool(sid) &&
        DemoContent.sampleStaffNames.contains(
          item.author.trim().toLowerCase(),
        )) {
      return false;
    }
    if (DemoContent.isRealSchool(sid) &&
        item.author.trim().toLowerCase() == 'school calendar') {
      return false;
    }
    if (_dateBeforeSchoolOpened(item.date, sid)) return false;
    final itemSchool = (item.schoolId ?? '').trim().toUpperCase();
    if (itemSchool.isEmpty) {
      return !DemoContent.isRealSchool(sid);
    }
    return itemSchool == sid;
  }

  List<Announcement> getAnnouncements() {
    final sorted = _announcements
        .where(_announcementBelongsToActiveSchool)
        .toList();
    sorted.sort((a, b) {
      // Newest posts always on top; pinned stays above unpinned of same age.
      final byDate = b.date.compareTo(a.date);
      if (byDate != 0) return byDate;
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return _priorityRank(a.priority).compareTo(_priorityRank(b.priority));
    });
    return List.unmodifiable(sorted);
  }

  List<Announcement> getAnnouncementsForRole(String? roleKey) {
    return getAnnouncements()
        .where((a) => a.isVisibleToRole(roleKey))
        .toList(growable: false);
  }

  int _priorityRank(AnnouncementPriority priority) {
    return switch (priority) {
      AnnouncementPriority.urgent => 0,
      AnnouncementPriority.important => 1,
      AnnouncementPriority.normal => 2,
    };
  }

  Announcement? getAnnouncement(String id) {
    try {
      return _announcements.firstWhere((a) => a.id == id);
    } catch (_) {
      return null;
    }
  }

  void addAnnouncement({
    required String title,
    required String body,
    required String author,
    String? audience,
    List<String>? audienceKeys,
    AnnouncementPriority priority = AnnouncementPriority.normal,
    List<AnnouncementAttachment> attachments = const [],
    bool isPinned = false,
  }) {
    final keys =
        audienceKeys ??
        [AnnouncementAudiences.normalizeLegacy(audience ?? 'All')];
    final fromRole = AuthService.currentUser?.roleKey ?? AuthService.roleAdmin;
    _announcements.insert(
      0,
      Announcement(
        id: '${_nextAnnouncementId++}',
        title: title.trim(),
        body: body.trim(),
        author: author,
        date: DateTime.now(),
        audienceKeys: keys,
        priority: priority,
        attachments: attachments,
        isPinned: isPinned,
        createdByRole: fromRole,
        createdByAuthor: author,
        schoolId: AuthService.activeSchoolId,
      ),
    );

    _notifyByAudiences(
      audienceKeys: keys,
      title: 'New announcement',
      body: '$author: $title',
      type: NotificationType.announcement,
      fromRole: fromRole,
      fromName: author,
    );
    _persistSchoolContent();
  }

  List<StudentGradeReport> getAllGradeReports() {
    return [
      for (final report in _gradeReports)
        if (_gradeReportOnActiveSchool(report)) report,
    ];
  }

  StudentGradeReport? getGradeReportForStudentId(String studentId) {
    final reports = gradeReportsForStudent(studentId);
    return reports.isEmpty ? null : reports.first;
  }

  /// All term / year reports for one student (academic history).
  List<StudentGradeReport> gradeReportsForStudent(String studentId) {
    final normalized = studentId.trim().toUpperCase();
    final record = StudentRegistryService.instance.lookupById(studentId);
    final seen = <String>{};
    final out = <StudentGradeReport>[];
    for (final report in _gradeReports) {
      final matchId = report.studentId?.toUpperCase() == normalized;
      final matchName = record != null && report.studentName == record.fullName;
      if (!matchId && !matchName) continue;
      final key =
          '${report.academicYear}|${report.term}|${report.className}|${report.studentName}';
      if (!seen.add(key)) continue;
      out.add(report);
    }
    return out;
  }

  StudentGradeReport? getGradeReportForStudent(String studentName) {
    try {
      return _gradeReports.firstWhere((r) => r.studentName == studentName);
    } catch (_) {
      return null;
    }
  }

  List<StudentGradeReport> getGradeReportsForClass(String className) {
    final roster = getStudentsForClass(className);
    final schoolId = AuthService.activeSchoolId?.trim();
    final classReports = [
      for (final report in _gradeReports)
        if (_classNamesMatch(report.className, className) &&
            _gradeReportVisibleOnSchool(report, schoolId))
          report,
    ];

    if (roster.isEmpty) {
      return classReports;
    }

    return [
      for (final student in roster)
        _rosterGradeReport(student, className, classReports),
    ];
  }

  StudentGradeReport _rosterGradeReport(
    StudentRef student,
    String className,
    List<StudentGradeReport> classReports,
  ) {
    for (final report in classReports) {
      if (_gradeReportMatchesRosterStudent(
        report,
        studentName: student.name,
        studentId: student.inviteStudentId,
      )) {
        return report.copyWith(
          studentName: student.name,
          className: className,
          studentId: student.inviteStudentId,
        );
      }
    }
    return StudentGradeReport(
      studentName: student.name,
      className: className,
      term: 'Term 1',
      studentId: student.inviteStudentId,
      subjects: const [],
    );
  }

  List<StudentGradeReport> _gradeReportsVisibleToCurrentUser(
    List<StudentGradeReport> reports,
  ) {
    final user = AuthService.currentUser;
    if (user?.roleKey != AuthService.roleStudent) return reports;
    final ids = AuthService.activeLinkedStudentIds();
    if (ids.isEmpty) return const [];
    return [
      for (final report in reports)
        if (ids.any((id) => studentIdsMatch(id, report.studentId))) report,
    ];
  }

  List<StudentGradeReport> getGradeReportsForParent() {
    final childIds = getChildren()
        .map((c) => c.studentId)
        .whereType<String>()
        .toList();
    final childNames = getChildren().map((c) => c.name).toSet();
    final schoolId = AuthService.activeSchoolId?.trim();
    return _gradeReports
        .where(
          (r) =>
              (schoolId == null ||
                  schoolId.isEmpty ||
                  _studentForAdminGradeQueue(r, schoolId: schoolId) != null) &&
              (childIds.any((id) => studentIdsMatch(id, r.studentId)) ||
                  childNames.contains(r.studentName)),
        )
        .map(_parentVisibleGradeReport)
        .where((report) => report.subjects.isNotEmpty)
        .toList();
  }

  StudentGradeReport _parentVisibleGradeReport(StudentGradeReport report) {
    final published = report.subjects
        .where((subject) => subject.isVisibleToParent)
        .toList();
    if (!report.reportCardPublished) {
      return report.copyWith(
        subjects: published,
        clearHomeroomComment: true,
        clearPrincipalComment: true,
        reportCardPublished: false,
      );
    }
    return report.copyWith(subjects: published);
  }

  final List<ChildBusAssignment> _childBusAssignments = [
    ChildBusAssignment(
      childName: 'Sara Bekele',
      studentId: 'STU-1001',
      routeId: 'route-bole',
      stopName: 'Bole Medhanialem',
    ),
    ChildBusAssignment(
      childName: 'Kidus Bekele',
      studentId: 'STU-1002',
      routeId: 'route-piassa',
      stopName: 'Piassa Square',
    ),
  ];

  final Map<String, BusRoute> _busRoutes = {
    'route-bole': BusRoute(
      id: 'route-bole',
      busNumber: 'Bus 12',
      driverName: 'Alemayehu T.',
      plateNumber: 'AA-3-45678',
      routeName: 'Bole → School',
      currentStopIndex: 1,
      tripStatus: TripStatus.inProgress,
      progressToNextStop: 0.45,
      stops: [
        BusStop(
          name: 'Bole Airport Area',
          scheduledTime: '7:00 AM',
          students: ['Marta Kebede'],
          latitude: 8.9779,
          longitude: 38.7993,
          status: StopStatus.completed,
        ),
        BusStop(
          name: 'Bole Medhanialem',
          scheduledTime: '7:15 AM',
          students: ['Sara Bekele', 'Daniel Tesfaye'],
          latitude: 8.9932,
          longitude: 38.7894,
          status: StopStatus.current,
          etaMinutes: 6,
        ),
        BusStop(
          name: 'CMC Michael',
          scheduledTime: '7:30 AM',
          students: ['Hanna Girma'],
          latitude: 9.0120,
          longitude: 38.7610,
          status: StopStatus.pending,
        ),
        BusStop(
          name: 'Maya School',
          scheduledTime: '7:50 AM',
          students: [],
          latitude: 9.0200,
          longitude: 38.7500,
          status: StopStatus.pending,
        ),
      ],
    ),
    'route-piassa': BusRoute(
      id: 'route-piassa',
      busNumber: 'Bus 07',
      driverName: 'Tadesse M.',
      plateNumber: 'AA-2-11223',
      routeName: 'Piassa → School',
      currentStopIndex: 0,
      tripStatus: TripStatus.inProgress,
      progressToNextStop: 0.7,
      stops: [
        BusStop(
          name: 'Piassa Square',
          scheduledTime: '7:10 AM',
          students: ['Kidus Bekele'],
          latitude: 9.0310,
          longitude: 38.7500,
          status: StopStatus.current,
          etaMinutes: 3,
        ),
        BusStop(
          name: 'Arat Kilo',
          scheduledTime: '7:25 AM',
          students: ['Abel Haile'],
          latitude: 9.0325,
          longitude: 38.7610,
          status: StopStatus.pending,
        ),
        BusStop(
          name: 'Maya School',
          scheduledTime: '7:45 AM',
          students: [],
          latitude: 9.0200,
          longitude: 38.7500,
          status: StopStatus.pending,
        ),
      ],
    ),
  };

  List<ChildBusAssignment> getChildBusAssignments() =>
      List.unmodifiable(_childBusAssignments);

  ChildBusAssignment? getBusAssignmentForStudent(String studentId) {
    final normalized = studentId.trim().toUpperCase();
    try {
      return _childBusAssignments.firstWhere(
        (a) => a.studentId?.toUpperCase() == normalized,
      );
    } catch (_) {
      final child = getChildById(studentId);
      if (child != null) return getBusAssignmentForChild(child.name);
      return null;
    }
  }

  ChildBusAssignment? getBusAssignmentForChild(String childName) {
    try {
      return _childBusAssignments.firstWhere((a) => a.childName == childName);
    } catch (_) {
      return null;
    }
  }

  BusRoute? getBusRoute(String routeId) => _busRoutes[routeId];

  List<BusRoute> getAllBusRoutes() => _busRoutes.values.toList();

  /// Resolves a map route for a driver — matches seeded routes or builds one
  /// from the driver registry (e.g. after admin registration or parent bus link).
  BusRoute? routeForDriverId(String driverId) {
    final id = driverId.trim().toUpperCase();
    final driver = DriverRegistryService.instance.lookupById(id);
    if (driver == null) return null;

    for (final route in _busRoutes.values) {
      if (route.driverName == driver.fullName ||
          route.plateNumber == driver.plateNumber ||
          route.busNumber == driver.busNumber) {
        return route;
      }
    }

    final syntheticKey = 'route-${id.toLowerCase()}';
    return _busRoutes.putIfAbsent(
      syntheticKey,
      () => _syntheticRouteForDriver(driver, syntheticKey),
    );
  }

  BusRoute _syntheticRouteForDriver(AdminDriverRecord driver, String routeKey) {
    final parts = DriverRegistryService.parseRoute(driver.routeName);
    final startName = parts.from.isNotEmpty
        ? parts.from
        : driver.routeName.split('→').first.trim();
    final throughName = parts.through.trim();
    final endName = parts.to.isNotEmpty ? parts.to : 'Maya School';

    final stops = <BusStop>[
      BusStop(
        name: startName.isEmpty ? 'Route start' : startName,
        scheduledTime: '7:00 AM',
        students: const [],
        latitude: 8.9932,
        longitude: 38.7894,
        status: StopStatus.current,
        etaMinutes: 8,
      ),
      if (throughName.isNotEmpty)
        BusStop(
          name: throughName,
          scheduledTime: '7:25 AM',
          students: const [],
          latitude: 9.0120,
          longitude: 38.7610,
          status: StopStatus.pending,
        ),
      BusStop(
        name: endName,
        scheduledTime: '7:50 AM',
        students: const [],
        latitude: 9.0200,
        longitude: 38.7500,
        status: StopStatus.pending,
      ),
    ];

    return BusRoute(
      id: routeKey,
      busNumber: driver.busNumber,
      driverName: driver.fullName,
      plateNumber: driver.plateNumber,
      routeName: driver.routeName,
      tripStatus: TripStatus.inProgress,
      currentStopIndex: 0,
      progressToNextStop: 0.35,
      stops: stops,
    );
  }

  BusRoute getDriverRoute() {
    final linkedId = AuthService.resolvedLinkedDriverId;
    if (linkedId != null) {
      final route = routeForDriverId(linkedId);
      if (route != null) return route;
    }
    return _busRoutes['route-bole']!;
  }

  void _refreshStopStatuses(BusRoute route) {
    for (var i = 0; i < route.stops.length; i++) {
      if (route.tripStatus == TripStatus.completed) {
        route.stops[i].status = StopStatus.completed;
      } else if (i < route.currentStopIndex) {
        route.stops[i].status = StopStatus.completed;
      } else if (i == route.currentStopIndex) {
        route.stops[i].status = StopStatus.current;
      } else {
        route.stops[i].status = StopStatus.pending;
      }
    }
  }

  void simulateBusMovement() {
    for (final route in _busRoutes.values) {
      if (route.tripStatus != TripStatus.inProgress) continue;

      final previousIndex = route.currentStopIndex;
      route.progressToNextStop += 0.15;
      if (route.progressToNextStop >= 1) {
        route.progressToNextStop = 0;
        route.currentStopIndex++;
        if (route.currentStopIndex >= route.stops.length - 1) {
          route.currentStopIndex = route.stops.length - 1;
          route.tripStatus = TripStatus.completed;
          route.progressToNextStop = 1;
        }
      }

      final current = route.currentStop;
      if (current != null && route.tripStatus == TripStatus.inProgress) {
        current.etaMinutes = ((1 - route.progressToNextStop) * 8).round().clamp(
          1,
          12,
        );
      }
      _refreshStopStatuses(route);

      if (route.currentStopIndex != previousIndex) {
        _maybeNotifySchoolArrival(route);
      }
      if (route.tripStatus == TripStatus.completed &&
          previousIndex < route.stops.length - 1) {
        _maybeNotifySchoolArrival(route);
      }
    }
  }

  void startDriverRoute() {
    final route = getDriverRoute();
    _busArrivalNotified.remove(route.id);
    route.tripStatus = TripStatus.inProgress;
    route.currentStopIndex = 0;
    route.progressToNextStop = 0;
    _refreshStopStatuses(route);
  }

  void markStopComplete() {
    final route = getDriverRoute();
    if (route.tripStatus == TripStatus.notStarted) return;

    route.progressToNextStop = 0;
    route.currentStopIndex++;
    if (route.currentStopIndex >= route.stops.length - 1) {
      route.currentStopIndex = route.stops.length - 1;
      route.tripStatus = TripStatus.completed;
      route.progressToNextStop = 1;
    }
    _refreshStopStatuses(route);
    _maybeNotifySchoolArrival(route);
  }

  void _maybeNotifySchoolArrival(BusRoute route) {
    if (route.tripStatus != TripStatus.completed) return;
    if (_busArrivalNotified.contains(route.id)) return;
    _busArrivalNotified.add(route.id);

    final schoolStop = route.stops.isNotEmpty ? route.stops.last : null;
    if (schoolStop == null) return;

    final childrenOnRoute = _childBusAssignments
        .where((a) => a.routeId == route.id)
        .toList();

    for (final assignment in childrenOnRoute) {
      final childName = assignment.childName;
      final studentId =
          (assignment.studentId ??
                  StudentRegistryService.instance
                      .lookupByName(childName)
                      ?.studentId)
              ?.trim();
      if (studentId == null || studentId.isEmpty) continue;
      NotificationService.instance.push(
        title: 'Arrived at school',
        body:
            '$childName reached ${schoolStop.name} on ${route.busNumber} (${route.routeName}).',
        type: NotificationType.bus,
        fromRole: AuthService.roleDriver,
        fromName: route.driverName,
        recipientRole: AuthService.roleParent,
        targetStudentId: studentId,
        showOnMessagesBadge: false,
      );
    }
    _persistSchoolContent();
  }

  void endDriverRoute() {
    final route = getDriverRoute();
    route.tripStatus = TripStatus.completed;
    route.currentStopIndex = route.stops.length - 1;
    route.progressToNextStop = 1;
    _refreshStopStatuses(route);
  }

  final List<FeeRecord> _fees = [
    FeeRecord(
      id: 'fee-1',
      studentName: 'Sara Bekele',
      studentId: 'STU-1001',
      title: 'Tuition - Term 1',
      amount: 12500,
      dueDate: DateTime.now().add(const Duration(days: 14)),
      term: 'Term 1',
    ),
    FeeRecord(
      id: 'fee-2',
      studentName: 'Sara Bekele',
      studentId: 'STU-1001',
      title: 'Transport Fee',
      amount: 1800,
      dueDate: DateTime.now().subtract(const Duration(days: 3)),
      term: 'Term 1',
      status: FeeStatus.overdue,
    ),
    FeeRecord(
      id: 'fee-3',
      studentName: 'Kidus Bekele',
      studentId: 'STU-1002',
      title: 'Tuition - Term 1',
      amount: 9800,
      dueDate: DateTime.now().add(const Duration(days: 21)),
      term: 'Term 1',
    ),
    FeeRecord(
      id: 'fee-4',
      studentName: 'Kidus Bekele',
      studentId: 'STU-1002',
      title: 'Activity Fee',
      amount: 450,
      dueDate: DateTime.now().subtract(const Duration(days: 30)),
      term: 'Term 1',
      status: FeeStatus.paid,
      paidVia: 'Telebirr',
      paidDate: DateTime.now().subtract(const Duration(days: 10)),
    ),
    FeeRecord(
      id: 'fee-5',
      studentName: 'Daniel Tesfaye',
      studentId: 'STU-1003',
      title: 'Tuition - Term 1',
      amount: 12500,
      dueDate: DateTime.now().add(const Duration(days: 7)),
      term: 'Term 1',
    ),
  ];

  /// Sample invoices shipped with the app. They belong to school TB-001 only.
  static bool isBuiltInDemoFee(FeeRecord fee) {
    return RegExp(r'^fee-[1-5]$', caseSensitive: false).hasMatch(fee.id.trim());
  }

  /// Fees for the signed-in school. Sample invoices stay on TB-001.
  List<FeeRecord> feesForSchool(String? schoolId) {
    final sid = (schoolId ?? '').trim().toUpperCase();
    if (sid.isEmpty) {
      return _fees.where(isBuiltInDemoFee).toList(growable: false);
    }
    final students = StudentRegistryService.instance.studentsForSchool(sid);
    final ids = <String>{
      for (final student in students)
        if (student.studentId.trim().isNotEmpty)
          student.studentId.trim().toUpperCase(),
    };
    final names = <String>{
      for (final student in students) student.fullName.trim().toLowerCase(),
    };
    return _fees
        .where((fee) {
          if (isBuiltInDemoFee(fee)) return sid == 'TB-001';
          final feeStudent = fee.studentId?.trim().toUpperCase() ?? '';
          if (feeStudent.isNotEmpty) return ids.contains(feeStudent);
          final name = fee.studentName.trim().toLowerCase();
          return name.isNotEmpty && names.contains(name);
        })
        .toList(growable: false);
  }

  /// Cloud push must send this school only, never the whole device snapshot.
  List<FeeRecord> feesForCloudPush() {
    final sid = AuthService.activeSchoolId;
    return feesForSchool(sid)
        .where((fee) {
          if (!DemoContent.isRealSchool(sid)) return true;
          return !isBuiltInDemoFee(fee);
        })
        .toList(growable: false);
  }

  List<FeeRecord> getAllFees() {
    final sid = AuthService.activeSchoolId?.trim();
    if (sid == null || sid.isEmpty) {
      return _fees.where(isBuiltInDemoFee).toList(growable: false);
    }
    return List.unmodifiable(feesForSchool(sid));
  }

  List<FeeRecord> getFeesForParent() {
    final children = getChildren();
    final childIds = children
        .map((c) => c.studentId?.trim().toUpperCase())
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();
    final childNames = children.map((c) => c.name.trim()).toSet();
    return getAllFees().where((f) {
      final sid = f.studentId?.trim().toUpperCase();
      if (sid != null && sid.isNotEmpty) {
        return childIds.contains(sid);
      }
      return childNames.contains(f.studentName.trim());
    }).toList();
  }

  PaymentSummary getPaymentSummary({bool parentOnly = true}) {
    final fees = parentOnly ? getFeesForParent() : getAllFees();
    final due = fees
        .where((f) => f.status != FeeStatus.paid)
        .fold<double>(0, (sum, f) => sum + f.amount);
    final paid = fees
        .where((f) => f.status == FeeStatus.paid)
        .fold<double>(0, (sum, f) => sum + f.amount);
    final overdue = fees.where((f) => f.status == FeeStatus.overdue).length;
    return PaymentSummary(
      totalDue: due,
      totalPaid: paid,
      overdueCount: overdue,
    );
  }

  bool payFee(String feeId, String method) {
    try {
      final visible = AuthService.currentUser?.roleKey == AuthService.roleParent
          ? getFeesForParent()
          : getAllFees();
      final fee = visible.cast<FeeRecord?>().firstWhere(
        (f) => f!.id == feeId,
        orElse: () => null,
      );
      if (fee == null || fee.isPaid) return false;

      fee.status = FeeStatus.paid;
      fee.paidVia = method;
      fee.paidDate = DateTime.now();

      final parentName = AuthService.displayNameForRole(AuthService.roleParent);
      NotificationService.instance.push(
        title: 'Fee payment received',
        body:
            '$parentName paid ${fee.title} for ${fee.studentName} via $method.',
        type: NotificationType.fee,
        fromRole: AuthService.roleParent,
        fromName: parentName,
        recipientRole: AuthService.roleAdmin,
        showOnMessagesBadge: false,
      );
      _persistSchoolContent();
      return true;
    } catch (_) {
      return false;
    }
  }

  final List<CalendarEvent> _calendarEvents = [
    CalendarEvent(
      id: 'cal-1',
      title: 'Mid-Term Exams Begin',
      description: 'Grade 4 and 5 mid-term examinations start today.',
      date: DateTime(2026, 6, 20),
      type: CalendarEventType.exam,
      time: '8:00 AM',
      audience: 'Students',
    ),
    CalendarEvent(
      id: 'cal-2',
      title: 'Parent-Teacher Meeting',
      description: 'Quarterly meeting in the main hall.',
      date: DateTime(2026, 6, 20),
      type: CalendarEventType.meeting,
      time: '3:00 PM',
      audience: 'Parents',
      autoAnnounce: true,
    ),
    CalendarEvent(
      id: 'cal-3',
      title: 'Sports Day',
      description: 'Inter-class football and athletics competition.',
      date: DateTime(2026, 6, 25),
      type: CalendarEventType.sports,
      time: '9:00 AM',
    ),
    CalendarEvent(
      id: 'cal-4',
      title: 'Science Fair',
      description: 'Grade 4A project presentations in Room 12.',
      date: DateTime(2026, 6, 18),
      type: CalendarEventType.classEvent,
      time: '10:00 AM',
      audience: 'Grade 4A',
    ),
    CalendarEvent(
      id: 'cal-5',
      title: 'Public Holiday',
      description: 'School closed — national holiday.',
      date: DateTime(2026, 6, 28),
      type: CalendarEventType.holiday,
    ),
    CalendarEvent(
      id: 'cal-6',
      title: 'Staff Planning Day',
      description: 'No classes for students. Staff curriculum planning.',
      date: DateTime(2026, 6, 30),
      type: CalendarEventType.meeting,
      audience: 'Teachers',
    ),
    CalendarEvent(
      id: 'cal-7',
      title: 'Math Quiz - Grade 5B',
      description: 'Weekly mathematics assessment.',
      date: DateTime(2026, 6, 22),
      type: CalendarEventType.exam,
      time: '11:00 AM',
      audience: 'Grade 5B',
      autoAnnounce: true,
    ),
  ];

  int _nextCalendarId = 100;
  bool _ethiopianHolidaysSynced = false;

  final List<StudentQrProfile> _studentQrProfiles = [
    StudentQrProfile(
      id: 'sara-bekele',
      name: 'Sara Bekele',
      className: 'Grade 4A',
      qrCode: 'STUDENT:sara-bekele',
    ),
    StudentQrProfile(
      id: 'kidus-bekele',
      name: 'Kidus Bekele',
      className: 'Grade 2C',
      qrCode: 'STUDENT:kidus-bekele',
    ),
    StudentQrProfile(
      id: 'daniel-tesfaye',
      name: 'Daniel Tesfaye',
      className: 'Grade 4A',
      qrCode: 'STUDENT:daniel-tesfaye',
    ),
    StudentQrProfile(
      id: 'hanna-girma',
      name: 'Hanna Girma',
      className: 'Grade 4A',
      qrCode: 'STUDENT:hanna-girma',
    ),
    StudentQrProfile(
      id: 'liya-solomon',
      name: 'Liya Solomon',
      className: 'Grade 5B',
      qrCode: 'STUDENT:liya-solomon',
    ),
  ];

  final List<QrScanRecord> _qrScanHistory = [
    QrScanRecord(
      studentId: 'sara-bekele',
      studentName: 'Sara Bekele',
      className: 'Grade 4A',
      action: QrScanAction.entry,
      time: DateTime(2026, 6, 20, 7, 45),
      scannedBy: 'Gate Staff',
    ),
    QrScanRecord(
      studentId: 'daniel-tesfaye',
      studentName: 'Daniel Tesfaye',
      className: 'Grade 4A',
      action: QrScanAction.entry,
      time: DateTime(2026, 6, 20, 7, 52),
      scannedBy: 'Miss Belen',
    ),
  ];

  List<CalendarEvent> getCalendarEvents() {
    ensureEthiopianHolidaysSynced();
    return List.unmodifiable(_calendarEvents);
  }

  List<CalendarEvent> getEventsForDay(DateTime day) {
    ensureEthiopianHolidaysSynced();
    return _calendarEvents.where((event) {
      return event.date.year == day.year &&
          event.date.month == day.month &&
          event.date.day == day.day;
    }).toList();
  }

  List<CalendarEvent> getEventsForMonth(DateTime month) {
    return _calendarEvents.where((event) {
      return event.date.year == month.year && event.date.month == month.month;
    }).toList();
  }

  /// Demo cards (Sara Bekele and the other seed students) are only for the
  /// public demo school, and only when that school has no real roster.
  bool _allowSeedQrProfiles() {
    final sid = AuthService.scopedSchoolId();
    if (sid == null) return true;
    if (StudentRegistryService.instance.visibleStudents().isNotEmpty) {
      return false;
    }
    return sid == AuthService.demoStudentSchoolId;
  }

  List<StudentQrProfile> _profilesFromRoster(
    List<AdminStudentRecord> students,
  ) {
    final sorted = List<AdminStudentRecord>.from(students)
      ..sort((a, b) => a.fullName.compareTo(b.fullName));
    return [
      for (final student in sorted)
        StudentQrProfile(
          id: student.studentId.toLowerCase(),
          name: student.fullName,
          className: student.className,
          qrCode: TransportService.qrCodeForStudentId(student.studentId),
        ),
    ];
  }

  List<StudentQrProfile> getAllStudentQrProfiles() {
    final roster = StudentRegistryService.instance.visibleStudents();
    if (roster.isNotEmpty) {
      return List.unmodifiable(_profilesFromRoster(roster));
    }
    if (_allowSeedQrProfiles()) {
      return List.unmodifiable(_studentQrProfiles);
    }
    return const [];
  }

  void upsertStudentQrProfile(StudentQrProfile profile) {
    final idx = _studentQrProfiles.indexWhere(
      (p) =>
          p.id == profile.id ||
          p.qrCode.toLowerCase() == profile.qrCode.toLowerCase(),
    );
    if (idx >= 0) {
      _studentQrProfiles[idx] = profile;
    } else {
      _studentQrProfiles.add(profile);
    }
  }

  List<StudentQrProfile> getStudentQrProfilesForClass(String className) {
    return getAllStudentQrProfiles()
        .where((profile) => _classNamesMatch(profile.className, className))
        .toList();
  }

  List<StudentQrProfile> getStudentQrProfilesForClasses(
    List<String> classNames,
  ) {
    final allowed = classNames
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty)
        .toList();
    if (allowed.isEmpty) return const [];
    final seen = <String>{};
    final profiles = <StudentQrProfile>[];
    for (final profile in getAllStudentQrProfiles()) {
      final inClass = allowed.any(
        (name) => _classNamesMatch(profile.className, name),
      );
      if (!inClass) continue;
      if (!seen.add(profile.id.trim().toUpperCase())) continue;
      profiles.add(profile);
    }
    return profiles;
  }

  /// Classes a teacher may scan. An explicit class wins. Otherwise only the
  /// signed-in teacher's own classes — never the whole school.
  List<String> teacherQrClassNames({String? scopedClassName}) {
    final scoped = scopedClassName?.trim();
    if (scoped != null && scoped.isNotEmpty) return [scoped];

    final names = <String>{};
    final user = AuthService.currentUser;
    if (user?.roleKey == AuthService.roleTeacher) {
      for (final name in AuthService.accessClassNamesForSync()) {
        final trimmed = name.trim();
        if (trimmed.isNotEmpty) names.add(trimmed);
      }
    }
    final teacherId = user?.linkedTeacherId?.trim();
    if (teacherId != null && teacherId.isNotEmpty) {
      for (final assignment in getClassAssignmentsForTeacher(teacherId)) {
        final trimmed = assignment.className.trim();
        if (trimmed.isNotEmpty) names.add(trimmed);
      }
    }
    return names.toList();
  }

  List<StudentQrProfile> getStudentQrProfilesForParent() {
    final children = getChildren();
    final childIds = children
        .map((c) => c.studentId?.trim().toUpperCase())
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();
    final childNames = children.map((c) => c.name.trim()).toSet();
    return getAllStudentQrProfiles().where((s) {
      final sid = s.id.trim().toUpperCase();
      if (sid.isNotEmpty && childIds.contains(sid)) return true;
      return childNames.contains(s.name.trim());
    }).toList();
  }

  StudentQrProfile? findStudentByQrCode(String code) {
    final normalized = code.trim();
    if (normalized.isEmpty) return null;
    final upper = normalized.toUpperCase();
    if (upper.startsWith('STUDENT:')) {
      final id = normalized.substring('STUDENT:'.length).trim();
      final record = StudentRegistryService.instance.lookupById(id);
      if (record != null) {
        return StudentQrProfile(
          id: record.studentId.toLowerCase(),
          name: record.fullName,
          className: record.className,
          qrCode: TransportService.qrCodeForStudentId(record.studentId),
        );
      }
      // A signed-in school must not fall through to Sara / Kidus / the
      // other built-in demo cards when the code is not on its roster.
      final sid = AuthService.scopedSchoolId();
      if (sid != null && sid != AuthService.demoStudentSchoolId) {
        return null;
      }
    }

    for (final profile in _studentQrProfiles) {
      if (profile.qrCode.toLowerCase() == normalized.toLowerCase()) {
        return profile;
      }
    }
    return null;
  }

  List<QrScanRecord> getQrScanHistory() {
    final history = _qrScanHistory.reversed.toList();
    if (_allowSeedQrProfiles() &&
        StudentRegistryService.instance.visibleStudents().isEmpty) {
      return List.unmodifiable(history);
    }
    final ids = StudentRegistryService.instance
        .visibleStudents()
        .map((student) => student.studentId.trim().toUpperCase())
        .where((id) => id.isNotEmpty)
        .toSet();
    if (ids.isEmpty) return const [];
    return List.unmodifiable(
      history.where(
        (record) => ids.contains(record.studentId.trim().toUpperCase()),
      ),
    );
  }

  String? recordQrScan({
    required String qrCode,
    required QrScanAction action,
    required String scannedBy,
    String? allowedClassName,
    List<String>? allowedClassNames,
    bool syncAttendance = false,
  }) {
    final student = findStudentByQrCode(qrCode);
    if (student == null) return 'Invalid QR code';

    final allowed = <String>[
      if (allowedClassName != null && allowedClassName.trim().isNotEmpty)
        allowedClassName.trim(),
      if (allowedClassNames != null)
        for (final name in allowedClassNames)
          if (name.trim().isNotEmpty) name.trim(),
    ];
    if (allowedClassNames != null ||
        (allowedClassName != null && allowedClassName.trim().isNotEmpty)) {
      final inClass = allowed.any(
        (name) =>
            StudentRegistryService.classNamesMatch(student.className, name),
      );
      if (!inClass) return 'wrong_class';
    }

    if (syncAttendance) {
      final attendanceError = _syncAttendanceFromQrScan(
        studentName: student.name,
        className: student.className,
        studentId: student.id,
        action: action,
        scannedBy: scannedBy,
      );
      if (attendanceError != null) return attendanceError;
    }

    _qrScanHistory.add(
      QrScanRecord(
        studentId: student.id,
        studentName: student.name,
        className: student.className,
        action: action,
        time: DateTime.now(),
        scannedBy: scannedBy,
      ),
    );

    final scannerRole =
        AuthService.currentUser?.roleKey ?? AuthService.roleTeacher;
    NotificationService.instance.push(
      title: 'QR ${_qrScanActionLabel(action)} recorded',
      body: '$scannedBy scanned ${student.name} (${student.className}).',
      type: NotificationType.qrScan,
      fromRole: scannerRole,
      fromName: scannedBy,
      recipientRole: AuthService.roleParent,
      targetStudentId:
          StudentRegistryService.instance.lookupById(student.id)?.studentId ??
          student.id,
      targetClassName: student.className,
    );
    _persistSchoolContent();
    return null;
  }

  String? _syncAttendanceFromQrScan({
    required String studentName,
    required String className,
    required QrScanAction action,
    required String scannedBy,
    String? studentId,
  }) {
    final today = attendanceClock();
    final session = getAttendanceSession(className, today);
    if (session != null && session.locked) return 'locked';
    if (!attendanceTakingOpen(today)) return 'closed';
    final targetStatus = switch (action) {
      QrScanAction.present || QrScanAction.entry => AttendanceStatus.present,
      QrScanAction.late => AttendanceStatus.late,
      QrScanAction.absent || QrScanAction.exit => AttendanceStatus.absent,
    };

    final entries =
        session?.entries.map(_copyAttendanceEntry).toList() ??
        <StudentAttendanceEntry>[];

    final index = entries.indexWhere(
      (entry) => entry.matches(studentId: studentId, studentName: studentName),
    );
    if (index >= 0) {
      if (entries[index].status != targetStatus || !entries[index].taken) {
        entries[index].status = targetStatus;
        entries[index].updatedAt = DateTime.now();
        entries[index].taken = true;
      }
    } else {
      entries.add(
        StudentAttendanceEntry(
          studentName: studentName,
          studentId: studentId,
          status: targetStatus,
          updatedAt: DateTime.now(),
          taken: true,
        ),
      );
    }

    final saved = saveAttendanceSession(
      className: className,
      date: today,
      conductedBy: scannedBy,
      entries: entries,
    );
    if (!saved) return 'locked';
    return null;
  }

  String _qrScanActionLabel(QrScanAction action) {
    switch (action) {
      case QrScanAction.present:
        return 'Present';
      case QrScanAction.late:
        return 'Late';
      case QrScanAction.absent:
        return 'Absent';
      case QrScanAction.entry:
        return 'Entry';
      case QrScanAction.exit:
        return 'Exit';
    }
  }

  void updateStudentPhoto(String studentId, String? photoPath) {
    final key = studentId.trim().toUpperCase();
    for (final roster in _classRosters.values) {
      for (final student in roster) {
        if (student.id == studentId ||
            student.inviteStudentId.toUpperCase() == key ||
            (student.registryStudentId?.toUpperCase() == key)) {
          student.photoPath = photoPath;
          return;
        }
      }
    }
  }

  StudentRef? getStudentRef(String studentId) => getStudentById(studentId);

  bool addSubjectToGradeReport({
    required String studentName,
    required String className,
    required String subject,
    required String teacherId,
    String? subjectId,
    String? teachingSlotId,
    String? term,
    String? academicYear,
  }) {
    final canonicalClass = _canonicalClassName(className);
    StudentGradeReport? report = _findGradeReport(
      studentName: studentName,
      className: canonicalClass,
      term: term,
      academicYear: academicYear,
    );
    if (report == null) {
      report = StudentGradeReport(
        studentName: studentName,
        className: canonicalClass,
        term: (term ?? 'Term 1').trim().isEmpty
            ? 'Term 1'
            : (term ?? 'Term 1').trim(),
        academicYear: academicYear?.trim().isEmpty == true
            ? null
            : academicYear?.trim(),
        subjects: [],
        studentId: StudentRegistryService.instance
            .lookupByName(studentName)
            ?.studentId,
      );
      _gradeReports.add(report);
    }

    if (report.subjects.any((item) => item.subject == subject)) {
      return false;
    }

    report.subjects.add(
      SubjectGrade(
        subject: subject,
        score: 0,
        maxScore: 100,
        enteredByTeacherId: teacherId,
        subjectId: subjectId,
        teachingSlotId: teachingSlotId,
        publishedToParents: false,
      ),
    );
    _persistGradeReports();
    return true;
  }

  /// Upserts Ethiopian national holidays for last year → +2 years.
  /// Replaces legacy single-year seed ids (`eth-1` … `eth-6`).
  void ensureEthiopianHolidaysSynced({
    bool force = false,
    bool persist = true,
  }) {
    if (_ethiopianHolidaysSynced && !force) return;
    final year = DateTime.now().year;
    final catalog = EthiopianHolidayCatalog.forYearRange(year - 1, year + 2);
    var changed = false;

    final before = _calendarEvents.length;
    _calendarEvents.removeWhere((e) => RegExp(r'^eth-\d+$').hasMatch(e.id));
    if (_calendarEvents.length != before) changed = true;

    for (final holiday in catalog) {
      final index = _calendarEvents.indexWhere((e) => e.id == holiday.id);
      if (index < 0) {
        _calendarEvents.add(holiday);
        changed = true;
        continue;
      }
      final existing = _calendarEvents[index];
      if (existing.date.year != holiday.date.year ||
          existing.date.month != holiday.date.month ||
          existing.date.day != holiday.date.day ||
          existing.title != holiday.title ||
          !existing.isEthiopianHoliday) {
        _calendarEvents[index] = holiday.copyWith(
          announcementPublished: existing.announcementPublished,
          announcementReminderPublished: existing.announcementReminderPublished,
        );
        changed = true;
      }
    }

    _ethiopianHolidaysSynced = true;
    if (changed && persist) {
      unawaited(
        SchoolContentPersistenceService.instance.saveCalendarFromService(),
      );
    }
  }

  CalendarEvent scheduleCalendarEvent({
    required String title,
    required String description,
    required DateTime date,
    required CalendarEventType type,
    required String audience,
    required bool autoAnnounce,
    String? time,
  }) {
    final event = CalendarEvent(
      id: 'cal-${_nextCalendarId++}',
      title: title.trim(),
      description: description.trim(),
      date: DateTime(date.year, date.month, date.day),
      type: type,
      time: (time == null || time.trim().isEmpty) ? null : time.trim(),
      audience: audience,
      autoAnnounce: autoAnnounce,
    );
    _calendarEvents.add(event);
    _notifyByAudiences(
      audienceKeys: [event.audience],
      title: 'New calendar event',
      body: event.time == null || event.time!.isEmpty
          ? '$title — ${event.date.day}/${event.date.month}'
          : '$title — ${event.date.day}/${event.date.month} at ${event.time}',
      type: NotificationType.calendar,
      fromRole: AuthService.currentUser?.roleKey ?? AuthService.roleAdmin,
      fromName: AuthService.displayNameForRole(
        AuthService.currentUser?.roleKey ?? AuthService.roleAdmin,
      ),
      showOnMessagesBadge: false,
    );
    _persistSchoolContent();
    return event;
  }

  bool updateCalendarEvent(CalendarEvent updated) {
    final index = _calendarEvents.indexWhere((e) => e.id == updated.id);
    if (index < 0) return false;
    if (_calendarEvents[index].isEthiopianHoliday) return false;
    _calendarEvents[index] = updated.copyWith(
      date: DateTime(updated.date.year, updated.date.month, updated.date.day),
    );
    _persistSchoolContent();
    return true;
  }

  bool deleteCalendarEvent(String id) {
    final index = _calendarEvents.indexWhere((e) => e.id == id);
    if (index < 0) return false;
    if (_calendarEvents[index].isEthiopianHoliday) return false;
    _calendarEvents.removeAt(index);
    _persistSchoolContent();
    unawaited(CloudAppStore.instance.deleteCalendarEvent(id));
    return true;
  }

  List<CalendarEvent> getVisibleCalendarEvents({bool includeEthiopian = true}) {
    ensureEthiopianHolidaysSynced();
    if (includeEthiopian) return List.unmodifiable(_calendarEvents);
    return _calendarEvents.where((event) => !event.isEthiopianHoliday).toList();
  }

  List<CalendarEvent> getVisibleCalendarEventsForRole(
    String? roleKey, {
    bool includeEthiopian = true,
  }) {
    final events = getVisibleCalendarEvents(includeEthiopian: includeEthiopian);
    if (roleKey == AuthService.roleAdmin) return events;
    final classNames = _calendarClassNamesForRole(roleKey);
    return events
        .where(
          (event) => calendarEventVisibleToRole(
            event,
            roleKey,
            classNames: classNames,
          ),
        )
        .toList(growable: false);
  }

  /// Class names used only to match calendar audiences. Does not walk
  /// attendance — [getChildren] does, and that froze non-admin calendars.
  Set<String> _calendarClassNamesForRole(String? roleKey) {
    if (roleKey == AuthService.roleDriver) return const {};

    if (roleKey == AuthService.roleStudent ||
        roleKey == AuthService.roleParent) {
      if (roleKey == AuthService.roleParent) {
        EnrollmentService.instance.ensureSeeded();
      }
      ensureLinkedChildrenVisible();
      final ids = roleKey == AuthService.roleStudent
          ? {
              AuthService.currentUser?.linkedStudentId?.trim().toUpperCase() ??
                  '',
            }.where((id) => id.isNotEmpty).toSet()
          : AuthService.activeLinkedStudentIds()
                .map((id) => id.trim().toUpperCase())
                .where((id) => id.isNotEmpty)
                .toSet();
      if (ids.isEmpty) return const {};
      return {
        for (final child in _children)
          if (ids.any((id) => studentIdsMatch(child.studentId, id)) &&
              child.className.trim().isNotEmpty)
            child.className.trim(),
      };
    }

    return {
      for (final name in AuthService.accessClassNamesForSync())
        if (name.trim().isNotEmpty) name.trim(),
      for (final child in _children)
        if (child.className.trim().isNotEmpty) child.className.trim(),
    };
  }

  bool calendarEventVisibleToRole(
    CalendarEvent event,
    String? roleKey, {
    Set<String>? classNames,
  }) {
    if (roleKey == AuthService.roleAdmin) return true;
    final audience = event.audience.trim().toLowerCase();
    if (audience.isEmpty || audience == 'all') return true;

    final names = classNames ?? _calendarClassNamesForRole(roleKey);
    bool matchesClass() => names.any(
      (className) =>
          _classNamesMatch(className, event.audience) ||
          audience.contains(className.toLowerCase()),
    );

    return switch (roleKey) {
      AuthService.roleStudent => audience == 'students' || matchesClass(),
      AuthService.roleParent =>
        audience == 'parents' || audience == 'students' || matchesClass(),
      AuthService.roleTeacher =>
        audience == 'teachers' || audience == 'staff' || matchesClass(),
      AuthService.roleDriver => audience == 'transport' || audience == 'staff',
      _ => true,
    };
  }

  List<CalendarEvent> getUpcomingEvents({int days = 30}) {
    ensureEthiopianHolidaysSynced();
    final now = DateTime.now();
    final end = now.add(Duration(days: days));
    return _calendarEvents
        .where(
          (event) =>
              !event.date.isBefore(DateTime(now.year, now.month, now.day)) &&
              !event.date.isAfter(end),
        )
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  void publishDueCalendarAnnouncements() {
    ensureEthiopianHolidaysSynced();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    for (final event in _calendarEvents) {
      if (!event.autoAnnounce) continue;
      if (event.isEthiopianHoliday &&
          DemoContent.isRealSchool(AuthService.activeSchoolId)) {
        continue;
      }

      final eventDay = DateTime(
        event.date.year,
        event.date.month,
        event.date.day,
      );
      final dayBefore = eventDay.subtract(const Duration(days: 1));

      if (!event.announcementReminderPublished && today == dayBefore) {
        addAnnouncement(
          title: event.isEthiopianHoliday
              ? 'Holiday Tomorrow: ${event.title}'
              : 'Tomorrow: ${event.title}',
          body:
              '${event.description}\n\nScheduled for tomorrow.'
              '${event.time != null ? '\nTime: ${event.time}' : ''}',
          author: 'School Calendar',
          audience: event.audience,
        );
        event.announcementReminderPublished = true;
      }

      if (!event.announcementPublished && today == eventDay) {
        addAnnouncement(
          title: event.isEthiopianHoliday
              ? 'Holiday Today: ${event.title}'
              : 'Today: ${event.title}',
          body: event.description,
          author: 'School Calendar',
          audience: event.audience,
        );
        event.announcementPublished = true;
      }
    }
  }

  String _conductKey(String className, String studentId) =>
      '${className.trim()}|${studentId.trim()}';

  StudentConductRating? getStudentConduct({
    required String className,
    required String studentId,
  }) {
    return _studentConduct[_conductKey(className, studentId)];
  }

  void setStudentConduct({
    required String className,
    required String studentId,
    required StudentConductRating rating,
  }) {
    _studentConduct[_conductKey(className, studentId)] = rating;
  }

  StudentRef? findStudentInClass({
    required String className,
    required String studentName,
  }) {
    try {
      return getStudentsForClass(
        className,
      ).firstWhere((student) => student.name == studentName);
    } catch (_) {
      return null;
    }
  }

  // —— Firestore snapshots & apply ——

  List<FeeRecord> feesSnapshot() => List.unmodifiable(_fees);

  void applyPersistedFees(List<FeeRecord> fees) {
    for (final fee in fees) {
      final index = _fees.indexWhere((f) => f.id == fee.id);
      if (index >= 0) {
        _fees[index] = fee;
      } else {
        _fees.add(fee);
      }
    }
  }

  List<CalendarEvent> calendarSnapshot() => List.unmodifiable(_calendarEvents);

  int calendarNextIdSnapshot() => _nextCalendarId;

  void applyPersistedCalendar(List<CalendarEvent> events, {int? nextId}) {
    for (final event in events) {
      final index = _calendarEvents.indexWhere((e) => e.id == event.id);
      if (index >= 0) {
        _calendarEvents[index] = event;
      } else {
        _calendarEvents.add(event);
      }
    }
    if (nextId != null && nextId > _nextCalendarId) {
      _nextCalendarId = nextId;
    }
    ensureEthiopianHolidaysSynced(force: true, persist: false);
  }

  List<GalleryPost> gallerySnapshot() => List.unmodifiable(_galleryPosts);

  void applyPersistedGallery(List<GalleryPost> posts) {
    var changed = false;
    for (final persisted in posts) {
      final schoolId = (persisted.schoolId ?? '').trim().toUpperCase();
      final normalized = GalleryPost(
        id: persisted.id,
        className: _canonicalClassName(persisted.className),
        type: persisted.type,
        title: persisted.title,
        caption: persisted.caption,
        authorName: persisted.authorName,
        postedAt: persisted.postedAt,
        mediaLabel: persisted.mediaLabel,
        mediaPath: persisted.mediaPath,
        schoolId: schoolId.isEmpty ? persisted.schoolId : schoolId,
        attachmentPaths: List<String>.from(persisted.attachmentPaths),
        studentIds: List<String>.from(persisted.studentIds),
      );
      final index = _galleryPosts.indexWhere((p) => p.id == normalized.id);
      if (index >= 0) {
        _galleryPosts[index] = normalized;
      } else {
        _galleryPosts.add(normalized);
      }
      changed = true;
      final numeric = RegExp(r'gal-(\d+)').firstMatch(normalized.id);
      if (numeric != null) {
        final value = int.tryParse(numeric.group(1)!);
        if (value != null && value >= _nextGalleryId) {
          _nextGalleryId = value + 1;
        }
      }
    }
    if (changed) {
      SchoolContentSyncService.instance.markDataChanged();
    }
  }

  List<QrScanRecord> qrScanSnapshot() => List.unmodifiable(_qrScanHistory);

  void applyPersistedQrScans(List<QrScanRecord> scans) {
    for (final scan in scans) {
      final exists = _qrScanHistory.any(
        (s) =>
            s.studentId == scan.studentId &&
            s.time.millisecondsSinceEpoch == scan.time.millisecondsSinceEpoch,
      );
      if (!exists) _qrScanHistory.add(scan);
    }
  }

  List<Announcement> announcementsSnapshot() =>
      List.unmodifiable(_announcements);

  int announcementNextIdSnapshot() => _nextAnnouncementId;

  void applyPersistedAnnouncements(List<Announcement> items, {int? nextId}) {
    for (final item in items) {
      final incomingSchool = (item.schoolId ?? '').trim().toUpperCase();
      final index = _announcements.indexWhere((a) {
        if (a.id != item.id) return false;
        final existingSchool = (a.schoolId ?? '').trim().toUpperCase();
        if (incomingSchool.isEmpty && existingSchool.isEmpty) return true;
        return existingSchool == incomingSchool;
      });
      if (index >= 0) {
        _announcements[index] = item;
      } else {
        _announcements.add(item);
      }
    }
    if (nextId != null && nextId > _nextAnnouncementId) {
      _nextAnnouncementId = nextId;
    }
  }

  List<AttendanceSession> attendanceSnapshot() => List.unmodifiable(
    _attendanceSessions.where(
      (session) => schoolRecordMatchesViewer(session.schoolId),
    ),
  );

  /// Every stored session, including other schools. Local JSON is shared in
  /// the browser, so persist must keep stamps instead of the active snapshot.
  List<AttendanceSession> attendancePersistSnapshot() =>
      List.unmodifiable(_attendanceSessions);

  void applyPersistedAttendance(List<AttendanceSession> sessions) {
    for (final incoming in sessions) {
      if (_hideSampleAttendance(incoming)) continue;
      final schoolId = _attendanceSchoolStampForLoad(incoming);
      final existing = getAttendanceSession(
        incoming.className,
        incoming.date,
        periodKey: incoming.periodKey,
        schoolId: schoolId,
      );
      if (existing == null) {
        _attendanceSessions.add(
          AttendanceSession(
            className: incoming.className,
            date: incoming.date,
            conductedBy: incoming.conductedBy,
            entries: incoming.entries
                .map(
                  (entry) => _hydrateAttendanceEntry(entry, incoming.className),
                )
                .toList(),
            locked: incoming.locked,
            lockedBy: incoming.lockedBy,
            lockedAt: incoming.lockedAt,
            periodKey: incoming.periodKey,
            periodLabel: incoming.periodLabel,
            schoolId: schoolId,
          ),
        );
        continue;
      }
      _attendanceSessions.remove(existing);
      _attendanceSessions.add(
        AttendanceSession(
          className: incoming.className.isNotEmpty
              ? incoming.className
              : existing.className,
          date: incoming.date,
          conductedBy: incoming.conductedBy.isNotEmpty
              ? incoming.conductedBy
              : existing.conductedBy,
          entries: _mergeAttendanceEntries(
            existing.entries,
            incoming.entries
                .map(
                  (entry) => _hydrateAttendanceEntry(entry, incoming.className),
                )
                .toList(),
          ),
          locked: incoming.locked,
          lockedBy: incoming.lockedBy ?? existing.lockedBy,
          lockedAt: incoming.lockedAt ?? existing.lockedAt,
          periodKey: incoming.periodKey,
          periodLabel: incoming.periodLabel.trim().isNotEmpty
              ? incoming.periodLabel
              : existing.periodLabel,
          schoolId: schoolId.isNotEmpty
              ? schoolId
              : _attendanceSchoolStamp(existing.schoolId),
        ),
      );
    }
  }
}

class SubjectGradePendingItem {
  const SubjectGradePendingItem({
    required this.report,
    required this.subjectGrade,
  });

  final StudentGradeReport report;
  final SubjectGrade subjectGrade;

  String get subject => subjectGrade.subject;
}

class SubjectGradesClassEntryResult {
  const SubjectGradesClassEntryResult({
    required this.saved,
    required this.skippedLocked,
  });

  final int saved;
  final int skippedLocked;
}
