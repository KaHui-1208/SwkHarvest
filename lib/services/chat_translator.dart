import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import '../l10n/app_lang.dart';

/// Chat translation on the phone (Google ML Kit, HOSTING_OPTIONS.txt
/// section 9 option A). Free, no key, no backend: the text never leaves the
/// phone. Each language needs a one-time ~30 MB download, then it works
/// offline. Android / iOS only ([available] is false elsewhere).
///
/// The reader picks a "Chat language" (Profile, or the chat's menu); the
/// sender's language is detected per message. Results are cached in memory.
class ChatTranslator {
  ChatTranslator._();

  static const _storage = FlutterSecureStorage();
  static const _langKey = 'swk_chat_lang';
  static const _autoKey = 'swk_chat_autotranslate';

  /// Languages a reader can choose. Detection and translation also work
  /// from the other ~50 ML Kit languages (not Iban / Bidayuh / Melanau).
  static const choices = <String, String>{
    'en': 'English',
    'zh': '中文 (Chinese)',
    'ms': 'Bahasa Melayu',
    'id': 'Bahasa Indonesia',
    'ta': 'தமிழ் (Tamil)',
  };

  static const _names = <String, String>{
    'en': 'English',
    'zh': 'Chinese',
    'ms': 'Malay',
    'id': 'Indonesian',
    'ta': 'Tamil',
    'hi': 'Hindi',
    'ja': 'Japanese',
    'ko': 'Korean',
    'th': 'Thai',
    'vi': 'Vietnamese',
    'tl': 'Tagalog',
    'ar': 'Arabic',
    'fr': 'French',
    'de': 'German',
    'es': 'Spanish',
  };

  static String languageName(String code) => _names[code] ?? choices[code] ?? code.toUpperCase();

  static bool get available =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  /// The reader's chat language (an ML Kit BCP-47 code from [choices]).
  static final ValueNotifier<String> chatLanguage = ValueNotifier(AppLang.english);

  static final Set<String> _autoChats = {};

  /// Reads the saved settings (call before runApp, after AppLang.load).
  /// Without a saved choice the chat language follows the app language.
  static Future<void> load() async {
    chatLanguage.value = AppLang.isChinese ? 'zh' : 'en';
    try {
      final saved = await _storage.read(key: _langKey);
      if (saved != null && choices.containsKey(saved)) chatLanguage.value = saved;
      final auto = await _storage.read(key: _autoKey);
      if (auto != null && auto.isNotEmpty) _autoChats.addAll(auto.split(','));
    } catch (_) {}
  }

  static Future<void> setChatLanguage(String code) async {
    if (!choices.containsKey(code) || code == chatLanguage.value) return;
    chatLanguage.value = code;
    try {
      await _storage.write(key: _langKey, value: code);
    } catch (_) {}
  }

  /// "Auto-translate this chat", remembered per conversation.
  static bool isAuto(String conversationId) => _autoChats.contains(conversationId);

  static Future<void> setAuto(String conversationId, bool on) async {
    on ? _autoChats.add(conversationId) : _autoChats.remove(conversationId);
    try {
      await _storage.write(key: _autoKey, value: _autoChats.join(','));
    } catch (_) {}
  }

  static LanguageIdentifier? _identifier;
  static final _detected = <String, Future<String>>{};

  /// The language of [text] as a BCP-47 code, or 'und' if unsure.
  static Future<String> detect(String text) => _detected.putIfAbsent(text, () async {
        try {
          _identifier ??= LanguageIdentifier(confidenceThreshold: 0.5);
          final code = await _identifier!.identifyLanguage(text);
          // e.g. 'zh-Latn' (pinyin) can't be translated as Chinese.
          return code.contains('-') ? 'und' : code;
        } catch (_) {
          return 'und';
        }
      });

  /// Whether ML Kit can translate from / into this language.
  static bool canTranslate(String code) => BCP47Code.fromRawValue(code) != null;

  static final _models = OnDeviceTranslatorModelManager();
  static final _downloads = <String, Future<bool>>{};

  /// The language packs still to download to translate [from] -> [to].
  static Future<List<String>> missingModels(String from, String to) async {
    final missing = <String>[];
    for (final code in {from, to}) {
      try {
        if (!await _models.isModelDownloaded(code)) missing.add(code);
      } catch (_) {
        missing.add(code);
      }
    }
    return missing;
  }

  /// Downloads language packs (shared if several messages ask at once).
  /// Works on mobile data too; the user agreed to it first.
  static Future<bool> download(List<String> codes) async {
    final results = await Future.wait(codes.map((code) => _downloads.putIfAbsent(code, () async {
          try {
            return await _models.downloadModel(code, isWifiRequired: false);
          } catch (_) {
            return false;
          } finally {
            _downloads.remove(code);
          }
        })));
    return results.every((ok) => ok);
  }

  static final _translators = <String, OnDeviceTranslator>{};
  static final _cache = <String, Future<String>>{};

  /// Translates [text] (failed results are not cached, so they can be retried).
  static Future<String> translate(String text, {required String from, required String to}) {
    final key = '$from>$to|$text';
    final cached = _cache[key];
    if (cached != null) return cached;
    final future = () async {
      final translator = _translators.putIfAbsent(
        '$from>$to',
        () => OnDeviceTranslator(sourceLanguage: BCP47Code.fromRawValue(from)!, targetLanguage: BCP47Code.fromRawValue(to)!),
      );
      return translator.translateText(text);
    }();
    _cache[key] = future;
    future.catchError((Object _) {
      _cache.remove(key);
      return '';
    });
    return future;
  }
}

/// "Chat language" picker, used on the Profile tab and in a chat's menu.
Future<void> pickChatLanguage(BuildContext context) async {
  final picked = await showDialog<String>(
    context: context,
    builder: (c) => SimpleDialog(
      title: Text(tr('Chat language')),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(
            tr('Messages from others are translated into this language on your phone.'),
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ),
        for (final e in ChatTranslator.choices.entries)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, e.key),
            child: Row(
              children: [
                Icon(
                  e.key == ChatTranslator.chatLanguage.value ? Icons.radio_button_checked : Icons.radio_button_off,
                  size: 18,
                  color: const Color(0xFF059669),
                ),
                const SizedBox(width: 10),
                Text(e.value),
              ],
            ),
          ),
      ],
    ),
  );
  if (picked != null) await ChatTranslator.setChatLanguage(picked);
}
