import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../utils/theme.dart';
import '../services/auth_service.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Map<String, dynamic>> _notifications = [];
  List<Map<String, dynamic>> _pendingUpdates = [];
  bool _isLoading = true;
  bool _isInitialized = false;
  String? _currentUserId;
  DatabaseReference? _notificationsRef;
  StreamSubscription<DatabaseEvent>? _subscription;

  final Map<String, String> _statusMessages = {
    'pending': 'Your ride request is pending approval',
    'accepted': 'Your ride request has been accepted!',
    'rejected': 'Your ride request was rejected',
    'cancelled': 'Your ride request was cancelled',
  };

  final Map<String, IconData> _statusIcons = {
    'pending': Icons.schedule,
    'accepted': Icons.check_circle,
    'rejected': Icons.cancel,
    'cancelled': Icons.cancel_outlined,
  };

  final Map<String, Color> _statusColors = {
    'pending': Colors.orange,
    'accepted': Colors.green,
    'rejected': Colors.red,
    'cancelled': Colors.red,
  };

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _initializeNotifications();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _initializeNotifications() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    _currentUserId = authService.getCurrentUserId();

    if (_currentUserId == null) {
      setState(() {
        _isLoading = false;
        _isInitialized = true;
      });
      return;
    }

    await _fetchNotifications();
    _listenForUpdates();

    setState(() {
      _isInitialized = true;
    });
  }

  Future<void> _fetchNotifications() async {
    if (_currentUserId == null) return;

    setState(() => _isLoading = true);

    try {
      final snapshot = await FirebaseDatabase.instance
          .ref()
          .child('ride_requests')
          .orderByChild('riderId')
          .equalTo(_currentUserId)
          .once();

      final List<Map<String, dynamic>> notifications = [];
      final List<Map<String, dynamic>> pendingUpdates = [];

      if (snapshot.snapshot.value != null) {
        final data = Map<String, dynamic>.from(snapshot.snapshot.value as Map);
        data.forEach((key, value) {
          final request = Map<String, dynamic>.from(value as Map);
          request['key'] = key;

          final status = request['status'] ?? 'pending';

          if (status == 'pending') {
            pendingUpdates.add(request);
          } else {
            notifications.add(request);
          }
        });

        // Sort by requestedAt descending
        for (var list in [notifications, pendingUpdates]) {
          list.sort((a, b) =>
              (b['requestedAt'] ?? 0).compareTo(a['requestedAt'] ?? 0));
        }
      }

      setState(() {
        _notifications = notifications;
        _pendingUpdates = pendingUpdates;
        _isLoading = false;
      });
    } catch (e) {
      print('Error fetching notifications: $e');
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error fetching notifications: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _listenForUpdates() {
    if (_currentUserId == null) return;

    final query = FirebaseDatabase.instance
        .ref()
        .child('ride_requests')
        .orderByChild('riderId')
        .equalTo(_currentUserId);

    // Cancel any existing subscription
    _subscription?.cancel();

    // Listen for child changes
    _subscription = query.onChildChanged.listen((event) {
      if (!mounted) return;

      try {
        final request = Map<String, dynamic>.from(event.snapshot.value as Map);
        request['key'] = event.snapshot.key;
        final status = request['status'] ?? 'pending';
        final oldStatus = _getExistingStatus(event.snapshot.key);

        // Only show toast for status changes
        if (oldStatus != null && oldStatus != status && status != 'pending') {
          _showStatusChangeToast(status, request);
        }

        _refreshNotifications();
      } catch (e) {
        print('Error processing update: $e');
      }
    });
  }

  String? _getExistingStatus(String? key) {
    for (var notification in _notifications) {
      if (notification['key'] == key) {
        return notification['status'];
      }
    }
    for (var pending in _pendingUpdates) {
      if (pending['key'] == key) {
        return pending['status'];
      }
    }
    return null;
  }

  void _showStatusChangeToast(String newStatus, Map<String, dynamic> request) {
    String message = '';
    switch (newStatus) {
      case 'accepted':
        message = '🎉 Your ride request has been accepted! The driver will contact you soon.';
        break;
      case 'rejected':
        message = '❌ Your ride request was rejected. You can try requesting another ride.';
        break;
      case 'cancelled':
        message = '⚠️ Your ride request was cancelled.';
        break;
      default:
        return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: _statusColors[newStatus],
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'View',
          textColor: Colors.white,
          onPressed: () {
            _tabController.animateTo(0);
          },
        ),
      ),
    );
  }

  Future<void> _refreshNotifications() async {
    await _fetchNotifications();
  }

  String _formatTimestamp(dynamic timestamp) {
    if (timestamp == null) return 'Unknown time';
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp as int);
    final now = DateTime.now();
    final difference = now.difference(dt);

    if (difference.inDays > 7) {
      return '${dt.month}/${dt.day}/${dt.year}';
    } else if (difference.inDays > 0) {
      return '${difference.inDays}d ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}h ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}m ago';
    } else {
      return 'Just now';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Notifications'),
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_currentUserId == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Notifications'),
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.notifications_off, size: 64, color: Colors.grey[400]),
              const SizedBox(height: 16),
              Text(
                'Please login to view notifications',
                style: TextStyle(fontSize: 16, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _refreshNotifications,
            tooltip: 'Refresh',
          ),
          if (_notifications.isNotEmpty || _pendingUpdates.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.filter_list),
              onPressed: _showFilterOptions,
              tooltip: 'Filter',
            ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: [
            Tab(
              text: 'Updates (${_notifications.length})',
            ),
            Tab(
              text: 'Pending (${_pendingUpdates.length})',
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
        controller: _tabController,
        children: [
          _buildNotificationList(_notifications),
          _buildPendingList(_pendingUpdates),
        ],
      ),
    );
  }

  void _showFilterOptions() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Filter Notifications',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.all_inclusive),
              title: const Text('All'),
              onTap: () {
                Navigator.pop(ctx);
                _refreshNotifications();
              },
            ),
            ListTile(
              leading: Icon(Icons.check_circle, color: Colors.green),
              title: const Text('Accepted'),
              onTap: () {
                Navigator.pop(ctx);
                _filterByStatus('accepted');
              },
            ),
            ListTile(
              leading: Icon(Icons.cancel, color: Colors.red),
              title: const Text('Rejected / Cancelled'),
              onTap: () {
                Navigator.pop(ctx);
                _filterByStatus('rejected,cancelled');
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _filterByStatus(String statuses) {
    final statusList = statuses.split(',');
    final filtered = _notifications
        .where((n) => statusList.contains(n['status']))
        .toList();
    setState(() {
      _notifications = filtered;
      // Show unfilter option
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Filtered: ${statuses.replaceAll(',', ' / ')}'),
          duration: const Duration(seconds: 2),
          action: SnackBarAction(
            label: 'Reset',
            onPressed: _refreshNotifications,
          ),
        ),
      );
    });
  }

  Widget _buildNotificationList(List<Map<String, dynamic>> notifications) {
    if (notifications.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.notifications_none, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              'No notifications yet',
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            Text(
              'When your ride requests get updated,\nthey will appear here',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: Colors.grey[500]),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _refreshNotifications,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: notifications.length,
        itemBuilder: (context, index) {
          final notification = notifications[index];
          return _buildNotificationCard(notification);
        },
      ),
    );
  }

  Widget _buildPendingList(List<Map<String, dynamic>> pendingUpdates) {
    if (pendingUpdates.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.hourglass_empty, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              'No pending requests',
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            Text(
              'Your active ride requests waiting for\ndriver response will appear here',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: Colors.grey[500]),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _refreshNotifications,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: pendingUpdates.length,
        itemBuilder: (context, index) {
          final request = pendingUpdates[index];
          return _buildPendingCard(request);
        },
      ),
    );
  }

  Widget _buildNotificationCard(Map<String, dynamic> notification) {
    final status = notification['status'] ?? 'pending';
    final statusMessage = _statusMessages[status] ?? 'Status updated';
    final icon = _statusIcons[status] ?? Icons.notifications;
    final color = _statusColors[status] ?? Colors.grey;
    final isRead = notification['isRead'] ?? false;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: () => _showRequestDetails(notification),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            notification['from'] ?? 'Ride Request',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (!isRead)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Colors.blue,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      statusMessage,
                      style: TextStyle(
                        fontSize: 13,
                        color: isRead ? Colors.grey[600] : Colors.grey[800],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.arrow_forward, size: 12, color: Colors.grey[500]),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            'To: ${notification['to'] ?? 'Unknown'}',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey[500],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _formatTimestamp(notification['requestedAt']),
                      style: TextStyle(fontSize: 11, color: Colors.grey[400]),
                    ),
                  ],
                ),
              ),
              if (status == 'accepted')
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Accepted',
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.green[700],
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPendingCard(Map<String, dynamic> request) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.orange.withOpacity(0.3), width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.hourglass_top, color: Colors.orange, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'From: ${request['from'] ?? 'Unknown'}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.orange.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Pending',
                              style: TextStyle(
                                fontSize: 10,
                                color: Colors.orange[700],
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Driver info if available
                if (request['driverName'] != null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Driver:',
                        style: TextStyle(fontSize: 10, color: Colors.grey[500]),
                      ),
                      Text(
                        request['driverName'],
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildDetailRow(
                    Icons.location_on,
                    'To: ${request['to'] ?? 'Unknown'}',
                    Colors.red,
                  ),
                ),
                const SizedBox(width: 8),
                _buildDetailRow(
                  Icons.event_seat,
                  '${request['seatsRequested'] ?? 1} seat(s)',
                  Colors.blue,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _buildDetailRow(
                  Icons.calendar_today,
                  request['date'] ?? '--',
                  Colors.grey,
                ),
                const SizedBox(width: 12),
                _buildDetailRow(
                  Icons.access_time,
                  request['time'] ?? '--',
                  Colors.grey,
                ),
                const SizedBox(width: 12),
                _buildDetailRow(
                  Icons.payments,
                  '₱${request['price'] ?? 0}',
                  Colors.green,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Requested: ${_formatTimestamp(request['requestedAt'])}',
              style: TextStyle(fontSize: 11, color: Colors.grey[500]),
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Waiting for driver response...',
                  style: TextStyle(fontSize: 12, color: Colors.orange[700]),
                ),
                TextButton.icon(
                  onPressed: () => _cancelRequest(request),
                  icon: const Icon(Icons.cancel_outlined, size: 16),
                  label: const Text('Cancel Request'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.red,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String text, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: const TextStyle(fontSize: 12),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Future<void> _cancelRequest(Map<String, dynamic> request) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Ride Request'),
        content: Text(
          'Are you sure you want to cancel your ride request from ${request['from'] ?? 'unknown location'} to ${request['to'] ?? 'unknown destination'}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No, Keep It'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Yes, Cancel'),
          ),
        ],
      ),
    );

    if (confirmed == true && request['key'] != null) {
      try {
        await FirebaseDatabase.instance
            .ref()
            .child('ride_requests')
            .child(request['key'])
            .update({'status': 'cancelled'});

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Request cancelled successfully'),
              backgroundColor: Colors.orange,
            ),
          );
          await _refreshNotifications();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error cancelling request: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  void _showRequestDetails(Map<String, dynamic> request) {
    final status = request['status'] ?? 'pending';
    final statusColor = _statusColors[status] ?? Colors.grey;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        expand: false,
        builder: (_, scrollController) => Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Icon(_statusIcons[status], color: statusColor, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          status.toUpperCase(),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: statusColor,
                          ),
                        ),
                        Text(
                          _statusMessages[status] ?? 'Status updated',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              _buildDetailSection('Trip Details', [
                _buildDetailItem('From', request['from'] ?? 'Unknown'),
                _buildDetailItem('To', request['to'] ?? 'Unknown'),
                _buildDetailItem('Date', request['date'] ?? '--'),
                _buildDetailItem('Time', request['time'] ?? '--'),
                _buildDetailItem('Seats', '${request['seatsRequested'] ?? 1}'),
                _buildDetailItem('Price', '₱${request['price'] ?? 0}'),
              ]),
              const SizedBox(height: 16),
              if (request['driverName'] != null)
                _buildDetailSection('Driver Information', [
                  _buildDetailItem('Driver Name', request['driverName']),
                  _buildDetailItem('Driver Email', request['driverEmail'] ?? ''),
                ]),
              const SizedBox(height: 16),
              _buildDetailSection('Request Information', [
                _buildDetailItem(
                  'Requested At',
                  _formatTimestamp(request['requestedAt']),
                ),
                if (request['updatedAt'] != null)
                  _buildDetailItem(
                    'Last Updated',
                    _formatTimestamp(request['updatedAt']),
                  ),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailSection(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: Colors.grey,
          ),
        ),
        const SizedBox(height: 8),
        ...children,
      ],
    );
  }

  Widget _buildDetailItem(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: Colors.grey[600]),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}