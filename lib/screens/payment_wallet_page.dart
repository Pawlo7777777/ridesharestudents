import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:provider/provider.dart';
import '../utils/theme.dart';
import '../services/auth_service.dart';

class PaymentWalletPage extends StatefulWidget {
  const PaymentWalletPage({super.key});

  @override
  State<PaymentWalletPage> createState() => _PaymentWalletPageState();
}

class _PaymentWalletPageState extends State<PaymentWalletPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;

  double _totalEarnings = 0;
  double _thisMonthEarnings = 0;
  double _thisWeekEarnings = 0;
  int _totalRidesCompleted = 0;

  List<Map<String, dynamic>> _transactions = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadEarnings();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadEarnings() async {
    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final currentUserId = authService.getCurrentUserId();

      if (currentUserId == null) {
        setState(() => _isLoading = false);
        return;
      }

      debugPrint('Loading earnings for userId: $currentUserId');

      final now = DateTime.now();
      final startOfWeek =
      DateTime(now.year, now.month, now.day - now.weekday + 1);
      final startOfMonth = DateTime(now.year, now.month, 1);

      double totalEarnings = 0;
      double thisMonthEarnings = 0;
      double thisWeekEarnings = 0;
      int totalRides = 0;
      final List<Map<String, dynamic>> transactions = [];

      // ── 1. All rides — filter by driverId client-side ─────────────────────
      final ridesSnap =
      await FirebaseDatabase.instance.ref().child('rides').once();

      if (ridesSnap.snapshot.value != null) {
        final ridesMap =
        Map<dynamic, dynamic>.from(ridesSnap.snapshot.value as Map);

        ridesMap.forEach((rideId, rideData) {
          if (rideData == null) return;
          final ride = Map<String, dynamic>.from(rideData as Map);

          final String driverId = (ride['driverId'] ?? '').toString();
          if (driverId != currentUserId) return;

          final String status = (ride['status'] ?? '').toString();
          final double price = (ride['price'] ?? 0).toDouble();
          final int seats = (ride['seats'] ?? 1).toInt();
          final int seatsLeft = (ride['seatsLeft'] ?? 0).toInt();
          final int filledSeats = seats - seatsLeft;
          final String dateStr = (ride['date'] ?? '').toString();
          final int createdAt = (ride['createdAt'] ?? 0).toInt();

          debugPrint(
              'Ride $rideId: status=$status price=$price seats=$seats seatsLeft=$seatsLeft filled=$filledSeats');

          if (status == 'completed') {
            final double rideEarning = price * filledSeats;
            totalEarnings += rideEarning;
            totalRides++;

            DateTime? rideDate;
            try {
              final p = dateStr.split('-');
              rideDate = DateTime(
                  int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
            } catch (_) {}

            if (rideDate != null) {
              if (!rideDate.isBefore(startOfMonth))
                thisMonthEarnings += rideEarning;
              if (!rideDate.isBefore(startOfWeek))
                thisWeekEarnings += rideEarning;
            }

            transactions.add({
              'type': 'earning',
              'description': '${ride['from'] ?? ''} → ${ride['to'] ?? ''}',
              'amount': rideEarning,
              'date': dateStr,
              'time': (ride['time'] ?? '').toString(),
              'passengers': filledSeats,
              'rideId': rideId.toString(),
              'createdAt': createdAt,
              'passengerName': '',
            });
          } else if ((status == 'full' || status == 'active') &&
              filledSeats > 0) {
            // Pending — seats booked but ride not yet completed
            final double pendingEarning = price * filledSeats;
            transactions.add({
              'type': 'pending',
              'description': '${ride['from'] ?? ''} → ${ride['to'] ?? ''}',
              'amount': pendingEarning,
              'date': dateStr,
              'time': (ride['time'] ?? '').toString(),
              'passengers': filledSeats,
              'rideId': rideId.toString(),
              'createdAt': createdAt,
              'passengerName': '',
            });
          }
        });
      }

      // ── 2. ride_requests — accepted bookings for this driver ──────────────
      // Actual Firebase schema:
      //   driverId, riderId, riderName, riderEmail,
      //   seatsRequested, price, status, requestedAt,
      //   from, to, date, time, rideId
      final reqSnap =
      await FirebaseDatabase.instance.ref().child('ride_requests').once();

      if (reqSnap.snapshot.value != null) {
        final reqMap =
        Map<dynamic, dynamic>.from(reqSnap.snapshot.value as Map);

        reqMap.forEach((reqId, reqData) {
          if (reqData == null) return;
          final req = Map<String, dynamic>.from(reqData as Map);

          final String driverId = (req['driverId'] ?? '').toString();
          if (driverId != currentUserId) return;

          final String reqStatus = (req['status'] ?? '').toString();
          if (reqStatus != 'accepted') return;

          final double price = (req['price'] ?? 0).toDouble();
          // ← correct field name from your schema
          final int seatsRequested = (req['seatsRequested'] ?? 1).toInt();
          final double amount = price * seatsRequested;
          final String dateStr = (req['date'] ?? '').toString();
          // ← your schema uses requestedAt, not createdAt
          final int createdAt = (req['requestedAt'] ?? 0).toInt();
          final String riderName =
          (req['riderName'] ?? 'Passenger').toString();

          debugPrint(
              'Request $reqId: driverId=$driverId status=$reqStatus price=$price seats=$seatsRequested amount=$amount rider=$riderName');

          transactions.add({
            'type': 'booking',
            'description': '${req['from'] ?? ''} → ${req['to'] ?? ''}',
            'amount': amount,
            'date': dateStr,
            'time': (req['time'] ?? '').toString(),
            'passengers': seatsRequested,
            'rideId': (req['rideId'] ?? '').toString(),
            'createdAt': createdAt,
            'passengerName': riderName, // ← riderName not passengerName
          });
        });
      }

      // Sort newest first
      transactions.sort((a, b) =>
          (b['createdAt'] as int).compareTo(a['createdAt'] as int));

      debugPrint(
          'Done — totalEarnings=$totalEarnings, totalRides=$totalRides, txCount=${transactions.length}');

      if (mounted) {
        setState(() {
          _totalEarnings = totalEarnings;
          _thisMonthEarnings = thisMonthEarnings;
          _thisWeekEarnings = thisWeekEarnings;
          _totalRidesCompleted = totalRides;
          _transactions = transactions;
          _isLoading = false;
        });
      }
    } catch (e, stack) {
      debugPrint('Error loading earnings: $e\n$stack');
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error loading earnings: $e'),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  // ── UI helpers ────────────────────────────────────────────────────────────

  Widget _buildSummaryCard() {
    final double bookingTotal = _transactions
        .where((t) => t['type'] == 'booking')
        .fold(0.0, (sum, t) => sum + (t['amount'] as double));
    final double displayTotal = _totalEarnings + bookingTotal;

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.primaryDark],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withOpacity(0.4),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Total Earnings',
              style: TextStyle(color: Colors.white70, fontSize: 14)),
          const SizedBox(height: 6),
          Text(
            '₱${displayTotal.toStringAsFixed(2)}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 36,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$_totalRidesCompleted completed ride${_totalRidesCompleted != 1 ? 's' : ''}',
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
          const SizedBox(height: 20),
          const Divider(color: Colors.white24),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildMiniStat(
                  label: 'This Week',
                  value: '₱${_thisWeekEarnings.toStringAsFixed(2)}',
                  icon: Icons.calendar_view_week,
                ),
              ),
              Container(width: 1, height: 40, color: Colors.white24),
              Expanded(
                child: _buildMiniStat(
                  label: 'This Month',
                  value: '₱${_thisMonthEarnings.toStringAsFixed(2)}',
                  icon: Icons.calendar_month,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStat(
      {required String label,
        required String value,
        required IconData icon}) {
    return Column(
      children: [
        Icon(icon, color: Colors.white70, size: 18),
        const SizedBox(height: 4),
        Text(value,
            style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 15)),
        Text(label,
            style: const TextStyle(color: Colors.white60, fontSize: 11)),
      ],
    );
  }

  Widget _buildQuickStats() {
    final completedCount =
        _transactions.where((t) => t['type'] == 'earning').length;
    final pendingTotal = _transactions
        .where((t) => t['type'] == 'pending')
        .fold(0.0, (sum, t) => sum + (t['amount'] as double));
    final bookingTotal = _transactions
        .where((t) => t['type'] == 'booking')
        .fold(0.0, (sum, t) => sum + (t['amount'] as double));

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: _buildStatCard(
              label: 'Completed',
              value: '$completedCount',
              icon: Icons.check_circle,
              color: Colors.green,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildStatCard(
              label: 'Bookings',
              value: '₱${bookingTotal.toStringAsFixed(0)}',
              icon: Icons.people,
              color: Colors.blue,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildStatCard(
              label: 'Pending',
              value: '₱${pendingTotal.toStringAsFixed(0)}',
              icon: Icons.hourglass_top,
              color: Colors.orange,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 6),
          Text(value,
              style: TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 14, color: color)),
          Text(label,
              style: TextStyle(fontSize: 10, color: Colors.grey[600])),
        ],
      ),
    );
  }

  Widget _buildTransactionTile(Map<String, dynamic> tx) {
    final String type = tx['type'] as String;
    final double amount = tx['amount'] as double;
    final String desc = tx['description'] as String;
    final String date = tx['date'] as String;
    final String time = tx['time'] as String;
    final int passengers = tx['passengers'] as int;
    final String passengerName = (tx['passengerName'] ?? '') as String;

    Color typeColor;
    IconData typeIcon;
    String typeLabel;

    switch (type) {
      case 'earning':
        typeColor = Colors.green;
        typeIcon = Icons.check_circle_outline;
        typeLabel = 'Completed';
        break;
      case 'pending':
        typeColor = Colors.orange;
        typeIcon = Icons.hourglass_top_outlined;
        typeLabel = 'Pending';
        break;
      case 'booking':
        typeColor = Colors.blue;
        typeIcon = Icons.person_add_outlined;
        typeLabel = 'Accepted';
        break;
      default:
        typeColor = Colors.grey;
        typeIcon = Icons.receipt_outlined;
        typeLabel = 'Transaction';
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 6,
              offset: const Offset(0, 2)),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: typeColor.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(typeIcon, color: typeColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  desc.isEmpty ? 'Ride' : desc,
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: typeColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(typeLabel,
                          style: TextStyle(
                              color: typeColor,
                              fontSize: 10,
                              fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '$date  $time',
                        style:
                        TextStyle(fontSize: 11, color: Colors.grey[500]),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                if (passengerName.isNotEmpty)
                  Text(passengerName,
                      style:
                      TextStyle(fontSize: 11, color: Colors.grey[500]))
                else if (passengers > 0)
                  Text(
                    '$passengers passenger${passengers > 1 ? 's' : ''}',
                    style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                  ),
              ],
            ),
          ),
          Text(
            '+₱${amount.toStringAsFixed(2)}',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: type == 'pending' ? Colors.orange : Colors.green,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionsTab() {
    if (_transactions.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.receipt_long, size: 64, color: Colors.grey[300]),
            const SizedBox(height: 16),
            Text('No transactions yet',
                style: TextStyle(fontSize: 16, color: Colors.grey[500])),
            const SizedBox(height: 8),
            Text('Accepted bookings & completed rides appear here',
                style: TextStyle(fontSize: 13, color: Colors.grey[400])),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadEarnings,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _transactions.length,
        itemBuilder: (context, i) => _buildTransactionTile(_transactions[i]),
      ),
    );
  }

  Widget _buildOverviewTab() {
    return RefreshIndicator(
      onRefresh: _loadEarnings,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSummaryCard(),
            _buildQuickStats(),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Text('Recent Transactions',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16)),
                  const Spacer(),
                  TextButton(
                    onPressed: () => _tabController.animateTo(1),
                    child: const Text('See all'),
                  ),
                ],
              ),
            ),
            ..._transactions.take(5).map((tx) => _buildTransactionTile(tx)),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Payment & Wallet',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadEarnings,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(icon: Icon(Icons.dashboard_outlined), text: 'Overview'),
            Tab(
                icon: Icon(Icons.receipt_long_outlined),
                text: 'Transactions'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
        controller: _tabController,
        children: [
          _buildOverviewTab(),
          _buildTransactionsTab(),
        ],
      ),
    );
  }
}