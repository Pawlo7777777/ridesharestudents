import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../utils/theme.dart';
import '../services/auth_service.dart';
import 'home_page.dart';
import 'ride_requests.dart';
import 'notification_screen.dart';
import 'find_ride_page.dart';
import 'post_ride_page.dart';
import 'chat_page.dart';
import 'profile_page.dart';
import 'login_screen.dart';
import 'payment_wallet_page.dart'; // ← new import

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIndex = 0;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  late final List<Widget> _pages = [
    HomePage(scaffoldKey: _scaffoldKey),
    FindRidePage(scaffoldKey: _scaffoldKey),
    PostRidePage(scaffoldKey: _scaffoldKey),
    ChatPage(scaffoldKey: _scaffoldKey),
    ProfilePage(scaffoldKey: _scaffoldKey),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final authService = Provider.of<AuthService>(context, listen: false);
      authService.refreshUserData();
    });
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  void _onDrawerItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
    Navigator.pop(context);
  }

  void _navigateToNotificationScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NotificationScreen()),
    );
  }

  // ── NEW: navigate to Payment & Wallet ─────────────────────────────────────
  void _navigateToPaymentWallet() {
    Navigator.pop(context); // close drawer
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PaymentWalletPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authService = Provider.of<AuthService>(context);
    final userModel = authService.userModel;
    final userEmail = userModel?.email ?? 'student@example.com';
    final userName = userModel?.fullName ?? 'RideShare Student';
    final profilePictureUrl = userModel?.profilePictureUrl;

    debugPrint('Current User ID: ${authService.getCurrentUserId()}');
    debugPrint('Profile picture URL: $profilePictureUrl');

    return Scaffold(
      key: _scaffoldKey,
      body: _pages[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.search), label: 'Find Ride'),
          BottomNavigationBarItem(
              icon: Icon(Icons.add_circle), label: 'Post Ride'),
          BottomNavigationBarItem(icon: Icon(Icons.chat), label: 'Chat'),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
      drawer: Drawer(
        child: Column(
          children: [
            // ── Drawer Header ────────────────────────────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.primary, AppColors.primaryDark],
                ),
              ),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: () {
                      setState(() => _selectedIndex = 4);
                      Navigator.pop(context);
                    },
                    child: CircleAvatar(
                      radius: 40,
                      backgroundColor: Colors.white,
                      child: profilePictureUrl != null &&
                          profilePictureUrl.isNotEmpty
                          ? ClipOval(
                        child: CachedNetworkImage(
                          imageUrl: profilePictureUrl,
                          fit: BoxFit.cover,
                          width: 80,
                          height: 80,
                          placeholder: (context, url) =>
                          const CircularProgressIndicator(),
                          errorWidget: (context, url, error) {
                            debugPrint('Error loading image: $error');
                            return Icon(Icons.person,
                                size: 45, color: AppColors.primary);
                          },
                        ),
                      )
                          : Icon(Icons.person,
                          size: 45, color: AppColors.primary),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    userName,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    userEmail,
                    style: TextStyle(
                        color: Colors.white.withOpacity(0.8), fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  if (profilePictureUrl == null || profilePictureUrl.isEmpty)
                    Text(
                      'Tap to add profile photo',
                      style: TextStyle(
                          color: Colors.white.withOpacity(0.6), fontSize: 10),
                    ),
                ],
              ),
            ),

            // ── Drawer Items ─────────────────────────────────────────────────
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  _buildDrawerItem(
                    icon: Icons.home,
                    title: 'Home',
                    index: 0,
                    currentIndex: _selectedIndex,
                    onTap: () => _onDrawerItemTapped(0),
                  ),
                  _buildDrawerItem(
                    icon: Icons.search,
                    title: 'Find Ride',
                    index: 1,
                    currentIndex: _selectedIndex,
                    onTap: () => _onDrawerItemTapped(1),
                  ),
                  _buildDrawerItem(
                    icon: Icons.add_circle,
                    title: 'Post Ride',
                    index: 2,
                    currentIndex: _selectedIndex,
                    onTap: () => _onDrawerItemTapped(2),
                  ),
                  _buildDrawerItem(
                    icon: Icons.chat,
                    title: 'Messages',
                    index: 3,
                    currentIndex: _selectedIndex,
                    onTap: () => _onDrawerItemTapped(3),
                  ),
                  _buildDrawerItem(
                    icon: Icons.person,
                    title: 'Profile',
                    index: 4,
                    currentIndex: _selectedIndex,
                    onTap: () => _onDrawerItemTapped(4),
                  ),
                  const Divider(height: 20),
                  _buildDrawerItem(
                    icon: Icons.inbox,
                    title: 'Ride Requests',
                    iconColor: AppColors.primary,
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const RideRequestsPage()));
                    },
                  ),
                  _buildDrawerItem(
                    icon: Icons.notifications,
                    title: 'Notifications',
                    iconColor: AppColors.primary,
                    onTap: () {
                      Navigator.pop(context);
                      _navigateToNotificationScreen();
                    },
                  ),
                  // ── Payment & Wallet (now wired up) ──────────────────────
                  _buildDrawerItem(
                    icon: Icons.account_balance_wallet,
                    title: 'Payment & Wallet',
                    iconColor: AppColors.primary,
                    onTap: _navigateToPaymentWallet, // ← was empty before
                  ),
                  const Divider(height: 20),
                  _buildDrawerItem(
                    icon: Icons.logout,
                    title: 'Logout',
                    iconColor: Colors.red,
                    isDestructive: true,
                    onTap: () {
                      Navigator.pop(context);
                      _showLogoutConfirmationDialog(context);
                    },
                  ),
                ],
              ),
            ),

            // ── Footer ───────────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Version 1.0.0',
                style: TextStyle(color: Colors.grey[600], fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawerItem({
    required IconData icon,
    required String title,
    int? index,
    int? currentIndex,
    required VoidCallback onTap,
    Color? iconColor,
    bool isDestructive = false,
  }) {
    final bool isSelected =
        index != null && currentIndex != null && index == currentIndex;

    return ListTile(
      leading: Icon(
        icon,
        color: isDestructive
            ? Colors.red
            : (isSelected ? AppColors.primary : iconColor ?? Colors.grey[700]),
      ),
      title: Text(
        title,
        style: TextStyle(
          color: isDestructive
              ? Colors.red
              : (isSelected ? AppColors.primary : null),
          fontWeight: isSelected ? FontWeight.bold : null,
        ),
      ),
      trailing: isSelected
          ? Icon(Icons.check_circle, color: AppColors.primary, size: 20)
          : null,
      selected: isSelected,
      selectedTileColor: AppColors.primaryLight.withOpacity(0.3),
      onTap: onTap,
    );
  }

  void _showLogoutConfirmationDialog(BuildContext context) {
    final authService = Provider.of<AuthService>(context, listen: false);

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Confirm Logout'),
          content: const Text('Are you sure you want to logout?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(context).pop();
                await authService.signOut();
                if (context.mounted) {
                  Navigator.pushReplacement(context,
                      MaterialPageRoute(builder: (_) => const LoginScreen()));
                }
              },
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Logout'),
            ),
          ],
        );
      },
    );
  }
}