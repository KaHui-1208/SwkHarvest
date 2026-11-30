import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'address_book_screen.dart';
import 'deal_proposal.dart';
import 'location_picker_screen.dart';
import 'services/api_service.dart';
import 'services/chat_translator.dart';
import 'user_profile_screen.dart';
import 'verification_screen.dart';
import 'widgets/center_notice.dart';
import 'l10n/app_lang.dart';

const _green = Color(0xFF059669);
const _darkGreen = Color(0xFF075E54);
const _navbarColor = Color(0xFFEDFAEA);

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------

int _unreadOf(Iterable<Map<String, dynamic>> chats) =>
    chats.fold<int>(0, (sum, c) => sum + ((c['unreadCount'] as num?)?.toInt() ?? 0));

/// Asks before deleting a chat. Deleting only affects this user.
Future<bool> _confirmDeleteChat(BuildContext context, String otherName) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(tr('Delete this chat?')),
      content: Text(trf(
        'The chat and its messages are removed from your Messages only. {0} keeps their copy. Orders from deals in this chat are not affected (see Orders). If {0} sends a new message, the chat comes back with only the new messages.',
        [otherName],
      )),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))),
        TextButton(
          onPressed: () => Navigator.pop(c, true),
          child: Text(tr('Delete'), style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
        ),
      ],
    ),
  );
  return ok == true;
}

DateTime? _parseTime(dynamic value) =>
    value == null ? null : DateTime.tryParse(value.toString())?.toLocal();

String _two(int n) => n.toString().padLeft(2, '0');

String _clock(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// "14:05" today, "Yesterday", otherwise "12/10/2026" — like WhatsApp's inbox.
String _inboxTime(DateTime? t) {
  if (t == null) return '';
  final now = DateTime.now();
  if (_sameDay(t, now)) return _clock(t);
  if (_sameDay(t, now.subtract(const Duration(days: 1)))) return 'Yesterday';
  return '${_two(t.day)}/${_two(t.month)}/${t.year}';
}

/// Label for the date separator between messages.
String _dayLabel(DateTime t) {
  final now = DateTime.now();
  if (_sameDay(t, now)) return 'Today';
  if (_sameDay(t, now.subtract(const Duration(days: 1)))) return 'Yesterday';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${t.day} ${months[t.month - 1]} ${t.year}';
}

Widget _loginRequired() => Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            tr('Log in to send and receive messages.'),
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey),
          ),
        ),
      ),
    );

// ---------------------------------------------------------------------------
// Inbox — list of chats
// ---------------------------------------------------------------------------

class ChatScreen extends StatefulWidget {
  /// Logged-in user. Without an email the inbox shows a log-in message.
  final String? currentUserEmail;
  final String? currentUserName;

  /// Called with the total unread messages each time the inbox reloads
  /// (for the badge on the bottom Messages icon).
  final ValueChanged<int>? onUnreadChanged;

