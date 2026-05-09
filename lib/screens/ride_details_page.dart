import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:provider/provider.dart';
import '../utils/theme.dart';
import '../widgets/chat_conversation_page.dart';
import '../services/auth_service.dart';

class RideDetailsPage extends StatefulWidget {
  final String? rideId;
  final Map<String, dynamic>? rideData;

  const RideDetailsPage({super.key, this.rideId, this.rideData});

  @override
  State<RideDetailsPage> createState() => _RideDetailsPageState();
}

class _RideDetailsPageState extends State<RideDetailsPage> {
  Map<String, dynamic>? _rideData;
  bool _isLoading = false;
  bool _isRequesting = false;
  int _seatsRequested = 1;
  int _liveSeatsLeft = 0;

  @override
  void initState() {
    super.initState();
    if (widget.rideData != null) {
      _rideData = widget.rideData;
      _liveSeatsLeft = (widget.rideData!['seatsLeft'] ?? 0) as int;
    } else if (widget.rideId != null) {
      _loadRideDetails();
    }
  }

  Future<void> _loadRideDetails() async {
    setState(() => _isLoading = true);

    try {
      final DatabaseReference rideRef = FirebaseDatabase.instance
          .ref()
          .child('rides')
          .child(widget.rideId!);

      DatabaseEvent event = await rideRef.once();

      if (event.snapshot.value != null) {
        final data = Map<String, dynamic>.from(event.snapshot.value as Map);
        setState(() {
          _rideData = data;
          _liveSeatsLeft = (data['seatsLeft'] ?? 0) as int;
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('Ride not found'),
                backgroundColor: Colors.red),
          );
          Navigator.pop(context);
        }
      }
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error loading ride details: $e'),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _requestToJoin() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final userId = authService.getCurrentUserId();
    final userModel = authService.userModel;

    if (userId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Please login to request a ride'),
            backgroundColor: Colors.red),
      );
      return;
    }

    if (_rideData!['driverId'] == userId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('You cannot request your own ride'),
            backgroundColor: Colors.orange),
      );
      return;
    }

    if (_seatsRequested > _liveSeatsLeft) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Only $_liveSeatsLeft seat${_liveSeatsLeft > 1 ? 's' : ''} available'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isRequesting = true);

    try {
      final DatabaseReference requestsRef =
      FirebaseDatabase.instance.ref().child('ride_requests');
      final newRequestRef = requestsRef.push();

      final requestData = {
        'id': newRequestRef.key,
        'rideId': widget.rideId,
        'riderId': userId,
        'riderName': userModel?.fullName ?? 'Unknown',
        'riderEmail': userModel?.email ?? '',
        'driverId': _rideData!['driverId'],
        'status': 'pending',
        'requestedAt': ServerValue.timestamp,
        'seatsRequested': _seatsRequested,
        'from': _rideData!['from'],
        'to': _rideData!['to'],
        'date': _rideData!['date'],
        'time': _rideData!['time'],
        'price': _rideData!['price'],
      };

      await newRequestRef.set(requestData);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Request sent for $_seatsRequested seat${_seatsRequested > 1 ? 's' : ''}!'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error sending request: $e'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isRequesting = false);
    }
  }

  Widget _buildDriverAvatar() {
    final driverName = _rideData!['driverName'] ?? '';
    final photoUrl = _rideData!['driverProfilePictureUrl'];
    final hasPhoto = photoUrl != null && (photoUrl as String).isNotEmpty;
    final initial = driverName.isNotEmpty ? driverName[0].toUpperCase() : '?';

    if (!hasPhoto) {
      return CircleAvatar(
        radius: 30,
        backgroundColor: AppColors.primary,
        child: Text(
          initial,
          style: const TextStyle(
              fontSize: 24, color: Colors.white, fontWeight: FontWeight.bold),
        ),
      );
    }

    return CircleAvatar(
      radius: 30,
      backgroundColor: AppColors.primary,
      child: ClipOval(
        child: CachedNetworkImage(
          key: ValueKey(photoUrl),
          imageUrl: photoUrl,
          fit: BoxFit.cover,
          width: 60,
          height: 60,
          httpHeaders: const {
            'Accept': 'image/webp,image/apng,image/*,*/*;q=0.8',
          },
          placeholder: (context, url) => Text(
            initial,
            style: const TextStyle(
                fontSize: 24, color: Colors.white, fontWeight: FontWeight.bold),
          ),
          errorWidget: (context, url, error) {
            debugPrint('RideDetails avatar error: $error');
            return Text(
              initial,
              style: const TextStyle(
                  fontSize: 24,
                  color: Colors.white,
                  fontWeight: FontWeight.bold),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSeatSelector() {
    return StreamBuilder<DatabaseEvent>(
      stream: FirebaseDatabase.instance
          .ref()
          .child('rides/${widget.rideId}/seatsLeft')
          .onValue,
      builder: (context, snapshot) {
        if (snapshot.hasData && snapshot.data!.snapshot.value != null) {
          _liveSeatsLeft = (snapshot.data!.snapshot.value as num).toInt();
          if (_seatsRequested > _liveSeatsLeft) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                setState(() {
                  _seatsRequested = _liveSeatsLeft.clamp(1, _liveSeatsLeft);
                });
              }
            });
          }
        }

        final isFull = _liveSeatsLeft == 0;

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isFull ? Colors.red[50] : AppColors.primaryLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isFull
                  ? Colors.red[200]!
                  : AppColors.primary.withOpacity(0.3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.event_seat,
                        color: isFull ? Colors.red : AppColors.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Seats Available',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isFull ? Colors.red : AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: isFull ? Colors.red : Colors.green,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isFull ? 'Full' : '$_liveSeatsLeft left',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
              if (!isFull) ...[
                const SizedBox(height: 16),
                const Text(
                  'How many seats do you need?',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _seatButton(
                      icon: Icons.remove,
                      enabled: _seatsRequested > 1,
                      onTap: () {
                        if (_seatsRequested > 1) {
                          setState(() => _seatsRequested--);
                        }
                      },
                    ),
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 20),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$_seatsRequested',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    _seatButton(
                      icon: Icons.add,
                      enabled: _seatsRequested < _liveSeatsLeft,
                      onTap: () {
                        if (_seatsRequested < _liveSeatsLeft) {
                          setState(() => _seatsRequested++);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    'Total: ₱${((_rideData!['price'] as num) * _seatsRequested).toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _seatButton({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: enabled ? AppColors.primary : Colors.grey[300],
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          color: enabled ? Colors.white : Colors.grey[500],
          size: 20,
        ),
      ),
    );
  }

  // ── Message Driver Button ─────────────────────────────────────────────────
  Widget _buildMessageButton() {
    return Consumer<AuthService>(
      builder: (context, authService, _) {
        final currentUserId = authService.getCurrentUserId();
        final driverId = _rideData!['driverId'] ?? '';
        final driverName = _rideData!['driverName'] ?? 'Driver';

        // Don't show message button to the driver themselves
        if (currentUserId == driverId) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatConversationPage(
                      otherUserId: driverId,
                      otherUserName: driverName,
                      rideId: widget.rideId,
                      from: _rideData!['from'],
                      to: _rideData!['to'],
                      date: _rideData!['date'],
                      time: _rideData!['time'],
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.chat_bubble_outline),
              label: Text('Message $driverName'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: BorderSide(color: AppColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Ride Details'),
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_rideData == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Ride Details'),
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
        ),
        body: const Center(child: Text('Ride details not available')),
      );
    }

    final price = _rideData!['price'];
    final priceText =
    price != null ? '₱${(price as num).toStringAsFixed(2)}' : '₱--';
    final isFull = _liveSeatsLeft == 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ride Details'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    // ── Driver Info ────────────────────────────────────
                    Row(
                      children: [
                        _buildDriverAvatar(),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _rideData!['driverName'] ?? 'Unknown Driver',
                                style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Row(
                                children: [
                                  const Icon(Icons.star,
                                      size: 16, color: Colors.amber),
                                  Text(
                                      ' ${_rideData!['driverRating'] ?? 4.5}'),
                                  const SizedBox(width: 16),
                                  const Icon(Icons.access_time, size: 16),
                                  Text(' ${_rideData!['time'] ?? '--:--'}'),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 32),

                    // ── Route Info ─────────────────────────────────────
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Column(
                          children: [
                            const Icon(Icons.location_on, color: Colors.green),
                            Container(
                                height: 30,
                                width: 2,
                                color: Colors.grey[300]),
                            const Icon(Icons.flag, color: Colors.red),
                          ],
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_rideData!['from'] ?? 'Unknown',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(height: 20),
                              Text(_rideData!['to'] ?? 'Unknown',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // ── Date / Time / Price Box ────────────────────────
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        children: [
                          _buildDetailRow(
                              'Date:', _rideData!['date'] ?? 'Unknown'),
                          const SizedBox(height: 8),
                          _buildDetailRow(
                              'Time:', _rideData!['time'] ?? 'Unknown'),
                          const Divider(height: 16),
                          _buildDetailRow(
                            'Price per seat:',
                            priceText,
                            valueColor: Colors.green,
                            valueFontSize: 18,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ── Seat Selector (real-time) ──────────────────────
                    _buildSeatSelector(),

                    // ── Notes ──────────────────────────────────────────
                    if (_rideData!['notes'] != null &&
                        (_rideData!['notes'] as String).isNotEmpty &&
                        _rideData!['notes'] != 'No additional notes') ...[
                      const Divider(height: 32),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Notes',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.grey[100],
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(_rideData!['notes']),
                      ),
                    ],

                    const SizedBox(height: 24),

                    // ── Message Driver Button ──────────────────────────
                    _buildMessageButton(),

                    // ── Request Button ─────────────────────────────────
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed:
                        (_isRequesting || isFull) ? null : _requestToJoin,
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                          isFull ? Colors.grey : AppColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: _isRequesting
                            ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white),
                          ),
                        )
                            : Text(
                          isFull
                              ? 'Ride is Full'
                              : 'Request $_seatsRequested Seat${_seatsRequested > 1 ? 's' : ''}',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(
      String label,
      String value, {
        Color? valueColor,
        double? valueFontSize,
      }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontWeight:
            valueColor != null ? FontWeight.bold : FontWeight.normal,
            fontSize: valueFontSize,
          ),
        ),
      ],
    );
  }
}