import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/services/auth_service.dart';

/// Colored Weak / Medium / Strong meter under a new-password field.
class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter({
    super.key,
    required this.password,
    this.username,
  });

  final String password;
  final String? username;

  static const _weak = Color(0xFFC62828);
  static const _medium = Color(0xFFEF6C00);
  static const _strong = Color(0xFF2E7D32);

  @override
  Widget build(BuildContext context) {
    final s = AppLocale.instance.strings;
    final level = AuthService.passwordStrength(
      password,
      username: username,
    );
    final color = switch (level) {
      PasswordStrength.empty => Colors.grey.shade400,
      PasswordStrength.weak => _weak,
      PasswordStrength.medium => _medium,
      PasswordStrength.strong => _strong,
    };
    final fill = switch (level) {
      PasswordStrength.empty => 0.0,
      PasswordStrength.weak => 0.34,
      PasswordStrength.medium => 0.67,
      PasswordStrength.strong => 1.0,
    };
    final label = switch (level) {
      PasswordStrength.empty => s.passwordStrengthHint,
      PasswordStrength.weak => s.passwordStrengthWeak,
      PasswordStrength.medium => s.passwordStrengthMedium,
      PasswordStrength.strong => s.passwordStrengthStrong,
    };

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: SizedBox(
              height: 6,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: Colors.grey.shade300),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: fill,
                    child: ColoredBox(color: color),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              color: level == PasswordStrength.empty
                  ? Colors.grey.shade700
                  : color,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
          if (level != PasswordStrength.empty &&
              level != PasswordStrength.strong) ...[
            const SizedBox(height: 2),
            Text(
              s.passwordStrengthHint,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
