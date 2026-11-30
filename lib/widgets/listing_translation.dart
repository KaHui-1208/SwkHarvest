import 'package:flutter/material.dart';

import '../l10n/app_lang.dart';
import '../services/chat_translator.dart';
import 'center_notice.dart';

/// "Translate" for marketplace listings and sourcing requests: the texts a
/// farmer or buyer typed (crop name, tags, request title / details) are
/// translated on the phone into the reader's Chat language, with the same
/// ML Kit packs as chat (services/chat_translator.dart).
///
/// A listing is identified by its list of texts, so [TranslatedText] and
/// [TranslateLink] placed anywhere in a card share one state, and the
/// choice survives the card scrolling off screen and back.

bool _hasWords(String s) => RegExp(r'[^\s\d\p{P}\p{S}]', unicode: true).hasMatch(s);

class _Translation extends ChangeNotifier {
  _Translation(this.texts, this.id);

  final List<String> texts;
  final String? id; // listing / request id
  String? from; // set when the texts can be translated into the reader's language
  bool _checked = false;
  bool busy = false;
  bool showing = false;
  List<String>? result;
  int _gen = 0; // bumped on reset, so late results are dropped

  // Texts the app's own dictionary (tr) doesn't already translate.
  bool _needsMl(String t) => tr(t) == t && _hasWords(t);

  String shown(int i) => showing && result != null ? result![i] : tr(texts[i]);

  void check() {
    if (_checked) return;
    _checked = true;
    if (!ChatTranslator.available) return;
    final source = texts.where(_needsMl).join('\n');
    if (source.isEmpty) return;
    final gen = _gen;
    final to = ChatTranslator.chatLanguage.value;
    // Also guesses for short texts like a single crop name.
    ChatTranslator.guessSource(source, to).then((code) {
      if (gen != _gen || code == null) return;
      from = code;
      notifyListeners();
      // The reader translated an earlier version of this listing: translate
      // the latest one too (quietly, only if the language packs are there).
      if (id != null && _wantedIds.contains(id)) translate(null);
    });
  }

  /// [context] is null for the quiet re-translate after a listing changed.
  Future<void> translate(BuildContext? context) async {
    if (result != null) {
      showing = true;
      notifyListeners();
      return;
    }
    final from = this.from;
    if (from == null || busy) return;
    final gen = _gen;
    final to = ChatTranslator.chatLanguage.value;
    busy = true;
    notifyListeners();
    try {
      final missing = await ChatTranslator.missingModels(from, to);
      if (missing.isNotEmpty && (context == null || !context.mounted || !await askLanguageDownload(context, missing))) return;
      final out = await Future.wait(
        texts.map((t) => _needsMl(t) ? ChatTranslator.translate(t, from: from, to: to) : Future.value(tr(t))),
      );
      if (gen != _gen) return;
      final translated = [for (var i = 0; i < texts.length; i++) out[i].trim().isEmpty ? tr(texts[i]) : out[i]];
      // A guessed language can be wrong (e.g. "Tomato"): nothing changed, so
      // there is nothing to translate. Drop the link.
      final same = [for (var i = 0; i < texts.length; i++) translated[i].trim().toLowerCase() == tr(texts[i]).trim().toLowerCase()];
      if (!same.contains(false)) {
        this.from = null;
        if (context != null && context.mounted) {
          showCenterNotice(context, SnackBar(content: Text(tr('This listing is already in your language.'))));
        }
        return;
      }
      result = translated;
      showing = true;
      if (id != null) _wantedIds.add(id!);
    } catch (_) {
      if (context != null && context.mounted) {
        showCenterNotice(context, SnackBar(content: Text(tr('Could not translate this listing. Please try again.'))));
      }
    } finally {
      if (gen == _gen) {
        busy = false;
        notifyListeners();
      }
    }
  }

  void hide() {
    showing = false;
    if (id != null) _wantedIds.remove(id);
    notifyListeners();
  }

  // Reader's Chat language or the app language changed: start over.
  void _reset() {
    _gen++;
    _checked = false;
    from = null;
    busy = false;
    showing = false;
    result = null;
    notifyListeners();
  }
}

final Map<String, _Translation> _entries = {};
final Set<String> _wantedIds = {}; // listings the reader chose to see translated
bool _listening = false;

_Translation _of(List<String> texts, String? id) {
  if (!_listening) {
    _listening = true;
    void resetAll() {
      for (final e in _entries.values) {
        e._reset();
      }
    }

    ChatTranslator.chatLanguage.addListener(resetAll);
    AppLang.current.addListener(resetAll);
  }
  final key = '${id ?? ''}\u0002${texts.join('\u0001')}';
  final existing = _entries[key];
  if (existing != null) return existing;
  if (_entries.length >= 400) _entries.remove(_entries.keys.first); // oldest out
  return _entries[key] = _Translation(List.unmodifiable(texts), id);
}

/// Shows `texts[index]`, or its translation once the reader tapped Translate.
class TranslatedText extends StatelessWidget {
  const TranslatedText(this.texts, this.index, {super.key, this.id, this.style, this.maxLines, this.overflow});

  final List<String> texts;
  final String? id;
  final int index;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final entry = _of(texts, id);
    return ListenableBuilder(
      listenable: entry,
      builder: (context, _) => Text(entry.shown(index), style: style, maxLines: maxLines, overflow: overflow),
    );
  }
}

/// "Translate" / "Show original" link for a listing. Shows nothing when the
/// texts are already in the reader's language, or off Android / iOS.
class TranslateLink extends StatelessWidget {
  const TranslateLink(this.texts, {super.key, this.id, this.padding = const EdgeInsets.only(top: 4)});

  final List<String> texts;
  final String? id;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final entry = _of(texts, id);
    return ListenableBuilder(
      listenable: entry,
      builder: (context, _) {
        entry.check();
        final from = entry.from;
        if (from == null) return const SizedBox.shrink();
        const linkStyle = TextStyle(fontSize: 11, color: Color(0xFF1D4ED8), fontWeight: FontWeight.w600);
        const greyStyle = TextStyle(fontSize: 11, color: Color(0xFF64748B));
        final Widget content;
        if (entry.busy) {
          content = Text(tr('Translating...'), style: greyStyle);
        } else if (entry.showing) {
          content = Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(trf('Translated from {0} · ', [tr(ChatTranslator.languageName(from))]), style: greyStyle),
              GestureDetector(onTap: entry.hide, child: Text(tr('Show original'), style: linkStyle)),
            ],
          );
        } else {
          content = GestureDetector(
            onTap: () => entry.translate(context),
            child: Text(tr('Translate'), style: linkStyle),
          );
        }
        return Padding(
          padding: padding,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.translate, size: 12, color: Color(0xFF64748B)),
              const SizedBox(width: 4),
              Flexible(child: content),
            ],
          ),
        );
      },
    );
  }
}
