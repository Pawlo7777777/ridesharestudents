import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:provider/provider.dart';
import '../utils/theme.dart';
import '../services/auth_service.dart';

class RideRequestsPage extends StatefulWidget {
  final GlobalKey<ScaffoldState>? scaffoldKey;

  const RideRequestsPage({super.key, this.scaffoldKey});

  @override
  State<RideRequestsPage> createState() => _RideRequestsPageState();
}

class _RideRequestsPageState extends State<RideRequestsPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Map<String, dynamic>> _pendingRequests = [];
  List<Map<String, dynamic>> _acceptedRequests = [];
  List<Map<String, dynamic>> _rejectedRequests = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _fetchRequests();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchRequests() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final userId = authService.getCurrentUserId();

    if (userId == null) return;

    setState(() => _isLoading = true);

    try {
      // Force fresh fetch by keeping cache off
      final DatabaseReference ref = FirebaseDatabase.instance
          .ref()
          .child('ride_requests');

      // Get all requests and filter manually — avoids index caching issues
      final snapshot = await ref
          .orderByChild('driverId')
          .equalTo(userId)
          .once();

      final List<Map<String, dynamic>> pending = [];
      final List<Map<String, dynamic>> accepted = [];
      final List<Map<String, dynamic>> rejected = [];

      if (snapshot.snapshot.value != null) {
        final raw = snapshot.snapshot.value;
        Map<String, dynamic> data;

        if (raw is Map) {
          data = Map<String, dynamic>.from(raw);
        } else {
          data = {};
        }

        data.forEach((key, value) {
          if (value == null) return;
          final request = Map<String, dynamic>.from(value as Map);
          request['key'] = key;
          final status = request['status'] ?? 'pending';
          if (status == 'pending') {
            pending.add(request);
          } else if (status == 'accepted') {
            accepted.add(request);
          } else if (status == 'rejected' || status == 'cancelled') {
            rejected.add(request);
          }
        });

        for (var list in [pending, accepted, rejected]) {
          list.sort((a, b) =>
              (b['requestedAt'] ?? 0).compareTo(a['requestedAt'] ?? 0));
        }
      }

      if (mounted) {
        setState(() {
          _pendingRequests = pending;
          _acceptedRequests = accepted;
          _rejectedRequests = rejected;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error fetching requests: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _updateRequestStatus(
      String requestKey,
      String newStatus,
      Map<String, dynamic> requestData,
      ) async {
    try {
      final String previousStatus = requestData['status'] ?? 'pending';
      final String rideId = requestData['rideId'] ?? '';
      final int seatsRequested = (requestData['seatsRequested'] ?? 1) as int;

      // 1. Update the request status first
      await FirebaseDatabase.instance
          .ref()
          .child('ride_requests/$requestKey')
          .update({'status': newStatus});

      // 2. Update seatsLeft directly (read → compute → write)
      if (rideId.isNotEmpty) {
        final seatsRef = FirebaseDatabase.instance
            .ref()
            .child('rides/$rideId/seatsLeft');
        final rideStatusRef = FirebaseDatabase.instance
            .ref()
            .child('rides/$rideId/status');

        // Accepted → decrement seats
        if (newStatus == 'accepted' && previousStatus != 'accepted') {
          // Read current value first
          final snap = await seatsRef.once();
          final int current = (snap.snapshot.value as num?)?.toInt() ?? 0;
          final int updated = (current - seatsRequested).clamp(0, 9999);

          // Write the new value
          await seatsRef.set(updated);

          // Auto-mark full if no seats remain
          if (updated == 0) {
            await rideStatusRef.set('full');
          }
        }

        // Rejected after being accepted → restore seats
        if (newStatus == 'rejected' && previousStatus == 'accepted') {
          final snap = await seatsRef.once();
          final int current = (snap.snapshot.value as num?)?.toInt() ?? 0;
          final int updated = current + seatsRequested;

          await seatsRef.set(updated);

          // Re-open ride if it was marked full
          final rideStatusSnap = await rideStatusRef.once();
          if (rideStatusSnap.snapshot.value == 'full') {
            await rideStatusRef.set('active');
          }
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              newStatus == 'accepted'
                  ? '✓ Request accepted — seats updated'
                  : '✗ Request rejected',
            ),
            backgroundColor:
            newStatus == 'accepted' ? Colors.green : Colors.orange,
          ),
        );
      }

      await _fetchRequests();
    } catch (e) {
      debugPrint('Error updating request: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error updating request: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
    await Future.delayed(const Duration(seconds: 3));
    await _fetchRequests();
  }

  String _formatTimestamp(dynamic timestamp) {
    if (timestamp == null) return 'Unknown';
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp as int);
    return '${dt.month}/${dt.day}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ride Requests'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        leading: widget.scaffoldKey != null
            ? IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () =>
              widget.scaffoldKey!.currentState?.openDrawer(),
        )
            : null,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _fetchRequests,
            tooltip: 'Refresh',
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: [
            Tab(text: 'Pending (${_pendingRequests.length})'),
            Tab(text: 'Accepted (${_acceptedRequests.length})'),
            Tab(text: 'Rejected (${_rejectedRequests.length})'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
        controller: _tabController,
        children: [
          _buildRequestList(_pendingRequests, showActions: true),
          _buildRequestList(_acceptedRequests, showActions: false),
          _buildRequestList(_rejectedRequests, showActions: false),
        ],
      ),
    );
  }

  Widget _buildRequestList(
      List<Map<String, dynamic>> requests, {
        required bool showActions,
      }) {
    if (requests.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox_outlined, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text('No requests here',
                style: TextStyle(fontSize: 16, color: Colors.grey[600])),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchRequests,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: requests.length,
        itemBuilder: (context, index) {
          final request = requests[index];
          return _buildRequestCard(request, showActions: showActions);
        },
      ),
    );
  }

  Widget _buildRequestCard(
      Map<String, dynamic> request, {
        required bool showActions,
      }) {
    final status = request['status'] ?? 'pending';
    final int seats = (request['seatsRequested'] ?? 1) as int;
    final dynamic price = request['price'];
    final double? totalPrice =
    price != null ? (price as num).toDouble() * seats : null;

    Color statusColor;
    IconData statusIcon;
    switch (status) {
      case 'accepted':
        statusColor = Colors.green;
        statusIcon = Icons.check_circle;
        break;
      case 'rejected':
      case 'cancelled':
        statusColor = Colors.red;
        statusIcon = Icons.cancel;
        break;
      default:
        statusColor = Colors.orange;
        statusIcon = Icons.schedule;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header: rider name + status ────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: AppColors.primary,
                      child: Text(
                        (request['riderName'] ?? '?')[0].toUpperCase(),
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          request['riderName'] ?? 'Unknown Rider',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        Text(
                          request['riderEmail'] ?? '',
                          style: TextStyle(
                              fontSize: 12, color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  ],
                ),
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: statusColor.withOpacity(0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusIcon, size: 14, color: statusColor),
                      const SizedBox(width: 4),
                      Text(
                        status[0].toUpperCase() + status.substring(1),
                        style: TextStyle(
                            color: statusColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 20),

            // ── Route ──────────────────────────────────────────────────
            Row(
              children: [
                Column(
                  children: [
                    const Icon(Icons.location_on, color: Colors.green, size: 18),
                    Container(height: 16, width: 1, color: Colors.grey[300]),
                    const Icon(Icons.flag, color: Colors.red, size: 18),
                  ],
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(request['from'] ?? 'Unknown',
                          style: const TextStyle(fontWeight: FontWeight.w500)),
                      const SizedBox(height: 12),
                      Text(request['to'] ?? 'Unknown',
                          style: const TextStyle(fontWeight: FontWeight.w500)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // ── Details ────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _detailChip(Icons.calendar_today, request['date'] ?? '--'),
                  _detailChip(Icons.access_time, request['time'] ?? '--'),
                  _detailChip(Icons.event_seat,
                      '$seats seat${seats > 1 ? 's' : ''}'),
                  _detailChip(
                    Icons.payments,
                    totalPrice != null
                        ? '₱${totalPrice.toStringAsFixed(2)}'
                        : '₱${request['price'] ?? 0}',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            Text(
              'Requested: ${_formatTimestamp(request['requestedAt'])}',
              style: TextStyle(fontSize: 11, color: Colors.grey[500]),
            ),

            // ── Action buttons ─────────────────────────────────────────
            if (showActions) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _showConfirmDialog(
                        request['key'],
                        'rejected',
                        request['riderName'] ?? 'this rider',
                        request,
                      ),
                      icon: const Icon(Icons.close, size: 18),
                      label: const Text('Reject'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _showConfirmDialog(
                        request['key'],
                        'accepted',
                        request['riderName'] ?? 'this rider',
                        request,
                      ),
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('Accept'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _detailChip(IconData icon, String label) {
    return Column(
      children: [
        Icon(icon, size: 16, color: AppColors.primary),
        const SizedBox(height: 2),
        Text(label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
      ],
    );
  }

  // ── Now passes full requestData so transaction has rideId + seats ─────────
  void _showConfirmDialog(
      String requestKey,
      String action,
      String riderName,
      Map<String, dynamic> requestData,
      ) {
    final isAccept = action == 'accepted';
    final int seats = (requestData['seatsRequested'] ?? 1) as int;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isAccept ? 'Accept Request' : 'Reject Request'),
        content: Text(
          isAccept
              ? 'Accept ride request from $riderName for $seats seat${seats > 1 ? 's' : ''}?'
              : 'Reject ride request from $riderName?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _updateRequestStatus(requestKey, action, requestData);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: isAccept ? Colors.green : Colors.red,
              foregroundColor: Colors.white,
            ),
            child: Text(isAccept ? 'Accept' : 'Reject'),
          ),
        ],
      ),
    );
  }
}