import 'package:flutter_test/flutter_test.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/utils/upload_allowlist.dart';

void main() {
  test('live password policy matches the Edge school-login rules', () {
    expect(AuthService.minPasswordLength, 12);
    expect(AuthService.isDeniedPassword('Welcome12!'), isTrue);
    expect(AuthService.isDeniedPassword('EduAba@2026'), isTrue);
    expect(AuthService.isDeniedPassword('1234567890'), isTrue);
    expect(AuthService.meetsPasswordPolicy('short'), isFalse);
    expect(AuthService.meetsPasswordPolicy('NoSymbolHere1x'), isFalse);
    expect(
      AuthService.meetsPasswordPolicy(
        'AdminPhone#2026',
        username: 'adminphone',
      ),
      isFalse,
    );
    expect(AuthService.meetsPasswordPolicy('SchoolAdmin#2026!'), isTrue);
  });

  test('generated temps always satisfy the live policy', () {
    for (var i = 0; i < 20; i++) {
      final secret = AuthService.generateTempPassword();
      expect(AuthService.meetsPasswordPolicy(secret), isTrue);
    }
  });

  test('uploads reject executables, scripts, and archives', () {
    expect(UploadAllowlist.isAllowed('notice.pdf'), isTrue);
    expect(UploadAllowlist.isAllowed('photo.JPG'), isTrue);
    expect(UploadAllowlist.isAllowed('payload.exe'), isFalse);
    expect(UploadAllowlist.isAllowed('note.html'), isFalse);
    expect(UploadAllowlist.isAllowed('xss.svg'), isFalse);
    expect(UploadAllowlist.isAllowed('drop.js'), isFalse);
    expect(UploadAllowlist.isAllowed('bundle.zip'), isFalse);
  });
}
