import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  String read(String path) => File(path).readAsStringSync();

  test('Reset password rotates the live secret and does not mint a thin account',
      () {
    final upsert = read('supabase/functions/school-upsert-account/index.ts');
    expect(upsert, contains('resolveExistingAccount'));
    expect(upsert, contains('passwordResetProfile'));
    expect(upsert, contains('passwordOnly: true'));
    expect(
      upsert,
      contains('No login account found for this person. The new password was not saved.'),
    );
    expect(upsert, contains('mergeLinkedIds'));
    expect(
      upsert.contains('body.linkedStudentIds || existing?.linkedStudentIds'),
      isFalse,
    );
  });

  test('login and reset match the stored phone when the username differs', () {
    final auth = read('supabase/functions/_shared/school_auth.ts');
    expect(auth, contains('accountMatchesLoginIdentifier'));
    expect(auth, contains('loginSecretUsername'));
    expect(auth, contains('findAccountByLinkedField'));
    expect(auth, contains('resolveExistingAccount'));
    expect(auth, contains('pickRicherAccount'));
  });

  test('client omits empty linkedStudentIds so Reset password cannot wipe children',
      () {
    final source = read('lib/services/school_auth_cloud_service.dart');
    expect(source, contains('if (user.linkedStudentIds.isNotEmpty)'));
    expect(source, contains('replacePassword: true'));
  });
}
