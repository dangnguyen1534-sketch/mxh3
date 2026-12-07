
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/chat_service.dart';
import '../services/friend_service.dart';

class ConversationScreen extends StatefulWidget {
  final String conversationId;
  final String otherUid;
  final String displayName;
  final String? photoUrl;

  const ConversationScreen({
    super.key,
    required this.conversationId,
    required this.otherUid,
    required this.displayName,
    this.photoUrl,
  });

  @override
  State<ConversationScreen> createState() =>
      _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  static const Color primaryColor = Color(0xFF6558F5);

  final ChatService _chatService = ChatService.instance;
  final FriendService _friendService = FriendService.instance;

  final TextEditingController _messageController =
  TextEditingController();

  final ScrollController _scrollController = ScrollController();

  ChatMessage? _replyTo;

  bool _isSending = false;
  bool _showEmojiPicker = false;

  String get _currentUid =>
      FirebaseAuth.instance.currentUser!.uid;

  // ==========================================
  // DANH SÁCH EMOJI
  // ==========================================

  final List<String> _emojis = [
    '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🤣',
    '😊', '😇', '🙂', '🙃', '😉', '😍', '🥰', '😘',
    '😋', '😎', '🤩', '🥳', '😭', '🥺', '😢', '😡',
    '🤔', '🤗', '🤭', '🫣', '😴', '🤤', '😱', '😳',
    '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍',
    '💖', '💗', '💓', '💕', '💞', '💘', '💝', '💔',
    '👍', '👎', '👏', '🙌', '🙏', '👌', '✌️', '🤝',
    '👋', '💪', '🔥', '✨', '🎉', '💯', '🌹', '🥰',
    '🐱', '🐶', '🐼', '🦊', '🐻', '🐸', '🐰', '🐣',
    '🌸', '🌻', '🌈', '⭐', '🌙', '☀️', '🍀', '🌷',
  ];

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ==========================================
  // MỞ / ĐÓNG BẢNG EMOJI
  // ==========================================

  void _toggleEmojiPicker() {
    FocusScope.of(context).unfocus();

    setState(() {
      _showEmojiPicker = !_showEmojiPicker;
    });
  }

  // ==========================================
  // CHÈN EMOJI VÀO Ô NHẬP TIN NHẮN
  // ==========================================

