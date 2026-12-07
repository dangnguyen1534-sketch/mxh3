
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/gemini_service.dart';
import '../services/ai_chat_history_service.dart';

class ChatAIScreen extends StatefulWidget {
  const ChatAIScreen({super.key});

  @override
  State<ChatAIScreen> createState() => _ChatAIScreenState();
}

class _ChatAIScreenState extends State<ChatAIScreen> {
  static const Color primaryColor = Color(0xFF6558F5);

  final TextEditingController _messageController =
  TextEditingController();

  final ScrollController _scrollController =
  ScrollController();

  final AIChatHistoryService _historyService =
      AIChatHistoryService.instance;

  final GeminiService _geminiService =
      GeminiService.instance;

  String? _chatId;
  bool _isSending = false;
  bool _isCreatingChat = false;

  List<Map<String, dynamic>> _messagesCache = [];

  @override
  void initState() {
    super.initState();
    _createNewChat();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _createNewChat() async {
    if (_isCreatingChat) return;

    setState(() {
      _isCreatingChat = true;
      _chatId = null;
      _messagesCache = [];
    });

    try {
      final id = await _historyService.createChat();

      if (!mounted) return;

      setState(() {
        _chatId = id;
      });
    } catch (e) {
      if (mounted) {
        _showError('Không thể tạo cuộc trò chuyện: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isCreatingChat = false;
        });
      }
    }
  }