  const ChatScreen({
    super.key,
    this.currentUserEmail,
    this.currentUserName,
    this.onUnreadChanged,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  List<Map<String, dynamic>> _conversations = [];
  bool _isLoading = true;
  String? _error;
  String _search = '';
  Timer? _poller;
  // Showing the Archived list instead of the inbox.
  bool _showArchived = false;

  String get _me => (widget.currentUserEmail ?? '').toLowerCase().trim();

  Future<void> _setArchived(Map<String, dynamic> c, bool archived) async {
    final id = c['id']?.toString();
    if (id == null) return;
    setState(() {
      c['archived'] = archived; // move it right away
      if (archived) c['pinned'] = false; // archiving unpins
    });
    _reportUnread();
    try {
      await ApiService.archiveConversation(id, _me, archived: archived);
      if (!mounted) return;
      showCenterNotice(context, SnackBar(content: Text(tr(archived ? 'Chat archived.' : 'Chat moved back to your inbox.'))));
    } catch (e) {
      if (!mounted) return;
      setState(() => c['archived'] = !archived);
      showCenterNotice(context, SnackBar(content: Text(tr(e is ApiException ? e.message : 'Could not update the chat.')), backgroundColor: Colors.red));
    }
    _load(silent: true);
  }

  Future<void> _delete(Map<String, dynamic> c) async {
    final id = c['id']?.toString();
    if (id == null) return;
    final name = (c['otherName'] ?? c['otherEmail'] ?? '').toString();
    if (!await _confirmDeleteChat(context, name)) return;
    try {
      await ApiService.deleteConversation(id, _me);
      if (!mounted) return;
      setState(() => _conversations.removeWhere((x) => x['id']?.toString() == id));
      _reportUnread();
      showCenterNotice(context, SnackBar(content: Text(tr('Chat deleted.'))));
    } catch (e) {
      if (!mounted) return;
      showCenterNotice(context, SnackBar(content: Text(tr(e is ApiException ? e.message : 'Could not delete the chat.')), backgroundColor: Colors.red));
    }
  }

  // Badge on the bottom Messages icon: archived chats don't count.
  void _reportUnread() =>
      widget.onUnreadChanged?.call(_unreadOf(_conversations.where((c) => c['archived'] != true)));

  Future<void> _setPinned(Map<String, dynamic> c, bool pinned) async {
    final id = c['id']?.toString();
    if (id == null) return;
    try {
      await ApiService.pinConversation(id, _me, pinned: pinned);
      if (!mounted) return;
      showCenterNotice(context, SnackBar(content: Text(tr(pinned ? 'Chat pinned.' : 'Chat unpinned.'))));
    } catch (e) {
      if (!mounted) return;
      showCenterNotice(context, SnackBar(content: Text(tr(e is ApiException ? e.message : 'Could not update the chat.')), backgroundColor: Colors.red));
    }
    await _load(silent: true); // the server puts pinned chats on top
  }

  // Long-press menu on a chat.
  Future<void> _chatActions(Map<String, dynamic> c) async {
    final archived = c['archived'] == true;
    final pinned = c['pinned'] == true;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!archived)
              ListTile(
                leading: Icon(pinned ? LucideIcons.pinOff : LucideIcons.pin),
                title: Text(tr(pinned ? 'Unpin chat' : 'Pin chat')),
                onTap: () => Navigator.pop(ctx, 'pin'),
              ),
            ListTile(
              leading: Icon(archived ? LucideIcons.archiveRestore : LucideIcons.archive),
              title: Text(tr(archived ? 'Unarchive chat' : 'Archive chat')),
              onTap: () => Navigator.pop(ctx, 'archive'),
            ),
            ListTile(
              leading: const Icon(LucideIcons.trash2, color: Colors.red),
              title: Text(tr('Delete chat'), style: const TextStyle(color: Colors.red)),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (action == 'pin') await _setPinned(c, !pinned);
    if (action == 'archive') await _setArchived(c, !archived);
    if (action == 'delete') await _delete(c);
  }

  @override
  void initState() {
    super.initState();
    if (_me.isEmpty) return;
    _load();
    // Poll so new chats and unread counts show up without a manual refresh.
    _poller = Timer.periodic(const Duration(seconds: 5), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _poller?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final list = await ApiService.getConversations(_me);
      if (!mounted) return;
      setState(() {
        _conversations = list;
        _isLoading = false;
        _error = null;
        // Nothing left in Archived: back to the inbox.
        if (_showArchived && !list.any((c) => c['archived'] == true)) _showArchived = false;
      });
      _reportUnread();
    } catch (e) {
      if (!mounted || silent) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _openConversation(Map<String, dynamic> c) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatConversationScreen(
          currentUserEmail: _me,
          currentUserName: widget.currentUserName ?? _me,
          conversationId: c['id']?.toString(),
          contactEmail: c['otherEmail']?.toString() ?? '',
          contactName: c['otherName']?.toString() ?? '',
        ),
      ),
    );
    _load(silent: true);
  }

  Future<void> _startNewChat() async {
    final controller = TextEditingController();
    final email = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('New chat')),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: tr("User's email address"),
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _green, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: Text(tr('Start chat')),
          ),
        ],
      ),
    );

    final other = (email ?? '').toLowerCase().trim();
    if (other.isEmpty || !mounted) return;

    try {
      final c = await ApiService.startConversation(
        email: _me,
        name: widget.currentUserName ?? _me,
        otherEmail: other,
      );
      if (!mounted) return;
      await _openConversation(c);
    } catch (e) {
      if (!mounted) return;
      showCenterNotice(context, 
        SnackBar(content: Text(tr(e.toString())), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_me.isEmpty) return _loginRequired();

    final q = _search.toLowerCase();
    final visible = _conversations.where((c) {
      if ((c['archived'] == true) != _showArchived) return false;
      if (q.isEmpty) return true;
      return (c['otherName'] ?? '').toString().toLowerCase().contains(q) ||
          (c['otherEmail'] ?? '').toString().toLowerCase().contains(q) ||
          (c['lastMessage'] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: _navbarColor,
        surfaceTintColor: _navbarColor,
        elevation: 0.5,
        leading: _showArchived
            ? IconButton(
                icon: const Icon(LucideIcons.arrowLeft, color: Color(0xFF0F172A)),
                tooltip: tr('Back to inbox'),
                onPressed: () => setState(() => _showArchived = false),
              )
            : null,
        title: Row(
          children: [
            Icon(_showArchived ? LucideIcons.archive : LucideIcons.messageSquare, color: _green),
            SizedBox(width: 8),
            Text(
              tr(_showArchived ? 'Archived chats' : 'Harvest Messages'),
              style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0F172A), fontSize: 18),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: _green,
        foregroundColor: Colors.white,
        tooltip: tr('New chat'),
        onPressed: _startNewChat,
        child: const Icon(LucideIcons.messageSquarePlus),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.search, size: 16, color: Colors.grey),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _search = v),
                      style: const TextStyle(fontSize: 12),
                      decoration: InputDecoration(
                        hintText: tr('Search chats...'),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(child: _buildList(visible)),
        ],
      ),
    );
  }

  Widget _buildList(List<Map<String, dynamic>> visible) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: _green));
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.wifiOff, size: 32, color: Colors.grey),
            const SizedBox(height: 12),
            Text(tr(_error!), textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _load, child: Text(tr('Retry'))),
          ],
        ),
      );
    }
    final archivedChats = _conversations.where((c) => c['archived'] == true).toList();
    // "Archived (n)" row at the top of the inbox.
    final archivedRow = !_showArchived && archivedChats.isNotEmpty
        ? InkWell(
            onTap: () => setState(() => _showArchived = true),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  const SizedBox(width: 46, child: Icon(LucideIcons.archive, color: _green, size: 20)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(trf('Archived ({0})', [archivedChats.length]),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A))),
                  ),
                  if (_unreadOf(archivedChats) > 0)
                    Text(trf('{0} unread', [_unreadOf(archivedChats)]),
                        style: const TextStyle(fontSize: 11, color: _green, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          )
        : null;

    if (visible.isEmpty) {
      final empty = Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            tr(_conversations.isEmpty
                ? 'No chats yet.\nTap the chat icon on a listing, or + to start one.'
                : _search.isEmpty
                    ? 'No chats here. Long-press a chat to archive or delete it.'
                    : 'No chats match your search.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ),
      );
      return archivedRow == null ? empty : Column(children: [archivedRow, Expanded(child: empty)]);
    }

    final offset = archivedRow == null ? 0 : 1;
    return RefreshIndicator(
      color: _green,
      onRefresh: _load,
      child: ListView.separated(
        itemCount: visible.length + offset,
        separatorBuilder: (_, _) => const Divider(height: 1, indent: 76, color: Color(0xFFF1F5F9)),
        itemBuilder: (context, i) {
          if (i < offset) return archivedRow!;
          final c = visible[i - offset];
          final name = (c['otherName'] ?? c['otherEmail'] ?? '').toString();
          final unread = (c['unreadCount'] as num?)?.toInt() ?? 0;
          final hasUnread = unread > 0;
          final mineLast = c['lastSenderEmail'] == _me;
          final last = (c['lastMessage'] ?? '').toString();

          return InkWell(
            onTap: () => _openConversation(c),
            onLongPress: () => _chatActions(c),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  UserAvatar(
                    email: (c['otherEmail'] ?? '').toString(),
                    name: name,
                    onTap: () => openUserProfile(
                      context,
                      email: (c['otherEmail'] ?? '').toString(),
                      name: name,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                tr(name),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: Color(0xFF0F172A)),
                              ),
                            ),
                            if (c['pinned'] == true && !_showArchived)
                              const Padding(
                                padding: EdgeInsets.only(right: 4),
                                child: Icon(LucideIcons.pin, size: 12, color: Colors.grey),
                              ),
                            Text(
                              tr(_inboxTime(_parseTime(c['lastMessageAt']))),
                              style: TextStyle(
                                fontSize: 10.5,
                                color: hasUnread ? _green : Colors.grey,
                                fontWeight: hasUnread ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                tr(last.isEmpty ? 'No messages yet' : (mineLast ? trf('You: {0}', [last]) : last)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: hasUnread ? const Color(0xFF1E293B) : Colors.grey,
                                  fontWeight: hasUnread ? FontWeight.w600 : FontWeight.normal,
                                  fontStyle: last.isEmpty ? FontStyle.italic : FontStyle.normal,
                                ),
                              ),
                            ),
                            if (hasUnread)
                              Container(
                                margin: const EdgeInsets.only(left: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(color: _green, borderRadius: BorderRadius.circular(10)),
                                child: Text(
                                  trf('{0}', [unread]),
                                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Conversation — one chat thread
// ---------------------------------------------------------------------------

class ChatConversationScreen extends StatefulWidget {
  final String currentUserEmail;
  final String currentUserName;

  /// Existing chat id. When null, the chat with [contactEmail] is opened
  /// (or created) on load.
  final String? conversationId;
  final String contactEmail;
  final String contactName;

  /// Pre-filled into the message box (not sent automatically).
  final String? initialMessage;

  /// Sourcing request the chat is opened from. Links the chat to it, so deal
  /// proposals use the request's item name.
  final String? requestId;

  const ChatConversationScreen({
    super.key,
    required this.currentUserEmail,
    required this.currentUserName,
    required this.contactEmail,
    required this.contactName,
    this.conversationId,
    this.initialMessage,
    this.requestId,
  });

  /// Starts the Stripe payment for an order (by its database id), from the
  /// checkout card in a chat. Set by the main screen, which owns payments.
  static Future<void> Function(String orderId)? payOrder;

  @override
  State<ChatConversationScreen> createState() => _ChatConversationScreenState();
}

class _ChatConversationScreenState extends State<ChatConversationScreen> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();

  String? _conversationId;
  late String _contactName;
  List<Map<String, dynamic>> _messages = [];
  // Messages typed but not yet confirmed by the server.
  final List<Map<String, dynamic>> _pending = [];
  bool _isLoading = true;
  String? _error;
  Timer? _poller;
  // Ids of deal messages whose Accept/Reject is being sent.
  final Set<String> _answeringDeals = {};
  // Title of the sourcing request this chat is linked to; locks the item
  // name in Propose Deal.
  String? _requestTitle;
  // Unverified accounts can only view chats (except with SwkHarvest
  // Support). Null until known; the server checks again on every send.
  bool? _canChat;
  Map<String, dynamic> _myAccount = {};

  // Chat translation (services/chat_translator.dart), per message id.
  final Map<String, String> _translated = {}; // id -> translated text
  final Map<String, String> _translatedFrom = {}; // id -> source language
  final Set<String> _showTranslation = {}; // ids showing the translation
  final Set<String> _translating = {};
  final Set<String> _autoTried = {}; // ids auto-translate already looked at
  bool get _autoTranslate => _conversationId != null && ChatTranslator.isAuto(_conversationId!);

  static String _msgKey(Map<String, dynamic> msg) => (msg['id'] ?? msg['createdAt'] ?? msg.hashCode).toString();

  // Typed messages from the other person can be translated (cards and
  // locations already follow EN | 中文).
  bool _canTranslate(Map<String, dynamic> msg, bool isMe) {
    if (isMe || !ChatTranslator.available) return false;
    final type = (msg['type'] ?? 'text').toString();
    final text = (msg['text'] ?? '').toString();
    return type == 'text' && RegExp(r'[^\s\d\p{P}\p{S}]', unicode: true).hasMatch(text);
  }

  Future<void> _translate(Map<String, dynamic> msg, {bool auto = false}) async {
    final key = _msgKey(msg);
    final text = (msg['text'] ?? '').toString();
    // Already translated: just show it again.
    if (_translated.containsKey(key)) {
      setState(() => _showTranslation.add(key));
      return;
    }
    if (_translating.contains(key)) return;
    void say(String m) {
      if (!auto && mounted) showCenterNotice(context, SnackBar(content: Text(tr(m))));
    }

    setState(() => _translating.add(key));
    try {
      final to = ChatTranslator.chatLanguage.value;
      final sure = await ChatTranslator.detect(text);
      if (sure == to) return say('This message is already in your chat language.');
      if (sure != 'und' && !ChatTranslator.canTranslate(sure)) {
        return say(trf("{0} can't be translated on the phone yet.", [ChatTranslator.languageName(sure)]));
      }
      // Short messages ("ok boss", "berapa?") get a best guess.
      final from = await ChatTranslator.guessSource(text, to);
      if (from == null) return say('This message is already in your chat language.');
      final missing = await ChatTranslator.missingModels(from, to);
      if (missing.isNotEmpty) {
        if (!mounted || !await askLanguageDownload(context, missing)) {
          // Declined: stop auto-translating this chat (it would keep asking).
          if (auto && _conversationId != null) await ChatTranslator.setAuto(_conversationId!, false);
          return;
        }
      }
      final result = await ChatTranslator.translate(text, from: from, to: to);
      if (!mounted || result.trim().isEmpty) return;
      setState(() {
        _translated[key] = result;
        _translatedFrom[key] = from;
        _showTranslation.add(key);
      });
    } catch (_) {
      say('Could not translate this message. Please try again.');
    } finally {
      if (mounted) setState(() => _translating.remove(key));
    }
  }

  void _onChatLanguageChanged() {
    if (!mounted) return;
    // Old translations are in the previous language.
    setState(() {
      _translated.clear();
      _translatedFrom.clear();
      _showTranslation.clear();
      _autoTried.clear();
    });
  }

  Future<void> _toggleAutoTranslate() async {
    final id = _conversationId;
    if (id == null) return;
    final on = !ChatTranslator.isAuto(id);
    await ChatTranslator.setAuto(id, on);
    if (!mounted) return;
    setState(() {
      _autoTried.clear();
      if (!on) _showTranslation.clear();
    });
  }

  // This chat is in the user's Archived list / pinned to the top.
  bool _archived = false;
  bool _pinned = false;

  Future<void> _togglePinned() async {
    final id = _conversationId;
    if (id == null) return;
    final pinned = !_pinned;
    try {
      await ApiService.pinConversation(id, _me, pinned: pinned);
      if (!mounted) return;
      setState(() {
        _pinned = pinned;
        if (pinned) _archived = false; // pinning moves it back to the inbox
      });
      showCenterNotice(context, SnackBar(content: Text(tr(pinned ? 'Chat pinned.' : 'Chat unpinned.'))));
    } catch (e) {
      if (!mounted) return;
      showCenterNotice(context, SnackBar(content: Text(tr(e is ApiException ? e.message : 'Could not update the chat.')), backgroundColor: Colors.red));
    }
  }

  Future<void> _toggleArchived() async {
    final id = _conversationId;
    if (id == null) return;
    final archived = !_archived;
    try {
      await ApiService.archiveConversation(id, _me, archived: archived);
      if (!mounted) return;
      setState(() {
        _archived = archived;
        if (archived) _pinned = false; // archiving unpins
      });
      showCenterNotice(context, SnackBar(content: Text(tr(archived ? 'Chat archived.' : 'Chat moved back to your inbox.'))));
    } catch (e) {
      if (!mounted) return;
      showCenterNotice(context, SnackBar(content: Text(tr(e is ApiException ? e.message : 'Could not update the chat.')), backgroundColor: Colors.red));
    }
  }

  Future<void> _deleteChat() async {
    final id = _conversationId;
    if (id == null) return;
    if (!await _confirmDeleteChat(context, _contactName)) return;
    try {
      await ApiService.deleteConversation(id, _me);
      if (!mounted) return;
      showCenterNotice(context, SnackBar(content: Text(tr('Chat deleted.'))));
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      showCenterNotice(context, SnackBar(content: Text(tr(e is ApiException ? e.message : 'Could not delete the chat.')), backgroundColor: Colors.red));
    }
  }

  void _readRequest(Map<String, dynamic> conversation) {
    _archived = conversation['archived'] == true;
    _pinned = conversation['pinned'] == true;
    final request = conversation['request'];
    _requestTitle = request is Map ? request['title']?.toString() : null;
  }

  String get _me => widget.currentUserEmail.toLowerCase().trim();

  @override
  void initState() {
    super.initState();
    _conversationId = widget.conversationId;
    _contactName = widget.contactName.isNotEmpty ? widget.contactName : widget.contactEmail;
    ChatTranslator.chatLanguage.addListener(_onChatLanguageChanged);
    if (widget.initialMessage != null) _input.text = widget.initialMessage!;
    _input.addListener(() => setState(() {}));
    _open();
    _checkCanChat();
  }

  Future<void> _checkCanChat() async {
    try {
      final account = await ApiService.getMyAccount(_me);
      var ok = account['verified'] == true || account['isAdmin'] == true;
      if (!ok) {
        try {
          final support = await ApiService.getSupportContact();
          ok = support.email.toLowerCase() == widget.contactEmail.toLowerCase();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _myAccount = account;
        _canChat = ok;
      });
    } catch (_) {
      // Unknown: leave the box; the server refuses if not allowed.
    }
  }

  Future<void> _openVerification() async {
    if (_myAccount.isEmpty) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => VerificationScreen(account: _myAccount)));
    if (mounted) _checkCanChat();
  }

  Widget _buildViewOnlyNotice() {
    final checking = _myAccount['verificationStatus'] == 'pending';
    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFFFFFBEB),
          border: Border(top: BorderSide(color: Color(0xFFFCD34D))),
        ),
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(
          children: [
            const Icon(LucideIcons.lock, size: 16, color: Color(0xFFB45309)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                tr(checking
                    ? 'View only: your verification is being checked. You can reply once it passes.'
                    : 'View only: verify your account to send messages, deals and payments.'),
                style: const TextStyle(fontSize: 12, color: Color(0xFF92400E), fontWeight: FontWeight.w600),
              ),
            ),
            if (!checking)
              TextButton(
                onPressed: _openVerification,
                child: Text(tr('Verify now'), style: const TextStyle(color: _darkGreen, fontWeight: FontWeight.bold)),
              ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    ChatTranslator.chatLanguage.removeListener(_onChatLanguageChanged);
    _poller?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      if (_conversationId == null || widget.requestId != null) {
        final c = await ApiService.startConversation(
          email: _me,
          name: widget.currentUserName,
          otherEmail: widget.contactEmail,
          otherName: widget.contactName,
          requestId: widget.requestId,
        );
        _conversationId = c['id']?.toString();
        _readRequest(c);
        final name = c['otherName']?.toString();
        if (name != null && name.isNotEmpty) _contactName = name;
      }
      await _refresh();
      _poller ??= Timer.periodic(const Duration(seconds: 3), (_) => _refresh(silent: true));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _refresh({bool silent = false}) async {
    final id = _conversationId;
    if (id == null) return;
    try {
      final result = await ApiService.getMessages(id, _me);
      final msgs = result.messages;
      if (!mounted) return;
      final grew = msgs.length != _messages.length;
      setState(() {
        _readRequest(result.conversation);
        _messages = msgs;
        _isLoading = false;
      });
      if (grew) _scrollToBottom();
    } catch (e) {
      if (!mounted || silent) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _conversationId == null) return;
    _input.clear();
    await _deliver({'type': 'text', 'text': text});
  }

  // Location button: pick a spot on the map, then send it.
  Future<void> _pickAndSendLocation() async {
    if (_conversationId == null) return;
    final picked = await Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute(builder: (_) => const LocationPickerScreen()),
    );
    if (picked == null || !mounted) return;
    await _deliver({
      'type': 'location',
      'location': {'lat': picked.lat, 'lng': picked.lng, 'label': picked.label},
    });
  }

  // Propose Deal button: either side fills in the offer (selling or buying),
  // then it is sent as a deal card the other side can accept or reject.
  Future<void> _proposeDeal() async {
    if (_conversationId == null) return;
    final deal = await showDealProposalSheet(context, lockedItem: _requestTitle);
    if (deal == null || !mounted) return;
    await _deliver({'type': 'deal', 'deal': deal});
  }

  Future<void> _respondToDeal(Map<String, dynamic> msg, {required bool accept}) async {
    final id = _conversationId;
    final messageId = msg['id']?.toString();
    if (id == null || messageId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(accept ? 'Accept this deal?' : 'Reject this deal?')),
        content: Text(tr(accept
            ? trf('You are agreeing to {0}\'s offer. This cannot be undone.', [_contactName])
            : trf('{0} will be told you rejected the offer. This cannot be undone.', [_contactName]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr(accept ? 'Accept' : 'Reject'),
                style: TextStyle(color: accept ? _green : Colors.red, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _answeringDeals.add(messageId));
    try {
      final result = await ApiService.respondToDeal(id, messageId, _me, accept: accept);
      if (!mounted) return;
      final checkout = result.checkoutMessage;
      setState(() {
        _messages = [
          for (final m in _messages) m['id']?.toString() == messageId ? result.message : m,
          if (checkout != null && !_messages.any((m) => m['id']?.toString() == checkout['id']?.toString())) checkout,
        ];
      });
      final order = result.order;
      if (order != null) {
        if (checkout != null) _scrollToBottom();
        showCenterNotice(context, 
          SnackBar(
            // Either side can propose, so the person accepting may be the
            // seller: then it's the other person who chooses how to pay.
            content: Text(order['buyerEmail']?.toString().toLowerCase() != _me.toLowerCase()
                ? trf('Order {0} created. {1} will choose how to pay - see it in Orders > My Contract.', [order['orderNumber'], _contactName])
                : checkout != null
                    ? trf('Order {0} created. Choose how to pay below.', [order['orderNumber']])
                    : trf('Order {0} created. Pay for it in Orders > My Order.', [order['orderNumber']])),
            backgroundColor: _green,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      showCenterNotice(context, 
        SnackBar(content: Text(tr(e.toString())), backgroundColor: Colors.red),
      );
      // The deal may have been answered elsewhere; show its real status.
      _refresh(silent: true);
    } finally {
      if (mounted) setState(() => _answeringDeals.remove(messageId));
    }
  }

  // The buyer's answer on the automatic checkout card: payment + address.
  Future<void> _confirmCheckout(
    Map<String, dynamic> msg, {
    required String paymentOption,
    required String address,
    double? lat,
    double? lng,
  }) async {
    final id = _conversationId;
    final messageId = msg['id']?.toString();
    if (id == null || messageId == null) return;
    final result = await ApiService.confirmDealCheckout(
      id,
      messageId,
      _me,
      paymentOption: paymentOption,
      deliveryAddress: address,
      deliveryLat: lat,
      deliveryLng: lng,
    );
    if (!mounted) return;
    setState(() {
      _messages = [
        for (final m in _messages) m['id']?.toString() == messageId ? result.message : m,
      ];
    });
    showCenterNotice(
      context,
      SnackBar(
        content: Text(tr(paymentOption == 'cash'
            ? 'Saved. The seller can now prepare your order.'
            : 'Saved. Pay now so the seller can start preparing your order.')),
        backgroundColor: _green,
      ),
    );
  }

  // A saved address from the address book, as one line for the seller.
  Future<ChosenAddress?> _pickSavedAddress() async {
    final a = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => AddressBookScreen(email: _me, selectMode: true, defaultRecipientName: widget.currentUserName)),
    );
    if (a == null) return null;
    final phone = (a['phone'] ?? '').toString();
    final division = (a['division'] ?? '').toString();
    return (
      address: [
        '${a['recipientName']}${phone.isEmpty ? '' : ' ($phone)'}',
        a['address'],
        if (division.isNotEmpty) division,
      ].join(', '),
      lat: (a['lat'] as num?)?.toDouble(),
      lng: (a['lng'] as num?)?.toDouble(),
    );
  }

  Future<ChosenAddress?> _pickAddressOnMap() async {
    final picked = await Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute(builder: (_) => const LocationPickerScreen()),
    );
    if (picked == null) return null;
    return (
      address: picked.label.isNotEmpty ? picked.label : '${picked.lat.toStringAsFixed(5)}, ${picked.lng.toStringAsFixed(5)}',
      lat: picked.lat,
      lng: picked.lng,
    );
  }

  // Shows [content] as a pending bubble, sends it, then swaps in the saved
  // message (or marks it failed so it can be retried).
  Future<void> _deliver(Map<String, dynamic> content) async {
    final id = _conversationId;
    if (id == null) return;

    final pending = {
      ...content,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'failed': false,
    };
    setState(() => _pending.add(pending));
    _scrollToBottom();

    try {
      final Map<String, dynamic> saved;
      if (content['type'] == 'deal') {
        saved = await ApiService.sendDeal(id, _me, (content['deal'] as Map).cast<String, dynamic>());
      } else if (content['type'] == 'location') {
        final loc = content['location'] as Map<String, dynamic>;
        saved = await ApiService.sendLocation(
          id,
          _me,
          lat: (loc['lat'] as num).toDouble(),
          lng: (loc['lng'] as num).toDouble(),
          label: loc['label']?.toString() ?? '',
        );
      } else {
        saved = await ApiService.sendMessage(id, _me, content['text'].toString());
      }
      if (!mounted) return;
      setState(() {
        _pending.remove(pending);
        _messages = [..._messages, saved];
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => pending['failed'] = true);
      showCenterNotice(context, 
        SnackBar(content: Text(tr(e.toString())), backgroundColor: Colors.red),
      );
    }
  }

  // Re-sends a message that failed to send.
  void _retry(Map<String, dynamic> pending) {
    setState(() => _pending.remove(pending));
    _deliver({
      'type': pending['type'] ?? 'text',
      'text': pending['text'],
      'location': pending['location'],
      'deal': pending['deal'],
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: _navbarColor,
        surfaceTintColor: _navbarColor,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0.5,
        titleSpacing: 0,
        // Tap the photo or name to view the contact's profile.
        title: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => openUserProfile(context, email: widget.contactEmail, name: _contactName),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                UserAvatar(email: widget.contactEmail, name: _contactName, radius: 19),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(_contactName),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF0F172A)),
                      ),
                      Text(
                        tr('Tap to view profile'),
                        style: TextStyle(fontSize: 10.5, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          if (ChatTranslator.available)
            PopupMenuButton<String>(
              tooltip: tr('Translation'),
              icon: Icon(LucideIcons.languages, color: _autoTranslate ? _green : const Color(0xFF0F172A)),
              onSelected: (v) {
                if (v == 'auto') _toggleAutoTranslate();
                if (v == 'lang') pickChatLanguage(context);
              },
              itemBuilder: (_) => [
                CheckedPopupMenuItem(
                  value: 'auto',
                  checked: _autoTranslate,
                  enabled: _conversationId != null,
                  child: Text(tr('Auto-translate this chat')),
                ),
                PopupMenuItem(
                  value: 'lang',
                  child: Text(trf('Chat language: {0}', [ChatTranslator.choices[ChatTranslator.chatLanguage.value]])),
                ),
              ],
            ),
          PopupMenuButton<String>(
            tooltip: tr('More'),
            icon: const Icon(LucideIcons.ellipsisVertical, color: Color(0xFF0F172A)),
            enabled: _conversationId != null,
            onSelected: (v) {
              if (v == 'pin') _togglePinned();
              if (v == 'archive') _toggleArchived();
              if (v == 'delete') _deleteChat();
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'pin', child: Text(tr(_pinned ? 'Unpin chat' : 'Pin chat'))),
              PopupMenuItem(value: 'archive', child: Text(tr(_archived ? 'Unarchive chat' : 'Archive chat'))),
              PopupMenuItem(value: 'delete', child: Text(tr('Delete chat'), style: const TextStyle(color: Colors.red))),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _buildMessages()),
          _canChat == false ? _buildViewOnlyNotice() : _buildComposer(),
        ],
      ),
    );
  }

  Widget _buildMessages() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: _green));
    }
    if (_error != null && _messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tr(_error!), textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF475569))),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _open, child: Text(tr('Retry'))),
            ],
          ),
        ),
      );
    }

    final all = [..._messages, ..._pending];
    if (all.isEmpty) {
      return Center(
        child: Container(
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(8)),
          child: Text(
            trf('Say hello to {0} 👋', [_contactName]),
            style: const TextStyle(fontSize: 12, color: Color(0xFF54656F)),
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      itemCount: all.length,
      itemBuilder: (context, i) {
        final msg = all[i];
        final isPending = i >= _messages.length;
        final time = _parseTime(msg['createdAt']) ?? DateTime.now();
        final prevTime = i > 0 ? _parseTime(all[i - 1]['createdAt']) : null;
        final showDay = prevTime == null || !_sameDay(prevTime, time);

        return Column(
          children: [
            if (showDay)
              Container(
                margin: const EdgeInsets.symmetric(vertical: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(8)),
                child: Text(tr(_dayLabel(time)), style: const TextStyle(fontSize: 11, color: Color(0xFF54656F))),
              ),
            _buildBubble(msg, time, isPending),
          ],
        );
      },
    );
  }

  Widget _buildBubble(Map<String, dynamic> msg, DateTime time, bool isPending) {
    final isMe = isPending || msg['senderEmail'] == _me;
    final failed = msg['failed'] == true;

    Widget status;
    if (failed) {
      status = const Icon(LucideIcons.alertCircle, size: 12, color: Colors.red);
    } else if (isPending) {
      status = const Icon(LucideIcons.clock, size: 11, color: Colors.grey);
    } else if (msg['readAt'] != null) {
      status = const Icon(LucideIcons.checkCheck, size: 13, color: Color(0xFF34B7F1));
    } else {
      status = const Icon(LucideIcons.check, size: 13, color: Colors.grey);
    }

    final isLocation = msg['type'] == 'location' && msg['location'] is Map;
    final meta = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(tr(_clock(time)), style: const TextStyle(color: Color(0xFF667781), fontSize: 10)),
        if (isMe) ...[const SizedBox(width: 3), status],
      ],
    );

    if (msg['type'] == 'checkout' && msg['checkout'] is Map) {
      final checkout = msg['checkout'] as Map;
      final isBuyer = checkout['buyerEmail']?.toString() == _me;
      final orderId = checkout['order']?.toString();
      final pay = ChatConversationScreen.payOrder;
      return Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: CheckoutCard(
            key: ValueKey('checkout-${msg['id']}-${checkout['status']}'),
            checkout: checkout,
            isBuyer: isBuyer,
            otherName: _contactName,
            meta: meta,
            onConfirm: isBuyer
                ? ({required String paymentOption, required String address, double? lat, double? lng}) => _confirmCheckout(
                      msg,
                      paymentOption: paymentOption,
                      address: address,
                      lat: lat,
                      lng: lng,
                    )
                : null,
            onPickSaved: isBuyer ? _pickSavedAddress : null,
            onPickOnMap: isBuyer ? _pickAddressOnMap : null,
            onPay: isBuyer && orderId != null && pay != null ? () => pay(orderId) : null,
          ),
        ),
      );
    }

    if (msg['type'] == 'deal' && msg['deal'] is Map) {
      final messageId = msg['id']?.toString();
      final card = Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: DealCard(
          deal: msg['deal'] as Map,
          isMine: isMe,
          otherName: _contactName,
          meta: meta,
          busy: messageId != null && _answeringDeals.contains(messageId),
          onAccept: isPending ? null : () => _respondToDeal(msg, accept: true),
          onReject: isPending ? null : () => _respondToDeal(msg, accept: false),
        ),
      );
      return Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: failed
            ? GestureDetector(onTap: () => _retry(msg), child: Tooltip(message: tr('Tap to retry'), child: card))
            : card,
      );
    }

    final bubble = Container(
      margin: const EdgeInsets.only(bottom: 4),
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
      padding: isLocation ? const EdgeInsets.all(4) : const EdgeInsets.fromLTRB(10, 7, 8, 5),
      decoration: BoxDecoration(
        color: isMe ? const Color(0xFFD9FDD3) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(10),
          topRight: const Radius.circular(10),
          bottomLeft: isMe ? const Radius.circular(10) : Radius.zero,
          bottomRight: isMe ? Radius.zero : const Radius.circular(10),
        ),
      ),
      child: isLocation
          ? _buildLocationContent(msg['location'] as Map, meta)
          : _buildTextContent(msg, isMe, isPending, meta),
    );

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: failed
          ? GestureDetector(onTap: () => _retry(msg), child: Tooltip(message: tr('Tap to retry'), child: bubble))
          : bubble,
    );
  }

  // Message text, with "Translate" / "Show original" under messages from
  // the other person (services/chat_translator.dart).
  Widget _buildTextContent(Map<String, dynamic> msg, bool isMe, bool isPending, Widget meta) {
    final original = Text(tr(msg['text']?.toString() ?? ''), style: const TextStyle(color: Color(0xFF111B21), fontSize: 14));
    if (isPending || !_canTranslate(msg, isMe)) {
      return Wrap(
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 8,
        children: [original, meta],
      );
    }
    final key = _msgKey(msg);
    if (_autoTranslate && _autoTried.add(key)) {
      Future.microtask(() => _translate(msg, auto: true));
    }
    final showing = _showTranslation.contains(key) && _translated.containsKey(key);
    final busy = _translating.contains(key);
    const linkStyle = TextStyle(fontSize: 11, color: Color(0xFF1D4ED8), fontWeight: FontWeight.w600);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        showing
            ? Text(_translated[key]!, style: const TextStyle(color: Color(0xFF111B21), fontSize: 14))
            : original,
        const SizedBox(height: 3),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy)
              Text(tr('Translating...'), style: const TextStyle(fontSize: 11, color: Color(0xFF667781)))
            else if (showing) ...[
              Text(trf('Translated from {0} · ', [tr(ChatTranslator.languageName(_translatedFrom[key] ?? ''))]),
                  style: const TextStyle(fontSize: 11, color: Color(0xFF667781))),
              GestureDetector(
                onTap: () => setState(() => _showTranslation.remove(key)),
                child: Text(tr('Show original'), style: linkStyle),
              ),
            ] else
              GestureDetector(onTap: () => _translate(msg), child: Text(tr('Translate'), style: linkStyle)),
            const SizedBox(width: 10),
            meta,
          ],
        ),
      ],
    );
  }

  // Map preview + address; tap opens the spot in Google Maps.
  Widget _buildLocationContent(Map location, Widget meta) {
    final lat = (location['lat'] as num?)?.toDouble();
    final lng = (location['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return Text(tr('Location unavailable'));
    final label = (location['label'] ?? '').toString();

    return InkWell(
      onTap: () => openInGoogleMaps(lat, lng),
      child: SizedBox(
        width: 230,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LocationPreview(lat: lat, lng: lng),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(LucideIcons.mapPin, size: 14, color: Colors.red),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      tr(label.isNotEmpty ? label : '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: Color(0xFF111B21)),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 2, 6, 2),
              child: Row(
                children: [
                  Text(
                    tr('Open in Google Maps'),
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                  ),
                  const Spacer(),
                  meta,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComposer() {
    final canSend = _input.text.trim().isNotEmpty && _conversationId != null;
    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
        ),
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(24)),
                child: TextField(
                  controller: _input,
                  minLines: 1,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  style: const TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    hintText: tr('Message'),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: tr('Propose deal'),
              onPressed: _conversationId == null ? null : _proposeDeal,
              icon: const Icon(LucideIcons.fileSignature, color: _darkGreen),
            ),
            IconButton(
              tooltip: tr('Send location'),
              onPressed: _conversationId == null ? null : _pickAndSendLocation,
              icon: const Icon(LucideIcons.mapPin, color: _darkGreen),
            ),
            Material(
              color: canSend ? _darkGreen : const Color(0xFF9CA3AF),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: canSend ? _send : null,
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(LucideIcons.send, color: Colors.white, size: 18),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
