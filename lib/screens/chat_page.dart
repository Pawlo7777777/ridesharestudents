import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:provider/provider.dart';
import '../utils/theme.dart';
import '../services/auth_service.dart';
import '../widgets/chat_conversation_page.dart';

class ChatPage extends StatefulWidget {
  final GlobalKey<ScaffoldState> scaffoldKey;
  const ChatPage({super.key, required this.scaffoldKey});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  List<Map<String, dynamic>> _conversations = [];
  bool _isLoading = true;
  String? _currentUserId;

  @override
  void initState() {
    super.initState();
    final authService = Provider.of<AuthService>(context, listen: false);
    _currentUserId = authService.getCurrentUserId();
    _listenToConversations();
  }

  void _listenToConversations() {
    if (_currentUserId == null) return;

    FirebaseDatabase.instance
        .ref()
        .child('chats')
        .orderByChild('lastMessageAt')
        .onValue
        .listen((event) {
      if (!mounted) return;
      final List<Map<String, dynamic>> convos = [];

      if (event.snapshot.value != null) {
        final data =
        Map<String, dynamic>.from(event.snapshot.value as Map);
        data.forEach((key, value) {
          if (value == null) return;
          final chat = Map<String, dynamic>.from(value as Map);
          chat['chatId'] = key;
          final participants = chat['participantIds'];
          if (participants != null && participants is Map) {
            if (participants.containsKey(_currentUserId)) {
              convos.add(chat);
            }
          }
        });

        convos.sort((a, b) =>
            (b['lastMessageAt'] ?? 0).compareTo(a['lastMessageAt'] ?? 0));
      }

      setState(() {
        _conversations = convos;
        _isLoading = false;
      });
    });
  }

  String _getOtherUserId(Map<String, dynamic> chat) {
    final participants =
    Map<String, dynamic>.from(chat['participantIds'] as Map);
    return participants.keys.firstWhere(
          (id) => id != _currentUserId,
      orElse: () => '',
    );
  }

  String _getOtherUserName(Map<String, dynamic> chat) {
    final otherId = _getOtherUserId(chat);
    if (otherId.isEmpty) return 'Unknown';
    final names = chat['participantNames'];
    if (names == null) return 'Unknown';
    return (names as Map)[otherId] ?? 'Unknown';
  }

  String? _getOtherUserPhoto(Map<String, dynamic> chat) {
    final otherId = _getOtherUserId(chat);
    if (otherId.isEmpty) return null;
    final photos = chat['participantPhotos'];
    if (photos == null) return null;
    final url = (photos as Map)[otherId];
    return (url != null && url.toString().isNotEmpty) ? url.toString() : null;
  }

  String _formatTime(dynamic timestamp) {
    if (timestamp == null) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp as int);
    final now = DateTime.now();
    if (dt.day == now.day &&
        dt.month == now.month &&
        dt.year == now.year) {
      final hour = dt.hour;
      final minute = dt.minute.toString().padLeft(2, '0');
      final period = hour >= 12 ? 'PM' : 'AM';
      final hour12 = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
      return '$hour12:$minute $period';
    }
    return '${dt.month}/${dt.day}';
  }

  Widget _buildAvatar(String? photoUrl, String name) {
    final hasPhoto = photoUrl != null && photoUrl.isNotEmpty;
    if (!hasPhoto) {
      return CircleAvatar(
        radius: 24,
        backgroundColor: AppColors.primary,
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : '?',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
      );
    }
    return CircleAvatar(
      radius: 24,
      backgroundColor: AppColors.primary,
      child: ClipOval(
        child: CachedNetworkImage(
          imageUrl: photoUrl,
          width: 48,
          height: 48,
          fit: BoxFit.cover,
          errorWidget: (_, __, ___) => Text(
            name.isNotEmpty ? name[0].toUpperCase() : '?',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Messages'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () => widget.scaffoldKey.currentState?.openDrawer(),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _conversations.isEmpty
          ? Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.chat_bubble_outline,
                size: 64, color: Colors.grey[300]),
            const SizedBox(height: 16),
            Text(
              'No conversations yet',
              style: TextStyle(
                  fontSize: 18, color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            Text(
              'Message a driver from a ride to get started',
              style: TextStyle(
                  fontSize: 14, color: Colors.grey[500]),
            ),
          ],
        ),
      )
          : ListView.separated(
        itemCount: _conversations.length,
        separatorBuilder: (_, __) =>
        const Divider(height: 1, indent: 72),
        itemBuilder: (context, index) {
          final chat = _conversations[index];
          final otherName = _getOtherUserName(chat);
          final otherId = _getOtherUserId(chat);
          final otherPhoto = _getOtherUserPhoto(chat);
          final lastMsg = chat['lastMessage'] ?? '';
          final lastTime = _formatTime(chat['lastMessageAt']);
          final rideFrom = chat['rideFrom'] ?? '';
          final rideTo = chat['rideTo'] ?? '';

          return ListTile(
            contentPadding: const EdgeInsets.symmetric(
                horizontal: 16, vertical: 8),
            leading: _buildAvatar(otherPhoto, otherName),
            title: Row(
              mainAxisAlignment:
              MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    otherName,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  lastTime,
                  style: TextStyle(
                      fontSize: 11, color: Colors.grey[500]),
                ),
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (rideFrom.isNotEmpty && rideTo.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(
                        top: 2, bottom: 2),
                    child: Row(
                      children: [
                        Icon(Icons.directions_car,
                            size: 12,
                            color: AppColors.primary),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '$rideFrom → $rideTo',
                            style: TextStyle(
                                fontSize: 11,
                                color: AppColors.primary),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                Text(
                  lastMsg,
                  style: TextStyle(
                      fontSize: 13, color: Colors.grey[600]),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ],
            ),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ChatConversationPage(
                    otherUserId: otherId,
                    otherUserName: otherName,
                    rideId: chat['rideId'],
                    from: rideFrom.isNotEmpty ? rideFrom : null,
                    to: rideTo.isNotEmpty ? rideTo : null,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}