  Future<void> _sendMessage() async {
    final message = _messageController.text.trim();

    if (message.isEmpty || _isSending || _isCreatingChat) {
      return;
    }

    String? currentChatId = _chatId;

    if (currentChatId == null) {
      _showError('Đang khởi tạo cuộc trò chuyện. Vui lòng thử lại.');
      return;
    }

    // Lấy lịch sử trước khi thêm câu hỏi mới.
    final previousHistory = List<Map<String, dynamic>>.from(
      _messagesCache,
    );

    _messageController.clear();

    setState(() {
      _isSending = true;
    });

    _scrollToBottom();

    try {
      // Lưu câu hỏi của người dùng.
      await _historyService.addMessage(
        chatId: currentChatId,
        role: 'user',
        content: message,
      );

      // Gửi câu hỏi đến Gemini.
      final answer = await _geminiService.sendMessage(
        message: message,
        history: previousHistory,
      );

      if (!mounted || currentChatId != _chatId) return;

      // Lưu câu trả lời của AI.
      await _historyService.addMessage(
        chatId: currentChatId,
        role: 'assistant',
        content: answer,
      );

      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;

      _showError(
        'Không thể nhận câu trả lời từ AI.\n${e.toString()}',
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
        });
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;

      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _openChatHistory() async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).colorScheme;

        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(sheetContext).size.height * 0.65,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Lịch sử trò chuyện',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cuộc trò chuyện mới',
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _createNewChat();
                        },
                        icon: const Icon(
                          Icons.add_circle_outline_rounded,
                          color: primaryColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: StreamBuilder<
                      QuerySnapshot<Map<String, dynamic>>>(
                    stream: _historyService.streamChats(),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const Center(
                          child: Text('Không thể tải lịch sử.'),
                        );
                      }

                      if (!snapshot.hasData) {
                        return const Center(
                          child: CircularProgressIndicator(),
                        );
                      }

                      final chats = snapshot.data!.docs.toList();

                      chats.sort((a, b) {
                        final aTime =
                        a.data()['updatedAt'] as Timestamp?;
                        final bTime =
                        b.data()['updatedAt'] as Timestamp?;

                        return (bTime?.millisecondsSinceEpoch ?? 0)
                            .compareTo(
                          aTime?.millisecondsSinceEpoch ?? 0,
                        );
                      });

                      if (chats.isEmpty) {
                        return const Center(
                          child: Text('Chưa có cuộc trò chuyện nào.'),
                        );
                      }

                      return ListView.builder(
                        itemCount: chats.length,
                        itemBuilder: (context, index) {
                          final chat = chats[index];
                          final data = chat.data();

                          final title =
                              data['title'] ?? 'Cuộc trò chuyện mới';

                          final isSelected = chat.id == _chatId;

                          return ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xFFEEEAFE),
                              child: Icon(
                                Icons.smart_toy_outlined,
                                color: primaryColor,
                              ),
                            ),
                            title: Text(
                              title.toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                            selected: isSelected,
                            selectedTileColor:
                            primaryColor.withValues(alpha: 0.08),
                            onTap: () {
                              setState(() {
                                _chatId = chat.id;
                                _messagesCache = [];
                              });

                              Navigator.pop(sheetContext);
                            },
                            trailing: IconButton(
                              tooltip: 'Xóa cuộc trò chuyện',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: colors.error,
                              ),
                              onPressed: () async {
                                final confirmed = await showDialog<bool>(
                                  context: sheetContext,
                                  builder: (dialogContext) {
                                    return AlertDialog(
                                      title: const Text(
                                        'Xóa cuộc trò chuyện?',
                                      ),
                                      content: const Text(
                                        'Toàn bộ tin nhắn trong cuộc trò '
                                            'chuyện này sẽ bị xóa.',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(
                                                dialogContext,
                                                false,
                                              ),
                                          child: const Text('Hủy'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(
                                                dialogContext,
                                                true,
                                              ),
                                          child: const Text(
                                            'Xóa',
                                            style: TextStyle(
                                              color: Colors.red,
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                );

                                if (confirmed != true) return;

                                try {
                                  await _historyService.deleteChat(
                                    chat.id,
                                  );

                                  if (chat.id == _chatId) {
                                    await _createNewChat();
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    _showError('Không thể xóa: $e');
                                  }
                                }
                              },
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildWelcome() {
    final colors = Theme.of(context).colorScheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 82,
              height: 82,
              decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(26),
              ),
              child: const Icon(
                Icons.smart_toy_rounded,
                color: primaryColor,
                size: 45,
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'Xin chào! Tôi là ConnectAI',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Trợ lý AI luôn sẵn sàng hỗ trợ bạn học tập, '
                  'lập trình và giải đáp các câu hỏi.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: colors.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 25),
            _suggestion(
              'Giải thích cho tôi về trí tuệ nhân tạo',
              Icons.psychology_outlined,
            ),
            _suggestion(
              'Giúp tôi viết code Flutter',
              Icons.code_rounded,
            ),
            _suggestion(
              'Tóm tắt một bài đăng',
              Icons.article_outlined,
            ),
          ],
        ),
      ),
    );
  }

  Widget _suggestion(String text, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHighest
            .withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            _messageController.text = text;
            _sendMessage();
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(icon, color: primaryColor, size: 21),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 13,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMessage(
      Map<String, dynamic> message,
      ) {
    final colors = Theme.of(context).colorScheme;

    final isUser = message['role'] == 'user';
    final content = message['content']?.toString() ?? '';

    return Align(
      alignment:
      isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        margin: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 7,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 12,
        ),
        decoration: BoxDecoration(
          color: isUser
              ? primaryColor
              : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isUser ? 18 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 18),
          ),
        ),
        child: SelectableText(
          content,
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: isUser ? Colors.white : colors.onSurface,
          ),
        ),
      ),
    );
  }

  Widget _buildTypingIndicator() {
    final colors = Theme.of(context).colorScheme;

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 8,
        ),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: primaryColor,
          ),
        ),
      ),
    );
  }

  Widget _buildInput() {
    final colors = Theme.of(context).colorScheme;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(
            top: BorderSide(
              color: colors.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _messageController,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => _sendMessage(),
                decoration: InputDecoration(
                  hintText: 'Nhập câu hỏi cho ConnectAI...',
                  filled: true,
                  fillColor: colors.surfaceContainerHighest,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 17,
                    vertical: 13,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 9),
            SizedBox(
              height: 48,
              width: 48,
              child: IconButton.filled(
                onPressed: _isSending || _isCreatingChat
                    ? null
                    : _sendMessage,
                style: IconButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                  primaryColor.withValues(alpha: 0.4),
                ),
                icon: const Icon(Icons.send_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const CircleAvatar(
              radius: 17,
              backgroundColor: Color(0xFFEEEAFE),
              child: Icon(
                Icons.smart_toy_rounded,
                color: primaryColor,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ConnectAI',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'AI Assistant',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Lịch sử trò chuyện',
            onPressed: _openChatHistory,
            icon: const Icon(Icons.history_rounded),
          ),
          IconButton(
            tooltip: 'Cuộc trò chuyện mới',
            onPressed: _isCreatingChat ? null : _createNewChat,
            icon: const Icon(
              Icons.add_circle_outline_rounded,
              color: primaryColor,
            ),
          ),
          const SizedBox(width: 5),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _chatId == null
                ? const Center(
              child: CircularProgressIndicator(
                color: primaryColor,
              ),
            )
                : StreamBuilder<
                QuerySnapshot<Map<String, dynamic>>>(
              key: ValueKey(_chatId),
              stream: _historyService.streamMessages(_chatId!),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text(
                      'Không thể tải tin nhắn.',
                    ),
                  );
                }

                if (snapshot.connectionState ==
                    ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: primaryColor,
                    ),
                  );
                }

                final docs = snapshot.data?.docs ?? [];

                _messagesCache = docs
                    .map((doc) => doc.data())
                    .toList();

                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _scrollToBottom();
                });

                if (_messagesCache.isEmpty) {
                  return _buildWelcome();
                }

                return ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(
                    vertical: 15,
                  ),
                  itemCount: _messagesCache.length +
                      (_isSending ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (_isSending &&
                        index == _messagesCache.length) {
                      return _buildTypingIndicator();
                    }

                    return _buildMessage(
                      _messagesCache[index],
                    );
                  },
                );
              },
            ),
          ),
          if (_isCreatingChat)
            const LinearProgressIndicator(
              color: primaryColor,
              minHeight: 2,
            ),
          _buildInput(),
        ],
      ),
    );
  }
}
