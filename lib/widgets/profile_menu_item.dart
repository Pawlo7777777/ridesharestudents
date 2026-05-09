// profile_menu_item.dart
import 'package:flutter/material.dart';
import '../utils/theme.dart';

class ProfileMenuItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool isDestructive;
  final Color? color;
  final VoidCallback onTap;

  const ProfileMenuItem({
    super.key,
    required this.icon,
    required this.title,
    this.isDestructive = false,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(
          icon,
          color: isDestructive ? Colors.red : (color ?? AppColors.primary)
      ),
      title: Text(
        title,
        style: TextStyle(
          color: isDestructive ? Colors.red : (color ?? null),
        ),
      ),
      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
      onTap: () {
        if (isDestructive) {
          _showConfirmationDialog(context);
        } else {
          onTap();
        }
      },
    );
  }

  void _showConfirmationDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Confirm Logout'),
          content: const Text('Are you sure you want to logout?'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                onTap();
              },
              child: const Text('Logout'),
            ),
          ],
        );
      },
    );
  }
}