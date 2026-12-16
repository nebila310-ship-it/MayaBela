import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/school_auth_cloud_service.dart';

/// School owner only. A section director must not replace someone else's login.
bool get adminMayIssueLoginPassword =>
    AuthService.currentUser?.roleKey == AuthService.roleAdmin;

/// Asks, saves a new password on the server, then shows it once.
Future<void> issueLoginPassword(
  BuildContext context, {
  required String fullName,
  required String username,
  required String schoolId,
  required String roleKey,
  required String signInAs,
  String? email,
  String? phone,
  String? linkedStudentId,
  String? linkedTeacherId,
  String? linkedDriverId,
  Future<void> Function(String password)? onSaved,
}) async {
  final login = username.trim();
  if (login.isEmpty || login == '—') return;
  final replace = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Reset password'),
      content: Text(
        'This replaces the password $fullName uses to sign in. '
        'The new password is shown once so you can write it on the access sheet.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Reset password'),
        ),
      ],
    ),
  );
  if (replace != true || !context.mounted) return;

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => const Center(child: CircularProgressIndicator()),
  );
  final issued = await SchoolAuthCloudService.instance.issueTemporaryPassword(
    user: RegisteredUser(
      username: login,
      password: '',
      roleKey: roleKey,
      email: email,
      phone: phone,
      schoolId: schoolId,
      fullName: fullName,
      linkedStudentId: linkedStudentId,
      linkedTeacherId: linkedTeacherId,
      linkedDriverId: linkedDriverId,
      mustChangePassword: true,
    ),
  );
  if (!context.mounted) return;
  Navigator.pop(context);
  final password = issued.password;
  if (password == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(issued.error ?? 'Could not save the new password.')),
    );
    return;
  }
  if (onSaved != null) await onSaved(password);
  if (!context.mounted) return;
  await showIssuedPasswordDialog(
    context: context,
    fullName: fullName,
    username: login,
    schoolId: schoolId,
    password: password,
    signInAs: signInAs,
  );
}

Future<void> showIssuedPasswordDialog({
  required BuildContext context,
  required String fullName,
  required String username,
  required String schoolId,
  required String password,
  required String signInAs,
}) {
  final sheet = [
    fullName,
    'School ID: $schoolId',
    'Sign in as: $signInAs',
    'Username: $username',
    'Temporary password: $password',
  ].join('\n');
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('New password'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Write this on the access sheet. It replaces the old password.',
          ),
          const SizedBox(height: 12),
          SelectableText(sheet),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: sheet));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Login copied')),
            );
          },
          child: const Text('Copy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}