  void _insertEmoji(String emoji) {
    final controller = _messageController;
    final text = controller.text;
    final selection = controller.selection;

    final start = selection.isValid
        ? selection.start.clamp(0, text.length)
        : text.length;

    final end = selection.isValid
        ? selection.end.clamp(0, text.length)
        : text.length;

    final newText = text.replaceRange(
      start,
      end,
      emoji,
    );

    controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: start + emoji.length,
      ),
    );
  }

  // ==========================================
  // GIAO DIỆN BẢNG EMOJI
  // ==========================================

  Widget _buildEmojiPicker() {
    return Container(
      height: 220,
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        border: Border(
          top: BorderSide(
            color: Theme.of(context).dividerColor,
          ),
        ),
      ),
      child: GridView.builder(
        itemCount: _emojis.length,
        gridDelegate:
        const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 8,
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
        ),
        itemBuilder: (context, index) {
          final emoji = _emojis[index];

          return InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              _insertEmoji(emoji);
            },
            child: Center(
              child: Text(
                emoji,
                style: const TextStyle(fontSize: 25),
              ),
            ),
          );
        },
      ),
    );
  }

  // ==========================================
  // GỬI TIN NHẮN
  // ==========================================

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();

    if (text.isEmpty || _isSending) return;

    setState(() {
      _isSending = true;
    });

    final reply = _replyTo;

    try {
      final isFriend =
      await _friendService.areFriends(widget.otherUid);

      if (!isFriend) {
        throw Exception(
          'Hai bạn không còn là bạn bè. Không thể gửi tin nhắn.',
        );
      }

      await _chatService.sendMessage(
        otherUid: widget.otherUid,
        text: text,
        replyTo: reply,
      );

      if (!mounted) return;

      _messageController.clear();

      setState(() {
        _replyTo = null;
        _showEmojiPicker = false;
      });

      FocusScope.of(context).unfocus();

      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
        });
      }
    }
  }

  // ==========================================
  // THÔNG BÁO
  // ==========================================

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ==========================================
  // TRẢ LỜI TIN NHẮN
  // ==========================================

  void _setReply(ChatMessage message) {
    if (message.isRecalled) return;

    setState(() {
      _replyTo = message;
      _showEmojiPicker = false;
    });

    FocusScope.of(context).unfocus();
  }

  // ==========================================
  // CUỘN XUỐNG CUỐI DANH SÁCH
  // ==========================================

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

  // ==========================================
  // CUỘN ĐẾN TIN NHẮN ĐƯỢC TRẢ LỜI
  // ==========================================

  void _scrollToMessage(
      List<ChatMessage> messages,
      String messageId,
      ) {
    final index = messages.indexWhere(
          (message) => message.id == messageId,
    );

    if (index < 0 || !_scrollController.hasClients) return;

    final double targetOffset = (index * 105.0)
        .clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    )
        .toDouble();

    _scrollController.animateTo(
      targetOffset,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
  }

  // ==========================================
  // ĐỊNH DẠNG THỜI GIAN
  // ==========================================

  String _formatTime(Timestamp? timestamp) {
    if (timestamp == null) return '';

    final date = timestamp.toDate();

    return '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  // ==========================================
  // MENU KHI NHẤN GIỮ TIN NHẮN
  // ==========================================

  void _showMessageActions(
      ChatMessage message,
      bool isMine,
      ) {
    if (message.isRecalled) return;

    final isLiked = message.likedBy.contains(_currentUid);

    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(22),
        ),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),

                const SizedBox(height: 12),

                // TRẢ LỜI
                ListTile(
                  leading: const Icon(
                    Icons.reply_rounded,
                    color: primaryColor,
                  ),
                  title: const Text('Trả lời'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _setReply(message);
                  },
                ),

                // THÍCH
                ListTile(
                  leading: Icon(
                    isLiked
                        ? Icons.favorite
                        : Icons.favorite_border,
                    color: Colors.redAccent,
                  ),
                  title: Text(
                    isLiked ? 'Bỏ thích' : 'Thích',
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _toggleLike(message);
                  },
                ),

                // THU HỒI
                ListTile(
                  enabled: isMine,
                  leading: Icon(
                    Icons.undo_rounded,
                    color: isMine
                        ? Colors.orange
                        : Colors.grey,
                  ),
                  title: const Text('Thu hồi'),
                  subtitle: isMine
                      ? null
                      : const Text(
                    'Bạn chỉ có thể thu hồi tin nhắn của mình.',
                  ),
                  onTap: isMine
                      ? () {
                    Navigator.pop(sheetContext);
                    _confirmRecall(message);
                  }
                      : null,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==========================================
  // THÍCH / BỎ THÍCH TIN NHẮN
  // ==========================================

  Future<void> _toggleLike(ChatMessage message) async {
    try {
      await _chatService.toggleLikeMessage(
        conversationId: widget.conversationId,
        messageId: message.id,
      );
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  // ==========================================
  // XÁC NHẬN THU HỒI
  // ==========================================

  Future<void> _confirmRecall(ChatMessage message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Thu hồi tin nhắn?'),
          content: const Text(
            'Bạn có chắc chắn muốn thu hồi tin nhắn này không?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Hủy'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text(
                'Thu hồi',
                style: TextStyle(color: Colors.redAccent),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      await _chatService.recallMessage(
        conversationId: widget.conversationId,
        messageId: message.id,
      );

      if (!mounted) return;

      _showMessage('Đã thu hồi tin nhắn.');
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  // ==========================================
  // GIAO DIỆN CHÍNH
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            _buildAvatar(radius: 19),

            const SizedBox(width: 10),

            Expanded(
              child: Text(
                widget.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),

      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<ChatMessage>>(
              stream: _chatService.streamMessages(
                widget.conversationId,
              ),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text('Không thể tải tin nhắn.'),
                  );
                }

                if (snapshot.connectionState ==
                    ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: primaryColor,
                    ),
                  );
                }

                final messages = snapshot.data ?? [];

                if (messages.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildAvatar(radius: 35),

                          const SizedBox(height: 14),

                          Text(
                            widget.displayName,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),

                          const SizedBox(height: 8),

                          Text(
                            'Hãy gửi lời chào đầu tiên!',
                            style: TextStyle(
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.6),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    _scrollToBottom();
                  }
                });

                return ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 18,
                  ),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index];

                    final isMine =
                        message.senderUid == _currentUid;

                    return _MessageBubble(
                      message: message,
                      isMine: isMine,
                      time: _formatTime(message.createdAt),
                      onLongPress: () {
                        _showMessageActions(message, isMine);
                      },
                      onQuoteTap:
                      message.replyToMessageId == null
                          ? null
                          : () {
                        _scrollToMessage(
                          messages,
                          message.replyToMessageId!,
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),

          _buildComposer(),
        ],
      ),
    );
  }

  // ==========================================
  // KHUNG NHẬP TIN NHẮN + EMOJI
  // ==========================================

  Widget _buildComposer() {
    return StreamBuilder<bool>(
      stream: _friendService.friendshipStatus(widget.otherUid),
      builder: (context, snapshot) {
        final isFriend = snapshot.data == true;

        return SafeArea(
          top: false,
          child: Container(
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              border: Border(
                top: BorderSide(
                  color: Theme.of(context)
                      .dividerColor
                      .withValues(alpha: 0.4),
                ),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // BẢNG EMOJI
                if (_showEmojiPicker && isFriend)
                  _buildEmojiPicker(),

                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    12,
                    10,
                    12,
                    12,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // KHUNG TRẢ LỜI
                      if (_replyTo != null)
                        _buildReplyPreview(),

                      if (!isFriend)
                        const Padding(
                          padding: EdgeInsets.all(12),
                          child: Text(
                            'Hai bạn không còn là bạn bè. '
                                'Bạn chỉ có thể xem tin nhắn cũ.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.redAccent,
                              fontSize: 13,
                            ),
                          ),
                        )
                      else
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            // ICON EMOJI
                            IconButton(
                              tooltip: 'Emoji',
                              onPressed: _isSending
                                  ? null
                                  : _toggleEmojiPicker,
                              icon: Icon(
                                _showEmojiPicker
                                    ? Icons.keyboard_rounded
                                    : Icons.emoji_emotions_outlined,
                                color: primaryColor,
                                size: 27,
                              ),
                            ),

                            const SizedBox(width: 3),

                            // Ô NHẬP TIN NHẮN
                            Expanded(
                              child: TextField(
                                controller: _messageController,
                                minLines: 1,
                                maxLines: 5,
                                maxLength: 2000,
                                enabled: !_isSending,
                                onTap: () {
                                  if (_showEmojiPicker) {
                                    setState(() {
                                      _showEmojiPicker = false;
                                    });
                                  }
                                },
                                decoration: InputDecoration(
                                  hintText: 'Nhập tin nhắn...',
                                  counterText: '',
                                  filled: true,
                                  fillColor: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest
                                      .withValues(alpha: 0.45),
                                  contentPadding:
                                  const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 12,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius:
                                    BorderRadius.circular(25),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                                onSubmitted: (_) => _sendMessage(),
                              ),
                            ),

                            const SizedBox(width: 8),

                            // NÚT GỬI
                            Material(
                              color: primaryColor,
                              shape: const CircleBorder(),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: _isSending
                                    ? null
                                    : _sendMessage,
                                child: SizedBox(
                                  width: 46,
                                  height: 46,
                                  child: Center(
                                    child: _isSending
                                        ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child:
                                      CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                        : const Icon(
                                      Icons.send_rounded,
                                      color: Colors.white,
                                      size: 21,
                                    ),
                                  ),
                                ),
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
    );
  }

  // ==========================================
  // KHUNG XEM TIN NHẮN ĐƯỢC TRẢ LỜI
  // ==========================================

  Widget _buildReplyPreview() {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: primaryColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: const Border(
          left: BorderSide(
            color: primaryColor,
            width: 3,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Đang trả lời tin nhắn',
                  style: TextStyle(
                    color: primaryColor,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  _replyTo!.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),

          IconButton(
            onPressed: () {
              setState(() {
                _replyTo = null;
              });
            },
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // AVATAR
  // ==========================================

  Widget _buildAvatar({double radius = 20}) {
    final hasPhoto = widget.photoUrl != null &&
        widget.photoUrl!.trim().isNotEmpty;

    return CircleAvatar(
      radius: radius,
      backgroundColor: primaryColor.withValues(alpha: 0.12),
      backgroundImage: hasPhoto
          ? NetworkImage(widget.photoUrl!)
          : null,
      child: hasPhoto
          ? null
          : Text(
        widget.displayName.isNotEmpty
            ? widget.displayName[0].toUpperCase()
            : '?',
        style: TextStyle(
          color: primaryColor,
          fontWeight: FontWeight.bold,
          fontSize: radius,
        ),
      ),
    );
  }
}

// ==========================================
// BONG BÓNG TIN NHẮN
// ==========================================

class _MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final bool isMine;
  final String time;
  final VoidCallback onLongPress;
  final VoidCallback? onQuoteTap;

  const _MessageBubble({
    required this.message,
    required this.isMine,
    required this.time,
    required this.onLongPress,
    required this.onQuoteTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final recalled = message.isRecalled;

    final bubbleColor = isMine
        ? const Color(0xFF6558F5)
        : theme.colorScheme.surfaceContainerHighest;

    final textColor = isMine
        ? Colors.white
        : theme.colorScheme.onSurface;

    final isLiked = message.likedBy.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Align(
        alignment: isMine
            ? Alignment.centerRight
            : Alignment.centerLeft,
        child: GestureDetector(
          onLongPress: recalled ? null : onLongPress,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth:
              MediaQuery.of(context).size.width * 0.78,
            ),
            child: Column(
              crossAxisAlignment: isMine
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: recalled
                        ? theme.colorScheme.surfaceContainerHighest
                        : bubbleColor,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(17),
                      topRight: const Radius.circular(17),
                      bottomLeft:
                      Radius.circular(isMine ? 17 : 4),
                      bottomRight:
                      Radius.circular(isMine ? 4 : 17),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // NỘI DUNG TIN NHẮN ĐƯỢC TRẢ LỜI
                      if (!recalled &&
                          message.replyToMessageId != null)
                        GestureDetector(
                          onTap: onQuoteTap,
                          child: Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(
                              bottom: 8,
                            ),
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isMine
                                  ? Colors.white.withValues(
                                alpha: 0.15,
                              )
                                  : theme.colorScheme.onSurface
                                  .withValues(alpha: 0.07),
                              borderRadius:
                              BorderRadius.circular(9),
                              border: Border(
                                left: BorderSide(
                                  color: isMine
                                      ? Colors.white
                                      : const Color(0xFF6558F5),
                                  width: 3,
                                ),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment:
                              CrossAxisAlignment.start,
                              children: [
                                Text(
                                  message.replyToSenderUid ==
                                      message.senderUid
                                      ? 'Tin nhắn của bạn'
                                      : 'Tin nhắn được trả lời',
                                  style: TextStyle(
                                    color: textColor.withValues(
                                      alpha: 0.8,
                                    ),
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),

                                const SizedBox(height: 3),

                                Text(
                                  message.replyToText ?? '',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: textColor.withValues(
                                      alpha: 0.85,
                                    ),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                      // NỘI DUNG CHÍNH
                      Text(
                        recalled
                            ? 'Tin nhắn đã được thu hồi'
                            : message.text,
                        style: TextStyle(
                          color: recalled
                              ? theme.colorScheme.onSurface
                              .withValues(alpha: 0.5)
                              : textColor,
                          fontSize: 15,
                          height: 1.35,
                          fontStyle: recalled
                              ? FontStyle.italic
                              : FontStyle.normal,
                        ),
                      ),

                      const SizedBox(height: 5),

                      // THỜI GIAN
                      Align(
                        alignment: Alignment.bottomRight,
                        child: Text(
                          time,
                          style: TextStyle(
                            color: recalled
                                ? theme.colorScheme.onSurface
                                .withValues(alpha: 0.4)
                                : textColor.withValues(
                              alpha: 0.65,
                            ),
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // BIỂU TƯỢNG THÍCH
                if (isLiked && !recalled)
                  Padding(
                    padding: const EdgeInsets.only(
                      top: 3,
                      left: 5,
                      right: 5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.favorite,
                          color: Colors.redAccent,
                          size: 15,
                        ),

                        if (message.likedBy.length > 1) ...[
                          const SizedBox(width: 3),

                          Text(
                            '${message.likedBy.length}',
                            style: TextStyle(
                              fontSize: 11,
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.6),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
