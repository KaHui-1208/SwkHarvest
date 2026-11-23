import 'package:flutter_test/flutter_test.dart';
import 'package:swk_harvest/l10n/app_lang.dart';
import 'package:swk_harvest/l10n/zh.dart';

void main() {
  tearDown(() => AppLang.current.value = AppLang.english);

  test('English mode returns the English text', () {
    expect(tr('Marketplace'), 'Marketplace');
    expect(trf('Welcome back, {0}!', ['Ali']), 'Welcome back, Ali!');
  });

  test('Chinese mode translates, and falls back to English when missing', () {
    AppLang.current.value = AppLang.chinese;
    expect(tr('Marketplace'), '市场');
    expect(tr('Sign Out'), '登出');
    expect(tr('Kuching Division'), '古晋省');
    expect(tr('Some text with no translation'), 'Some text with no translation');
  });

  test('trf fills values, also when the Chinese order is different', () {
    AppLang.current.value = AppLang.chinese;
    expect(trf('Welcome back, {0}!', ['Ali']), '欢迎回来，Ali！');
    // English "{2} ... {0}" order is changed in Chinese - values still land right
    expect(trf('Only {0} kg of {1} is left. Please lower the quantity.', [3, 'Pepper']), 'Pepper 仅剩 3 公斤，请减少数量。');
    expect(trf('Limited Deal: ends in {0} day{1}', [2, 's']), '限时优惠：2 天后结束');
  });

  test('every translation keeps only placeholders that exist in the English', () {
    final ph = RegExp(r'\{\d+\}');
    zhStrings.forEach((en, zh) {
      final allowed = ph.allMatches(en).map((m) => m.group(0)).toSet();
      final used = ph.allMatches(zh).map((m) => m.group(0)).toSet();
      expect(allowed.containsAll(used), isTrue, reason: en);
    });
  });
}
