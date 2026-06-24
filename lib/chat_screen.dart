import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

class ChatScreen extends StatefulWidget {
  final String initialSelectedUser;
  final String? initialMessage;

  const ChatScreen({
    super.key,
    required this.initialSelectedUser,
    this.initialMessage,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _msgController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  
  late String _selectedUser;

  // Active WhatsApp thread lists
  final List<Map<String, dynamic>> _threads = [
    {
      'name': 'Abang Johari',
      'role': 'Bario Highland Rice Farmer',
      'lastMessage': 'Salam Evelyn! All red rice is vacuum packed inside Bario to preserve aroma.',
      'time': '10:12 AM',
      'unreadCount': 0,
      'color': 0xFF059669,
    },
    {
      'name': 'Douglas Panyau',
      'role': 'Serian Pepper Grower',
      'lastMessage': 'Salam! The Organic Pepper Hill lot has cleared state inspector checks.',
      'time': 'Yesterday',
      'unreadCount': 1,
      'color': 0xFF0284C7,
    },
    {
      'name': 'Fatimah binti Hassan',
      'role': 'Sourcing Partner (Buyer)',
      'lastMessage': 'Hi! Do you have fresh sweet potatoes available for bulk logistics dispatch?',
      'time': '3 days ago',
      'unreadCount': 3,
      'color': 0xFF7C3AED,
    },
  ];

  // Map messages by contact
  late Map<String, List<Map<String, dynamic>>> _messagesByContact;

  final Map<String, List<String>> _quickRepliesByContact = {
    'Abang Johari': [
      "Is this crop fully certified organic?",
      "Can we arrange vacuum pack seal?",
      "How soon can dispatch go to civil airport?",
    ],
    'Douglas Panyau': [
      "What is the certificate number?",
      "Are bulk discounts for 200kg+ eligible?",
      "Can we schedule sample delivery?",
    ],
    'Fatimah binti Hassan': [
      "Yes, 400kg is ready for transport.",
      "Are your transit cold boxes sterilized?",
      "Let's sign the wholesale contract.",
    ]
  };

  @override
  void initState() {
    super.initState();
    _selectedUser = widget.initialSelectedUser;

    _messagesByContact = {
      'Abang Johari': [
        {
          'sender': 'buyer',
          'senderName': 'Evelyn Wong',
          'text': 'Hello Abang Johari! I noticed your Bario Highland Red Rice of A-Grade quality. Is it possible to arrange a direct shipping contract to Kuching with customized vacuum packaging?',
          'time': '09:15 AM',
          'isRead': true,
        },
        {
          'sender': 'farmer',
          'senderName': 'Abang Johari',
          'text': 'Salam Evelyn! Yes, certainly. All our red rice is packed in sturdy food-grade bags in Bario. I can absolutely do vacuum seal packaging for you, which preserves the nutty aroma even longer! It will be ready in 2 days.',
          'time': '10:05 AM',
          'isRead': true,
        },
        {
          'sender': 'buyer',
          'senderName': 'Evelyn Wong',
          'text': 'Excellent! I have placed an initial trial order of 50kg. Let me know once dispatch is confirmed. Terima kasih!',
          'time': '10:12 AM',
          'isRead': true,
        }
      ],
      'Douglas Panyau': [
        {
          'sender': 'buyer',
          'senderName': 'Evelyn Wong',
          'text': 'Hi Mr. Douglas! Is the premium panyau pepper from Serian lot fully pesticide-free?',
          'time': 'Yesterday',
          'isRead': true,
        },
        {
          'sender': 'farmer',
          'senderName': 'Douglas Panyau',
          'text': 'Yes, 100% of the Pepper Hill fields use zero chemical sprays. Checked and cleared by state eco inspectors!',
          'time': 'Yesterday',
          'isRead': false,
        }
      ],
      'Fatimah binti Hassan': [
        {
          'sender': 'farmer',
          'senderName': 'Fatimah binti Hassan',
          'text': 'Hi! Do you have fresh sweet potatoes available for bulk logistics dispatch? Sourcing 300kg for regional hypermarket chain.',
          'time': '3 days ago',
          'isRead': false,
        }
      ]
    };

    // If initial selected user is specified, but not in our default maps, populate empty list
    if (_selectedUser.isNotEmpty && !_messagesByContact.containsKey(_selectedUser)) {
      _messagesByContact[_selectedUser] = [];
    }

    // Insert user's custom-initiated message if specified
    if (_selectedUser.isNotEmpty && widget.initialMessage != null) {
      _messagesByContact[_selectedUser]!.add({
        'sender': 'buyer',
        'senderName': 'Evelyn Wong',
        'text': widget.initialMessage!,
        'time': 'Just now',
        'isRead': false,
      });
      _simulateFarmerReply(widget.initialMessage!);
    }
  }

  void _sendMessage(String text) {
    if (text.trim().isEmpty || _selectedUser.isEmpty) return;

    setState(() {
      _messagesByContact[_selectedUser]!.add({
        'sender': 'buyer',
        'senderName': 'Evelyn Wong',
        'text': text,
        'time': 'Just now',
        'isRead': false,
      });

      // Update thread last message
      final threadIdx = _threads.indexWhere((t) => t['name'] == _selectedUser);
      if (threadIdx != -1) {
        _threads[threadIdx]['lastMessage'] = text;
        _threads[threadIdx]['time'] = 'Just now';
      }
    });

    _msgController.clear();
    _scrollToBottom();
    _simulateFarmerReply(text);
  }

  void _simulateFarmerReply(String originalText) {
    final contactName = _selectedUser;
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (!mounted || _selectedUser != contactName) return;
      
      String reply = "Got it! Let me verify the harvest storage stocks and reply shortly on SwkHarvest platform.";
      final lower = originalText.toLowerCase();

      if (contactName == 'Abang Johari') {
        if (lower.contains('organic')) {
          reply = "Our highland fields use zero chemical sprays. Handpicked by local Bario cooperative families!";
        } else if (lower.contains('vacuum') || lower.contains('pack')) {
          reply = "Of course! Vacuum packing helps preserve flavor for months. Standardized in 1kg/2.5kg bags.";
        }
      } else if (contactName == 'Douglas Panyau') {
        if (lower.contains('discount') || lower.contains('discount')) {
          reply = "For corporate sourcing of 200kg+, we offer 8% off standard prices. Let's arrange shipping next week!";
        }
      } else if (contactName == 'Fatimah binti Hassan') {
        reply = "Wonderful! I have received your confirmation. I'll arrange standard transport payload to Kuching port.";
      }

      setState(() {
        _messagesByContact[contactName]!.add({
          'sender': 'farmer',
          'senderName': contactName,
          'text': reply,
          'time': 'Just now',
          'isRead': false,
        });

        // Update thread preview
        final threadIdx = _threads.indexWhere((t) => t['name'] == contactName);
        if (threadIdx != -1) {
          _threads[threadIdx]['lastMessage'] = reply;
          _threads[threadIdx]['time'] = 'Just now';
        }
      });
      _scrollToBottom();
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_selectedUser.isEmpty) {
      return _buildThreadsList();
    }
    return _buildConversationDetail();
  }

  Widget _buildThreadsList() {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Row(
          children: const [
            Icon(LucideIcons.messageSquare, color: Color(0xFF059669)),
            SizedBox(width: 8),
            Text(
              'Harvest Messages',
              style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0F172A), fontSize: 18),
            ),
          ],
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft, color: Color(0xFF0F172A)),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: Colors.white,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: const [
                  Icon(LucideIcons.search, size: 16, color: Colors.grey),
                  SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      style: TextStyle(fontSize: 12),
                      decoration: InputDecoration(
                        hintText: 'Search chats or growers...',
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          
          Expanded(
            child: ListView.separated(
              itemCount: _threads.length,
              separatorBuilder: (context, idx) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
              itemBuilder: (context, index) {
                final thread = _threads[index];
                final hasUnread = thread['unreadCount'] > 0;
                return InkWell(
                  onTap: () {
                    setState(() {
                      _selectedUser = thread['name'];
                      thread['unreadCount'] = 0; // mark read
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: Color(thread['color']),
                          child: Text(
                            thread['name'].substring(0, 2),
                            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 14),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    thread['name'],
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14.5,
                                      color: hasUnread ? const Color(0xFF0F172A) : const Color(0xFF475569),
                                    ),
                                  ),
                                  Text(
                                    thread['time'],
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: hasUnread ? const Color(0xFF059669) : Colors.grey,
                                      fontWeight: hasUnread ? FontWeight.bold : FontWeight.normal,
                                    ),
                                  )
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                thread['role'],
                                style: const TextStyle(fontSize: 10.5, color: Color(0xFF059669), fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                thread['lastMessage'],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: hasUnread ? const Color(0xFF1E293B) : Colors.grey,
                                  fontWeight: hasUnread ? FontWeight.bold : FontWeight.normal,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (hasUnread) ...[
                          const SizedBox(width: 8),
                          Container(
                            margin: const EdgeInsets.only(top: 20),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                            decoration: const BoxDecoration(
                              color: Color(0xFF059669),
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '${thread['unreadCount']}',
                              style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                            ),
                          )
                        ]
                      ],
                    ),
                  ),
                );
              },
            ),
          )
        ],
      ),
    );
  }

  Widget _buildConversationDetail() {
    final curMsgs = _messagesByContact[_selectedUser] ?? [];
    final quickReplies = _quickRepliesByContact[_selectedUser] ?? [
      "Certified organic?",
      "Transit boxes ready?",
      "Sample delivery timeline?"
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFE5DDD5),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft, color: Color(0xFF0F172A)),
          onPressed: () {
            setState(() {
              _selectedUser = ''; // Go Back to Thread List
            });
          },
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: const Color(0xFF059669),
              child: Text(
                _selectedUser.substring(0, 2),
                style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 11),
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _selectedUser,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Color(0xFF0F172A)),
                ),
                Row(
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: const BoxDecoration(color: Colors.green, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 4),
                    const Text('Online / Active Grower', style: TextStyle(color: Colors.grey, fontSize: 9)),
                  ],
                )
              ],
            )
          ],
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: const Color(0xFFFFFBEB),
            child: Row(
              children: [
                const Icon(LucideIcons.tag, size: 14, color: Color(0xFFD97706)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Context Active Negotiation • Partner ID: ${_selectedUser}',
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFFB45309)),
                  ),
                ),
              ],
            ),
          ),
          
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(12),
              itemCount: curMsgs.length,
              itemBuilder: (context, index) {
                final msg = curMsgs[index];
                final isMe = msg['sender'] == 'buyer';
                
                return Align(
                  alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: isMe ? const Color(0xFFDCF8C6) : Colors.white,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(12),
                        topRight: const Radius.circular(12),
                        bottomLeft: isMe ? const Radius.circular(12) : Radius.zero,
                        bottomRight: isMe ? Radius.zero : const Radius.circular(12),
                      ),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 2, offset: const Offset(0, 1))
                      ]
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          msg['text'],
                          style: const TextStyle(color: Color(0xFF1E293B), fontSize: 12.5),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              msg['time'],
                              style: const TextStyle(color: Colors.grey, fontSize: 8),
                            ),
                            if (isMe) ...[
                              const SizedBox(width: 4),
                              Icon(
                                LucideIcons.checkCheck,
                                size: 11,
                                color: msg['isRead'] ? Colors.blue : Colors.grey,
                              )
                            ]
                          ],
                        )
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          Container(
            height: 44,
            color: Colors.white,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: quickReplies.length,
              itemBuilder: (context, index) {
                final text = quickReplies[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  child: ActionChip(
                    padding: EdgeInsets.zero,
                    label: Text(
                      text,
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                    ),
                    backgroundColor: const Color(0xFFF1F5F9),
                    onPressed: () => _sendMessage(text),
                  ),
                );
              },
            ),
          ),

          SafeArea(
            child: Container(
              padding: const EdgeInsets.all(10),
              color: const Color(0xFFF6F6F6),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Row(
                        children: [
                          const SizedBox(width: 10),
                          const Icon(LucideIcons.smile, color: Colors.grey, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _msgController,
                              style: const TextStyle(fontSize: 12),
                              decoration: const InputDecoration(
                                hintText: 'Negotiate specs with partner...',
                                border: InputBorder.none,
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => _sendMessage(_msgController.text),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: const BoxDecoration(color: Color(0xFF075E54), shape: BoxShape.circle),
                      child: const Icon(LucideIcons.send, color: Colors.white, size: 15),
                    ),
                  )
                ],
              ),
            ),
          )
        ],
      ),
    );
  }
}
