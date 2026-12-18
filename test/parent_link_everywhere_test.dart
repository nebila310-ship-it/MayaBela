import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/services/otp_delivery_service.dart';
import 'package:mayabela/services/parent_invite_link.dart';
import 'package:mayabela/services/parent_invite_service.dart';
import 'package:mayabela/services/parent_student_verify_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/student_registry_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ParentStudentVerifyService.instance.debugReset();
    ParentStudentVerifyService.instance.debugAllowNetwork = false;
  });

  tearDown(() {
    ParentStudentVerifyService.instance.debugReset();
  });

  test('invite link is a live URL with school, student, and DOB', () {
    final url = ParentInviteLink.build(
      schoolId: 'mal838',
      studentId: 'stu-1013',
      dateOfBirth: DateTime(2014, 10, 13),
      origin: ParentInviteLink.liveOrigin,
    );
    expect(url, startsWith('https://www.majobridge.com/?'));
    final uri = Uri.parse(url);
    expect(uri.queryParameters.containsKey('student'), isFalse);
    expect(uri.queryParameters.containsKey('dob'), isFalse);
    expect(uri.fragment, contains('student=STU-1013'));
    final parsed = ParentInviteLink.parse(uri);
    expect(parsed?.schoolId, 'MAL838');
    expect(parsed?.studentId, 'STU-1013');
    expect(parsed?.dobText, '13/10/2014');
  });

  test('invite link parses hash-style query used by some phones', () {
    final parsed = ParentInviteLink.parse(
      Uri.parse(
        'https://mayabela.pages.dev/#/?role=parent&school=MAL838&student=1013&dob=13-10-2014',
      ),
    );
    expect(parsed?.schoolId, 'MAL838');
    expect(parsed?.studentId, '1013');
    expect(parsed?.dobText, '13/10/2014');
  });

  test('parent invite SMS/email no longer points at the dead app URL', () {
    final message = ParentInviteService.instance.buildMessage(
      schoolId: 'MAL838',
      studentId: 'STU-1013',
      childName: 'SAMI ABDULAZIZ',
      schoolName: 'Mayu International Academy',
      childDateOfBirth: DateTime(2014, 10, 13),
    );
    expect(message, contains('Welcome to Mayu International Academy!'));
    expect(message, contains('https://www.majobridge.com/'));
    expect(message, contains('role=parent'));
    expect(message, contains('school=MAL838'));
    expect(message, contains('student=STU-1013'));
    expect(
      message.contains('dob=13/10/2014') ||
          message.contains('dob=13%2F10%2F2014'),
      isTrue,
    );
    expect(message, isNot(contains('mayaschool.et/app')));
    expect(message, isNot(contains('Welcome to Maya School!')));
    expect(message, isNot(contains('MaJo Bridge')));
    expect(message, contains('tap the link below'));
  });

  test('invite uses the school name from the registry, not MaJo Bridge', () {
    SchoolRegistryService.instance.upsertSchool(
      SchoolRecord(
        id: 'SCH-MAGIC',
        name: 'Majestic Smart Academy',
      ),
    );
    final message = ParentInviteService.instance.buildMessage(
      schoolId: 'SCH-MAGIC',
      studentId: 'STU-22',
      childName: 'Kidus',
      childDateOfBirth: DateTime(2018, 3, 4),
    );
    expect(message, contains('Welcome to Majestic Smart Academy!'));
    expect(ParentInviteService.schoolNameFor('SCH-MAGIC'), 'Majestic Smart Academy');
    expect(ParentInviteService.schoolNameFor('SCH-MAGIC', 'MaJo Bridge'),
        'Majestic Smart Academy');
    expect(message, isNot(contains('Maya School!')));
    expect(message, isNot(contains('MaJo e-School')));
  });

  test('invite HTML wraps the registration URL in a clickable anchor', () {
    final html = ParentInviteService.instance.buildHtmlMessage(
      schoolId: 'SCH-MAGIC',
      studentId: 'STU-22',
      childName: 'Kidus',
      schoolName: 'Majestic Smart Academy',
      childDateOfBirth: DateTime(2018, 3, 4),
    );
    expect(html, contains('Welcome to Majestic Smart Academy!'));
    expect(html, contains('<a href="https://www.majobridge.com/'));
    expect(html, contains('Register as a parent'));
    expect(html, contains('role=parent'));
  });

  test('WhatsApp and Telegram open the parent number with the invite link', () {
    final student = AdminStudentRecord(
      studentId: 'STU-22',
      fullName: 'Kidus',
      grade: 'Grade 1',
      className: 'Grade 1A',
      schoolId: 'SCH-MAGIC',
      dateOfBirth: DateTime(2018, 3, 4),
      fatherPhone: '0911234567',
      fatherName: 'Abebe',
    );
    final message =
        ParentInviteService.instance.buildMessageForRecord(student);
    final wa = OtpDeliveryService.whatsAppChatUri(
      phone: student.primaryContactPhone!,
      message: message,
    );
    expect(wa.host, 'wa.me');
    expect(wa.path, contains('251911234567'));
    expect(wa.queryParameters['text'], contains('Welcome to'));
    expect(wa.queryParameters['text'], contains('https://'));
    expect(wa.queryParameters['text'], contains('role=parent'));

    final tg = OtpDeliveryService.telegramChatUri(
      phone: student.primaryContactPhone!,
      message: message,
    );
    expect(tg, isNotNull);
    expect(tg!.scheme, 'tg');
    expect(tg.host, 'resolve');
    expect(tg.queryParameters['phone'], '251911234567');
    expect(tg.queryParameters['text'], contains('https://'));
    expect(student.primaryContactPhone, '0911234567');
  });

  test('Telegram invite no longer opens a pick-a-contact compose sheet', () {
    final source = File('lib/services/otp_delivery_service.dart').readAsStringSync();
    expect(source, isNot(contains("host: 'msg'")));
    expect(source, isNot(contains('telegram://msg')));
    expect(source, isNot(contains('t.me/share')));
    expect(source, contains('tg://resolve?phone='));
    expect(source, contains('launchExternal'));
    expect(source, isNot(contains('canLaunchUrl(')));
  });

  test('chat invite is short and still has the school name plus live link', () {
    final chat = ParentInviteService.instance.buildChatMessage(
      schoolId: 'SCH-MAGIC',
      studentId: 'STU-22',
      childName: 'Kidus',
      schoolName: 'Majestic Smart Academy',
      childDateOfBirth: DateTime(2018, 3, 4),
    );
    expect(chat, contains('Welcome to Majestic Smart Academy!'));
    expect(chat, contains('https://www.majobridge.com/'));
    expect(chat, contains('role=parent'));
    expect(chat.length, lessThan(900));
  });

  test('student profile keeps WhatsApp, Telegram, and copy-full invite', () {
    final web = File('lib/web_erp/widgets/web_admin_profile_dialog.dart')
        .readAsStringSync();
    expect(web, contains('ParentInviteResendBar'));
    final people = File('lib/screens/admin_people_screens.dart').readAsStringSync();
    expect(people, contains('sendViaWhatsApp'));
    expect(people, contains('copyFullParentInvite'));
    expect(people, isNot(contains("canManage('parents')")));
    final enroll = File('lib/screens/admin_enrollment_screens.dart')
        .readAsStringSync();
    expect(enroll, contains('copyFullParentInvite'));
    expect(enroll, isNot(contains('copyParentInviteLink')));
  });

  test('cloud verify remembers the child so a fresh phone can link', () async {
    const schoolId = 'MAL838';
    const studentId = 'STU-8809';
    final dob = DateTime(2015, 3, 21);
    expect(
      StudentRegistryService.instance.verifyStudent(
        schoolId: schoolId,
        studentId: studentId,
        dateOfBirth: dob,
      ),
      isFalse,
    );

    ParentStudentVerifyService.instance.debugCloudOverride =
        ({
          required String schoolId,
          required String studentId,
          required DateTime dateOfBirth,
        }) async {
          return AdminStudentRecord(
            studentId: studentId,
            fullName: 'Cloud Child',
            grade: 'Grade 4',
            className: 'Grade 4A',
            schoolId: schoolId,
            dateOfBirth: dateOfBirth,
          );
        };

    final found = await ParentStudentVerifyService.instance.verify(
      schoolId: schoolId,
      studentId: studentId,
      dateOfBirth: dob,
    );
    expect(found?.fullName, 'Cloud Child');
    expect(found?.fatherPhone, isNull);
    expect(
      StudentRegistryService.instance.verifyStudent(
        schoolId: schoolId,
        studentId: '8809',
        dateOfBirth: dob,
      ),
      isTrue,
    );
    expect(
      StudentRegistryService.instance.lookupById('8809')?.fullName,
      'Cloud Child',
    );
  });

  test('cloud payload parser ignores profile fields', () {
    final record = ParentStudentVerifyService.recordFromCloud({
      'ok': true,
      'schoolId': 'mal838',
      'studentId': 'stu-1013',
      'givenName': 'SAMI',
      'fullName': 'SAMI ABDULAZIZ',
      'className': 'Grade 8A',
      'grade': 'Grade 8',
      'dateOfBirth': '2014-10-13',
      'fatherName': 'Abdulaziz',
      'fatherPhone': '0911000001',
      'motherName': '',
      'motherPhone': null,
      'guardianName': 'Someone',
      'guardianPhone': '0911999999',
    });
    expect(record?.studentId, 'STU-1013');
    expect(record?.schoolId, 'MAL838');
    expect(record?.fullName, 'STU-1013');
    expect(record?.className, isEmpty);
    expect(record?.fatherName, isNull);
    expect(record?.fatherPhone, isNull);
    expect(record?.motherName, isNull);
    expect(record?.guardianPhone, isNull);
    expect(ParentStudentVerifyService.recordFromCloud({'ok': false}), isNull);
    final legacy = ParentStudentVerifyService.recordFromCloud({
      'ok': true,
      'schoolId': 'LIA001',
      'studentId': 'STU-1',
      'fullName': 'Abebe Kebede',
      'className': 'KG 1A',
    });
    expect(legacy?.fullName, 'STU-1');
    expect(legacy?.className, isEmpty);
    expect(legacy?.fatherPhone, isNull);
  });

  test('public verify-student function does not emit guardian PII', () {
    final src = File(
      'supabase/functions/school-verify-student/index.ts',
    ).readAsStringSync();
    final helper = File(
      'supabase/functions/_shared/public_student_match.ts',
    ).readAsStringSync();
    for (final key in [
      'fatherPhone',
      'motherPhone',
      'guardianPhone',
      'fatherName',
      'motherName',
      'guardianName',
    ]) {
      expect(src, isNot(contains(key)), reason: 'index still mentions $key');
    }
    expect(helper, contains('["ok"]'));
    expect(helper, contains('PUBLIC_STUDENT_MATCH_FORBIDDEN_KEYS'));
  });
}
