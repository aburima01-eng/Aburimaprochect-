import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static const conversationId = '00000000-0000-4000-8000-000000000001';

  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  RealtimeChannel? _channel;
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _replyTo;
  Map<String, dynamic>? _editing;

  @override
  void initState() {
    super.initState();
    _loadMessages();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    super.dispose();
  }

  Future<void> _loadMessages() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final rows = await Supabase.instance.client
          .from('messages')
          .select()
          .eq('conversation_id', conversationId)
          .isFilter('deleted_at', null)
          .order('created_at', ascending: true);

      if (!mounted) return;
      setState(() {
        _messages = List<Map<String, dynamic>>.from(rows);
        _loading = false;
      });
      _subscribe();
      await _scrollToBottom();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحميل المحادثة';
        _loading = false;
      });
    }
  }

  void _subscribe() {
    if (_channel != null) return;
    _channel = Supabase.instance.client
        .channel('private-chat-$conversationId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: conversationId,
          ),
          callback: (_) => unawaited(_loadMessages()),
        )
        .subscribe();
  }

  Future<void> _scrollToBottom() async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!mounted || !_scrollController.hasClients) return;
    _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  Future<void> _send() async {
    final body = _controller.text.trim();
    if (body.isEmpty) return;

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    _controller.clear();
    try {
      if (_editing != null) {
        await Supabase.instance.client.rpc(
          'edit_message',
          params: {'target_message': _editing!['id'], 'new_body': body},
        );
        _editing = null;
      } else {
        await Supabase.instance.client.from('messages').insert({
          'conversation_id': conversationId,
          'sender_id': user.id,
          'kind': 'text',
          'body': body,
          'reply_to': _replyTo?['id'],
        });
      }
      _replyTo = null;
      await _loadMessages();
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'تعذر إرسال الرسالة');
    }
  }

  Future<void> _softDelete(Map<String, dynamic> message) async {
    await Supabase.instance.client.rpc(
      'soft_delete_message',
      params: {'target_message': message['id']},
    );
    await _loadMessages();
  }

  Future<void> _toggleReaction(
    Map<String, dynamic> message,
    String emoji,
  ) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    final existing = await Supabase.instance.client
        .from('message_reactions')
        .select('emoji')
        .eq('message_id', message['id'])
        .eq('user_id', userId)
        .maybeSingle();

    if (existing == null) {
      await Supabase.instance.client.from('message_reactions').insert({
        'message_id': message['id'],
        'user_id': userId,
        'emoji': emoji,
      });
    } else if (existing['emoji'] == emoji) {
      await Supabase.instance.client
          .from('message_reactions')
          .delete()
          .eq('message_id', message['id'])
          .eq('user_id', userId);
    } else {
      await Supabase.instance.client
          .from('message_reactions')
          .update({'emoji': emoji})
          .eq('message_id', message['id'])
          .eq('user_id', userId);
    }
  }

  Future<void> _toggleStar(Map<String, dynamic> message) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    final existing = await Supabase.instance.client
        .from('starred_messages')
        .select('message_id')
        .eq('message_id', message['id'])
        .eq('user_id', userId)
        .maybeSingle();

    if (existing == null) {
      await Supabase.instance.client.from('starred_messages').insert({
        'message_id': message['id'],
        'user_id': userId,
      });
    } else {
      await Supabase.instance.client
          .from('starred_messages')
          .delete()
          .eq('message_id', message['id'])
          .eq('user_id', userId);
    }
  }

  Future<void> _togglePin(Map<String, dynamic> message) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    final existing = await Supabase.instance.client
        .from('pinned_messages')
        .select('message_id')
        .eq('conversation_id', conversationId)
        .eq('message_id', message['id'])
        .maybeSingle();

    if (existing == null) {
      await Supabase.instance.client.from('pinned_messages').insert({
        'conversation_id': conversationId,
        'message_id': message['id'],
        'pinned_by': userId,
      });
    } else {
      await Supabase.instance.client
          .from('pinned_messages')
          .delete()
          .eq('conversation_id', conversationId)
          .eq('message_id', message['id']);
    }
  }

  Future<void> _markRead(Map<String, dynamic> message) async {
    await Supabase.instance.client.rpc(
      'mark_message_read',
      params: {'target_message': message['id']},
    );
  }

  Future<void> _showMessageMenu(Map<String, dynamic> message) async {
    final mine =
        message['sender_id'] == Supabase.instance.client.auth.currentUser?.id;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.reply),
              title: const Text('رد'),
              onTap: () {
                Navigator.pop(sheetContext);
                setState(() {
                  _editing = null;
                  _replyTo = message;
                  _controller.clear();
                });
              },
            ),
            if (mine)
              ListTile(
                leading: const Icon(Icons.edit),
                title: const Text('تعديل'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  setState(() {
                    _replyTo = null;
                    _editing = message;
                    _controller.text = message['body']?.toString() ?? '';
                    _controller.selection = TextSelection.fromPosition(
                      TextPosition(offset: _controller.text.length),
                    );
                  });
                },
              ),
            ListTile(
              leading: const Icon(Icons.push_pin_outlined),
              title: const Text('تثبيت / إلغاء التثبيت'),
              onTap: () async {
                Navigator.pop(sheetContext);
                await _togglePin(message);
              },
            ),
            ListTile(
              leading: const Icon(Icons.star_border),
              title: const Text('نجمة / إلغاء النجمة'),
              onTap: () async {
                Navigator.pop(sheetContext);
                await _toggleStar(message);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('حذف للطرفين'),
              onTap: () async {
                Navigator.pop(sheetContext);
                await _softDelete(message);
              },
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: ['❤️', '😂', '😮', '😢', '👍', '🔥'].map((emoji) {
                  return TextButton(
                    onPressed: () async {
                      Navigator.pop(sheetContext);
                      await _toggleReaction(message, emoji);
                    },
                    child: Text(emoji, style: const TextStyle(fontSize: 24)),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userId = Supabase.instance.client.auth.currentUser?.id;

    return Scaffold(
      appBar: AppBar(
        title: const Text('المحادثة الخاصة'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: _loadMessages,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_error != null)
            MaterialBanner(
              content: Text(_error!),
              actions: [
                TextButton(
                  onPressed: _loadMessages,
                  child: const Text('إعادة'),
                ),
              ],
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                ? const Center(child: Text('لا توجد رسائل بعد'))
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final message = _messages[index];
                      unawaited(_markRead(message));
                      final mine = message['sender_id'] == userId;
                      final body = message['body']?.toString() ?? '';
                      final replyId = message['reply_to']?.toString();
                      Map<String, dynamic>? replyMessage;
                      if (replyId != null) {
                        for (final candidate in _messages) {
                          if (candidate['id'] == replyId) {
                            replyMessage = candidate;
                            break;
                          }
                        }
                      }
                      final createdAt = DateTime.tryParse(
                        message['created_at']?.toString() ?? '',
                      );
                      final time = createdAt == null
                          ? ''
                          : TimeOfDay.fromDateTime(createdAt.toLocal())
                                .format(context);

                      return GestureDetector(
                        onTap: () => _showMessageMenu(message),
                        onLongPress: () => _showMessageMenu(message),
                        child: Align(
                          alignment: mine
                              ? AlignmentDirectional.centerEnd
                              : AlignmentDirectional.centerStart,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 620),
                            child: Card(
                              color: mine
                                  ? Theme.of(context)
                                        .colorScheme
                                        .primaryContainer
                                  : null,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  8,
                                  12,
                                  6,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (replyMessage != null)
                                      Container(
                                        margin: const EdgeInsets.only(
                                          bottom: 6,
                                        ),
                                        padding:
                                            const EdgeInsetsDirectional.fromSTEB(
                                              8,
                                              6,
                                              8,
                                              6,
                                            ),
                                        decoration: BoxDecoration(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .surfaceContainerHighest,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Text(
                                          replyMessage['body']?.toString() ??
                                              'رسالة',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    Text(body),
                                    const SizedBox(height: 4),
                                    Text(
                                      time,
                                      textAlign: TextAlign.end,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_replyTo != null || _editing != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _editing != null
                                ? 'تعديل الرسالة'
                                : 'رد على: ${_replyTo?['body'] ?? 'رسالة'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          tooltip: 'إلغاء',
                          onPressed: () => setState(() {
                            _replyTo = null;
                            _editing = null;
                            _controller.clear();
                          }),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: const InputDecoration(
                            hintText: 'اكتب رسالة...',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        tooltip: 'إرسال',
                        onPressed: _send,
                        icon: const Icon(Icons.send),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
