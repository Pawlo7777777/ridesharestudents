import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:provider/provider.dart';
import '../utils/theme.dart';
import '../services/auth_service.dart';

class ChatConversationPage extends StatefulWidget {
  final String otherUserId;
  final String otherUserName;
  final String? rideId;
  final String? from;
  final String? to;
  final String? date;
  final String? time;

  const ChatConversationPage({
    super.key,
    required this.otherUserId,
    required this.otherUserName,
    this.rideId,
    this.from,
    this.to,
    this.date,
    this.time,
  });

  @override
  State<ChatConversationPage> createState() => _ChatConversationPageState();
}

class _ChatConversationPageState extends State<ChatConversationPage> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  bool _isSending = false;
  String? _currentUserId;
  String? _currentUserPhotoUrl;
  String? _otherUserPhotoUrl;
  late String _chatId;

  @override
  void initState() {
    super.initState();
    final authService = Provider.of<AuthService>(context, listen: false);
    _currentUserId = authService.getCurrentUserId();
    _currentUserPhotoUrl = authService.userModel?.profilePictureUrl;

    final ids = [_currentUserId!, widget.otherUserId]..sort();
    _chatId = ids.join('_');
    if (widget.rideId != null) _chatId += '_${widget.rideId}';

    _fetchOtherUserPhoto();
    _listenToMessages();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchOtherUserPhoto() async {
    try {
      final snap = await FirebaseDatabase.instance
          .ref()
          .child('users/${widget.otherUserId}/profilePictureUrl')
          .once();
      if (snap.snapshot.value != null && mounted) {
        setState(() {
          _otherUserPhotoUrl = snap.snapshot.value as String;
        });
      }
    } catch (e) {
      debugPrint('Error fetching other user photo: $e');
    }
  }

  void _listenToMessages() {
    FirebaseDatabase.instance
        .ref()
        .child('chats/$_chatId/messages')
        .orderByChild('sentAt')
        .onValue
        .listen((event) {
      if (!mounted) return;
      final List<Map<String, dynamic>> msgs = [];
      if (event.snapshot.value != null) {
        final data = Map<String, dynamic>.from(event.snapshot.value as Map);
        data.forEach((key, value) {
          final msg = Map<String, dynamic>.from(value as Map);
          msg['key'] = key;
          msgs.add(msg);
        });
        msgs.sort((a, b) => (a['sentAt'] ?? 0).compareTo(b['sentAt'] ?? 0));
      }
      setState(() => _messages = msgs);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    });
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    _messageController.clear();

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final userName = authService.userModel?.fullName ?? 'Unknown';

      final msgRef = FirebaseDatabase.instance
          .ref()
          .child('chats/$_chatId/messages')
          .push();

      await msgRef.set({
        'id': msgRef.key,
        'senderId': _currentUserId,
        'senderName': userName,
        'text': text,
        'sentAt': ServerValue.timestamp,
      });

      await FirebaseDatabase.instance.ref().child('chats/$_chatId').update({
        'lastMessage': text,
        'lastMessageAt': ServerValue.timestamp,
        'participantIds': {
          _currentUserId!: true,
          widget.otherUserId: true,
        },
        'participantNames': {
          _currentUserId!: userName,
          widget.otherUserId: widget.otherUserName,
        },
        'participantPhotos': {
          _currentUserId!: _currentUserPhotoUrl ?? '',
          widget.otherUserId: _otherUserPhotoUrl ?? '',
        },
        'rideId': widget.rideId ?? '',
        'rideFrom': widget.from ?? '',
        'rideTo': widget.to ?? '',
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Failed to send: $e'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Widget _buildAvatar(String? photoUrl, String name, {double radius = 16}) {
    final hasPhoto = photoUrl != null && photoUrl.isNotEmpty;
    if (!hasPhoto) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: AppColors.primary,
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : '?',
          style: TextStyle(
            color: Colors.white,
            fontSize: radius * 0.75,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.primary,
      child: ClipOval(
        child: CachedNetworkImage(
          imageUrl: photoUrl,
          width: radius * 2,
          height: radius * 2,
          fit: BoxFit.cover,
          errorWidget: (_, __, ___) => Text(
            name.isNotEmpty ? name[0].toUpperCase() : '?',
            style: TextStyle(
              color: Colors.white,
              fontSize: radius * 0.75,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authService = Provider.of<AuthService>(context, listen: false);
    final myName = authService.userModel?.fullName ?? 'Me';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Row(
          children: [
            _buildAvatar(_otherUserPhotoUrl, widget.otherUserName, radius: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.otherUserName,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  if (widget.from != null && widget.to != null)
                    Text(
                      '${widget.from} → ${widget.to}',
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w400),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          if (widget.date != null || widget.time != null)
            Container(
              width: double.infinity,
              padding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: AppColors.primaryLight,
              child: Row(
                children: [
                  Icon(Icons.directions_car,
                      size: 16, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Ride on ${widget.date ?? ''} at ${widget.time ?? ''}',
                    style: TextStyle(
                        fontSize: 12,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),

          Expanded(
            child: _messages.isEmpty
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.chat_bubble_outline,
                      size: 64, color: Colors.grey[300]),
                  const SizedBox(height: 12),
                  Text('No messages yet. Say hi!',
                      style: TextStyle(color: Colors.grey[500])),
                ],
              ),
            )
                : ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final msg = _messages[index];
                final isMe = msg['senderId'] == _currentUserId;
                return _buildMessageBubble(
                  msg,
                  isMe,
                  isMe ? myName : widget.otherUserName,
                  isMe ? _currentUserPhotoUrl : _otherUserPhotoUrl,
                );
              },
            ),
          ),

          Container(
            padding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 4,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: SafeArea(
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      maxLines: null,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: 'Type a message...',
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide:
                          BorderSide(color: Colors.grey[300]!),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide:
                          BorderSide(color: Colors.grey[300]!),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide:
                          BorderSide(color: AppColors.primary),
                        ),
                        filled: true,
                        fillColor: Colors.grey[50],
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _sendMessage,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: _isSending
                          ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                              Colors.white),
                        ),
                      )
                          : const Icon(Icons.send,
                          color: Colors.white, size: 20),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(
      Map<String, dynamic> msg,
      bool isMe,
      String senderName,
      String? senderPhoto,
      ) {
    final sentAt = msg['sentAt'];
    String timeStr = '';
    if (sentAt != null) {
      final dt = DateTime.fromMillisecondsSinceEpoch(sentAt as int);
      final hour = dt.hour;
      final minute = dt.minute.toString().padLeft(2, '0');
      final period = hour >= 12 ? 'PM' : 'AM';
      final hour12 = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
      timeStr = '$hour12:$minute $period';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment:
        isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe) ...[
            _buildAvatar(senderPhoto, senderName, radius: 16),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment: isMe
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isMe ? AppColors.primary : Colors.grey[200],
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(16),
                      topRight: const Radius.circular(16),
                      bottomLeft: Radius.circular(isMe ? 16 : 4),
                      bottomRight: Radius.circular(isMe ? 4 : 16),
                    ),
                  ),
                  child: Text(
                    msg['text'] ?? '',
                    style: TextStyle(
                      color: isMe ? Colors.white : Colors.black87,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  timeStr,
                  style:
                  TextStyle(fontSize: 10, color: Colors.grey[500]),
                ),
              ],
            ),
          ),
          if (isMe) ...[
            const SizedBox(width: 8),
            _buildAvatar(senderPhoto, senderName, radius: 16),
          ],
        ],
      ),
    );
  }
}