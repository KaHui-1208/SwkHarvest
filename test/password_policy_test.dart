// Same cases as backend/test/passwordPolicy.test.js, so the app and the
// server always agree on which passwords are allowed.
import 'package:flutter_test/flutter_test.dart';
import 'package:swk_harvest/widgets/password_strength.dart';

void main() {
  String? p(String pw, {String? email, String? phone, String? name}) =>
      PasswordPolicy.problem(pw, email: email, phone: phone, name: name);

  test('accepts a strong password', () {
    expect(p('Durian#Sibu2026'), isNull);
    expect(p(r'k7$Lq!mZ'), isNull);
  });

  test('rejects short, simple, spaced or too long passwords', () {
    expect(p('Ab1!'), contains('at least 8'));
    expect(p('abcdefgh'), contains('uppercase'));
    expect(p('ABCDEFG1!'), contains('uppercase'));
    expect(p('Abcdefgh!'), contains('uppercase'));
    expect(p('Abcdefg1'), contains('uppercase'));
    expect(p('Abc def1!'), contains('spaces'));
    expect(p('Aa1!${'x' * 70}'), contains('too long'));
  });

  test('rejects common passwords', () {
    expect(p('Password1!'), contains('too common'));
    expect(p('P@ssw0rd123'), contains('too common'));
    expect(p('Sarawak2026!'), contains('too common'));
  });

  test('rejects personal info only when the user is known', () {
    const email = 'alice.tan@mail.com', phone = '+60121234567', name = 'Alice Tan';
    expect(p('Alicetan#99', email: email, phone: phone, name: name), contains('email name'));
    expect(p('Xy!1234567q', email: email, phone: phone, name: name), contains('phone'));
    expect(p('Alice#Farm9', email: email, phone: phone, name: name), contains('name'));
    expect(p('Alicetan#99'), isNull);
    expect(p('Durian#Sibu2026', email: email, phone: phone, name: name), isNull);
  });
}
