import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:provider/provider.dart';
import '../utils/theme.dart';
import '../services/auth_service.dart';
import 'ride_details_page.dart';
import '../widgets/ride_card.dart';

class HomePage extends StatefulWidget {
  final GlobalKey<ScaffoldState> scaffoldKey;
  const HomePage({super.key, required this.scaffoldKey});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  List<Map<String, dynamic>> _allRides = [];
  bool _isLoading = true;
  late TabController _tabController;

  List<Map<String, dynamic>> get _activeRides =>
      _allRides.where((r) => (r['seatsLeft'] ?? 0) > 0).toList();

  List<Map<String, dynamic>> get _fullRides =>
      _allRides.where((r) => (r['seatsLeft'] ?? 0) == 0).toList();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadAllRides();
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAllRides() async {
    setState(() => _isLoading = true);

    try {
      final DatabaseReference ridesRef =
      FirebaseDatabase.instance.ref().child('rides');

      final DatabaseEvent event = await ridesRef.once();

      final List<Map<String, dynamic>> ridesList = [];
      final List<String> expiredRideIds = [];

      // Today's date at midnight (no time component) for fair comparison
      final today = DateTime.now();
      final todayDate = DateTime(today.year, today.month, today.day);

      if (event.snapshot.value != null) {
        final Map<dynamic, dynamic> rides =
        event.snapshot.value as Map;
        rides.forEach((key, value) {
          if (value == null) return;
          final Map<String, dynamic> ride =
          Map<String, dynamic>.from(value);
          ride['id'] = key;

          // Check if the ride date has passed
          final String? dateStr = ride['date'];
          if (dateStr != null && dateStr.isNotEmpty) {
            try {
              final parts = dateStr.split('-');
              final rideDate = DateTime(
                int.parse(parts[0]),
                int.parse(parts[1]),
                int.parse(parts[2]),
              );
              if (rideDate.isBefore(todayDate)) {
                // Ride date is in the past — mark for deletion
                expiredRideIds.add(key as String);
                return; // skip adding to list
              }
            } catch (_) {
              // If date is malformed, leave the ride alone
            }
          }

          // Only show active and full rides, skip cancelled/completed
          final status = ride['status'] ?? 'active';
          if (status == 'active' || status == 'full') {
            ridesList.add(ride);
          }
        });
      }

      // Delete expired rides from Firebase
      for (final rideId in expiredRideIds) {
        await FirebaseDatabase.instance
            .ref()
            .child('rides/$rideId')
            .remove();
        debugPrint('Removed expired ride: $rideId');
      }

      if (mounted) {
        setState(() {
          _allRides = ridesList;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading rides: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Widget _buildProfileAvatar(String? profilePictureUrl) {
    if (profilePictureUrl == null || profilePictureUrl.isEmpty) {
      return CircleAvatar(
        radius: 18,
        backgroundColor: Colors.white,
        child: Icon(Icons.person, size: 20, color: AppColors.primary),
      );
    }

    return CircleAvatar(
      radius: 18,
      backgroundColor: Colors.white,
      child: ClipOval(
        child: CachedNetworkImage(
          key: ValueKey(profilePictureUrl),
          imageUrl: profilePictureUrl,
          fit: BoxFit.cover,
          width: 36,
          height: 36,
          httpHeaders: const {
            'Accept': 'image/webp,image/apng,image/*,*/*;q=0.8',
          },
          placeholder: (context, url) => const SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          errorWidget: (context, url, error) {
            debugPrint('Avatar load error: $error for URL: $url');
            return Icon(Icons.person, size: 20, color: AppColors.primary);
          },
        ),
      ),
    );
  }

  Widget _buildRidesList(List<Map<String, dynamic>> rides, bool isFull) {
    if (rides.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isFull ? Icons.block : Icons.directions_car,
              size: 64,
              color: Colors.grey[400],
            ),
            const SizedBox(height: 16),
            Text(
              isFull ? 'No full rides' : 'No rides available',
              style: TextStyle(fontSize: 18, color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            Text(
              isFull
                  ? 'All rides still have seats open'
                  : 'Check back later for available rides',
              style: TextStyle(fontSize: 14, color: Colors.grey[500]),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadAllRides,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: rides.length,
        itemBuilder: (context, index) {
          final ride = rides[index];
          return RideCard(
            rideId: ride['id'],
            driverName: ride['driverName'] ?? 'Unknown',
            rating: (ride['driverRating'] ?? 4.5).toDouble(),
            from: ride['from'] ?? '',
            to: ride['to'] ?? '',
            seatsLeft: ride['seatsLeft'] ?? 0,
            price: (ride['price'] ?? 0).toDouble(),
            time: ride['time'] ?? '',
            driverProfilePictureUrl: ride['driverProfilePictureUrl'],
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => RideDetailsPage(
                    rideId: ride['id'],
                    rideData: ride,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () => widget.scaffoldKey.currentState?.openDrawer(),
        ),
        title: Consumer<AuthService>(
          builder: (context, authService, _) {
            final userName = authService.userModel?.fullName ?? 'Student';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Available Rides',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                Text(
                  'Hi, ${userName.split(' ').first}!',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w400),
                ),
              ],
            );
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications),
            onPressed: () {},
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadAllRides,
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Consumer<AuthService>(
              builder: (context, authService, _) {
                final url = authService.userModel?.profilePictureUrl;
                return GestureDetector(
                  onTap: () =>
                      widget.scaffoldKey.currentState?.openDrawer(),
                  child: _buildProfileAvatar(url),
                );
              },
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: [
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.event_seat, size: 16),
                  const SizedBox(width: 6),
                  Text('Available (${_activeRides.length})'),
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.block, size: 16),
                  const SizedBox(width: 6),
                  Text('Full (${_fullRides.length})'),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // Location Summary Bar
          Container(
            padding: const EdgeInsets.all(16),
            color: AppColors.primaryLight,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Column(
                  children: [
                    const Text('From', style: TextStyle(fontSize: 12)),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text('My Location'),
                    ),
                  ],
                ),
                const Icon(Icons.arrow_forward),
                Column(
                  children: [
                    const Text('To', style: TextStyle(fontSize: 12)),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text('University'),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Tab content
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
              controller: _tabController,
              children: [
                _buildRidesList(_activeRides, false),
                _buildRidesList(_fullRides, true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}