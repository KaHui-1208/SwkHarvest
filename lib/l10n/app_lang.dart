import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'zh.dart';

/// Dual language: English / 中文 (requirements Part D #7).
///
/// Every text on screen goes through [tr] (plain text) or [trf] (text with
/// values in it). The English text itself is the key: when Chinese is chosen
/// it is looked up in [zhStrings] (lib/l10n/zh.dart), and anything missing
/// falls back to English, so nothing ever shows up blank.
///
/// The choice is saved on the phone and can be changed on the Login and
/// Register screens and beside the notification bell ([LanguageToggle]).
class AppLang {
  AppLang._();

  static const english = 'en';
  static const chinese = 'zh';

  static const _storage = FlutterSecureStorage();
  static const _key = 'swk_lang';

  /// The current language. Listened to by the app root to redraw.
  static final ValueNotifier<String> current = ValueNotifier(english);

  static bool get isChinese => current.value == chinese;

  /// Reads the saved choice (call before runApp).
  static Future<void> load() async {
    try {
      final saved = await _storage.read(key: _key);
      if (saved == chinese || saved == english) current.value = saved!;
    } catch (_) {
      // No saved choice / storage unavailable: stay in English.
    }
  }

  /// Switches language, saves it, and redraws every screen that is open
  /// (keeping where the user is and what they typed).
  static Future<void> set(String code) async {
    if (code == current.value) return;
    current.value = code;
    _rebuildAll();
    try {
      await _storage.write(key: _key, value: code);
    } catch (_) {}
  }

  static void toggle() => set(isChinese ? english : chinese);

  // Marks every widget as needing a rebuild, so texts translated with tr()
  // inside build methods (including const-free children, dialogs, bottom
  // sheets and pushed screens) pick up the new language.
  static void _rebuildAll() {
    void rebuild(Element element) {
      element.markNeedsBuild();
      element.visitChildren(rebuild);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(rebuild);
  }
}

/// Translates an English UI text. Returns it unchanged in English mode or
/// when there is no translation.
String tr(String english) {
  if (!AppLang.isChinese) return english;
  return zhStrings[english] ?? zhStrings[english.trim()] ?? english;
}

/// Translates a text with values in it. The template uses {0}, {1}, ... for
/// the values, e.g. trf('Hi {0}, you have {1} orders', [name, count]).
/// The Chinese template may put the values in a different order.
String trf(String template, List<Object?> values) {
  var text = tr(template);
  for (var i = 0; i < values.length; i++) {
    text = text.replaceAll('{$i}', '${values[i] ?? ''}');
  }
  return text;
}

/// "EN | 中文" switch, shown beside the notification bell and on the Login /
/// Register screens.
class LanguageToggle extends StatelessWidget {
  final bool onDark;

  const LanguageToggle({super.key, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLang.current,
      builder: (context, lang, _) {
        Widget option(String code, String label, String flag) {
          final selected = lang == code;
          return InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => AppLang.set(code),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: selected ? const Color(0xFF059669) : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(flag, style: const TextStyle(fontSize: 13)),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: selected ? Colors.white : (onDark ? Colors.white70 : const Color(0xFF475569)),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return Semantics(
          label: 'Language',
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: onDark ? Colors.white.withValues(alpha: 0.15) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: onDark ? Colors.white24 : const Color(0xFFE2E8F0)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // A flag beside each language, so the switch is easy to recognise.
                option(AppLang.english, 'EN', '🇬🇧'),
                option(AppLang.chinese, '中文', '🇨🇳'),
              ],
            ),
          ),
        );
      },
    );
  }
}
