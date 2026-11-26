import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/app_lang.dart';

/// Password rules for new passwords. The backend checks the same rules
/// (backend/src/utils/passwordPolicy.js) and uses the same messages.
class PasswordPolicy {
  static const minLength = 8;
  static const maxBytes = 72; // bcrypt only uses the first 72 bytes

  static const _common = {
    'password', 'passw0rd', 'p@ssword', 'p@ssw0rd', 'qwerty', 'qwertyuiop', 'asdfgh',
    'abc', 'abcd', 'abcdef', 'iloveyou', 'welcome', 'admin', 'letmein', 'monkey',
    'dragon', 'sunshine', 'princess', 'football', 'baseball', 'master', 'superman',
    'malaysia', 'sarawak', 'kuching', 'swkharvest', 'harvest', 'farmer', 'changeme',
  };

  static bool hasLength(String p) => p.length >= minLength;
  static bool hasUpper(String p) => RegExp('[A-Z]').hasMatch(p);
  static bool hasLower(String p) => RegExp('[a-z]').hasMatch(p);
  static bool hasDigit(String p) => RegExp('[0-9]').hasMatch(p);
  static bool hasSymbol(String p) => RegExp(r'[^A-Za-z0-9\s]').hasMatch(p);
  static bool hasSpace(String p) => RegExp(r'\s').hasMatch(p);
  static bool tooLong(String p) => utf8.encode(p).length > maxBytes;

  static bool isCommon(String password) {
    final p = password.toLowerCase();
    if (p.isEmpty) return false;
    if (RegExp(r'^(.)\1+$').hasMatch(p)) return true;
    if ('01234567890123456789'.contains(p)) return true;
    final stripped = p.replaceAll(RegExp(r'[^a-z@]+$'), '').replaceAll(RegExp(r'[0-9!@#$%^&*._-]+$'), '');
    return _common.contains(stripped) || _common.contains(p);
  }

  static bool containsPersonalInfo(String password, {String? email, String? phone, String? name}) {
    final p = password.toLowerCase();
    final emailName = (email ?? '').toLowerCase().split('@').first.replaceAll(RegExp('[^a-z0-9]'), '');
    if (emailName.length >= 4 && p.replaceAll(RegExp('[^a-z0-9]'), '').contains(emailName)) return true;
    final digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 7 && p.replaceAll(RegExp(r'\D'), '').contains(digits.substring(digits.length - 7))) return true;
    final first = (name ?? '').toLowerCase().trim().split(RegExp(r'\s+')).first.replaceAll(RegExp('[^a-z]'), '');
    if (first.length >= 4 && p.contains(first)) return true;
    return false;
  }

  /// The first rule [password] breaks (English message, pass it to tr()), or
  /// null when it is fine.
  static String? problem(String password, {String? email, String? phone, String? name}) {
    if (!hasLength(password)) return 'Password must be at least 8 characters.';
    if (tooLong(password)) return 'Password is too long (maximum 72 characters).';
    if (hasSpace(password)) return 'Password must not contain spaces.';
    if (!hasUpper(password) || !hasLower(password) || !hasDigit(password) || !hasSymbol(password)) {
      return 'Password needs an uppercase letter, a lowercase letter, a number and a symbol.';
    }
    if (isCommon(password)) return 'This password is too common. Choose a less predictable one.';
    if (containsPersonalInfo(password, email: email, phone: phone, name: name)) {
      return 'Password must not contain your name, email name or phone number.';
    }
    return null;
  }
}

/// Live strength bar and rule checklist shown under a new-password field.
/// Rebuilds as the user types in [controller].
class PasswordChecklist extends StatelessWidget {
  const PasswordChecklist({super.key, required this.controller, this.email, this.phone, this.name});

  final TextEditingController controller;
  final String? email;
  final String? phone;
  final String? name;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final p = value.text;
        final notCommon = p.isNotEmpty &&
            !PasswordPolicy.isCommon(p) &&
            !PasswordPolicy.containsPersonalInfo(p, email: email, phone: phone, name: name);
        final rules = <(String, bool)>[
          ('At least 8 characters', PasswordPolicy.hasLength(p) && !PasswordPolicy.tooLong(p)),
          ('Uppercase letter (A-Z)', PasswordPolicy.hasUpper(p)),
          ('Lowercase letter (a-z)', PasswordPolicy.hasLower(p)),
          ('Number (0-9)', PasswordPolicy.hasDigit(p)),
          ('Symbol (e.g. ! @ # \$ %)', PasswordPolicy.hasSymbol(p)),
          ('No spaces', p.isNotEmpty && !PasswordPolicy.hasSpace(p)),
          ('Not common, not your name / email / phone', notCommon),
        ];
        final passed = rules.where((r) => r.$2).length;
        final allOk = PasswordPolicy.problem(p, email: email, phone: phone, name: name) == null;
        final (label, color, level) = p.isEmpty
            ? ('', const Color(0xFFE2E8F0), 0.0)
            : allOk
                ? (p.length >= 12 ? 'Very strong' : 'Strong', const Color(0xFF059669), p.length >= 12 ? 1.0 : 0.8)
                : passed >= 5
                    ? ('Medium', const Color(0xFFD97706), 0.55)
                    : ('Weak', const Color(0xFFDC2626), 0.25);

        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: level,
                        minHeight: 6,
                        color: color,
                        backgroundColor: const Color(0xFFE2E8F0),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 84,
                    child: Text(
                      label.isEmpty ? '' : trf('Strength: {0}', [tr(label)]),
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: color),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  for (final (text, ok) in rules)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(ok ? LucideIcons.checkCircle2 : LucideIcons.circle,
                            size: 13, color: ok ? const Color(0xFF059669) : const Color(0xFF94A3B8)),
                        const SizedBox(width: 4),
                        Text(
                          tr(text),
                          style: TextStyle(fontSize: 10.5, color: ok ? const Color(0xFF047857) : const Color(0xFF64748B)),
                        ),
                      ],
                    ),
                ],
              ),
              if (PasswordPolicy.tooLong(p))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(tr('Password is too long (maximum 72 characters).'),
                      style: const TextStyle(fontSize: 10.5, color: Color(0xFFDC2626))),
                ),
            ],
          ),
        );
      },
    );
  }
}
