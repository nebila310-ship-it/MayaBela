import 'package:flutter_test/flutter_test.dart';
import 'package:mayabela/services/parent_invite_link.dart';

void main() {
  test('invite query has school only; student and DOB stay in the fragment', () {
    final url = ParentInviteLink.build(
      schoolId: 'mal838',
      studentId: 'stu-1013',
      dateOfBirth: DateTime(2014, 10, 13),
      origin: ParentInviteLink.liveOrigin,
    );
    final uri = Uri.parse(url);
    expect(uri.scheme, 'https');
    expect(uri.queryParameters['role'], 'parent');
    expect(uri.queryParameters['school'], 'MAL838');
    expect(uri.queryParameters.containsKey('student'), isFalse);
    expect(uri.queryParameters.containsKey('dob'), isFalse);
    expect(uri.fragment, contains('student=STU-1013'));
    expect(uri.fragment, contains('dob='));

    final parsed = ParentInviteLink.parse(uri);
    expect(parsed?.schoolId, 'MAL838');
    expect(parsed?.studentId, 'STU-1013');
    expect(parsed?.dobText, '13/10/2014');
  });

  test('legacy query invites still parse', () {
    final parsed = ParentInviteLink.parse(
      Uri.parse(
        'https://majobridge.com/?role=parent&school=MAL838&student=STU-1013&dob=13/10/2014',
      ),
    );
    expect(parsed?.studentId, 'STU-1013');
    expect(parsed?.dobText, '13/10/2014');
  });
}
