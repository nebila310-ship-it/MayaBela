import 'package:flutter_test/flutter_test.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/utils/upload_allowlist.dart';

void main() {
  test('live password policy matches the Edge school-login rules', () {
    expect(AuthService.minPasswordLength, 10);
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
    expect(AuthService.meetsPasswordPolicy('Abcdefgh1!'), isTrue);
  });

  test('password strength is weak, medium, then strong', () {
    expect(AuthService.passwordStrength(''), PasswordStrength.empty);
    expect(AuthService.passwordStrength('abc'), PasswordStrength.weak);
    expect(AuthService.passwordStrength('abcdefgh1!'), PasswordStrength.weak);
    expect(AuthService.passwordStrength('Abcdefgh1x'), PasswordStrength.weak);
    expect(AuthService.passwordStrength('ABCDEFGH1!'), PasswordStrength.medium);
    expect(AuthService.passwordStrength('Welcome12!'), PasswordStrength.medium);
    expect(AuthService.passwordStrength('Abcdefgh1!'), PasswordStrength.strong);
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
