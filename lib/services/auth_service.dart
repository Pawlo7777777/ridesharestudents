import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import '../models/user_model.dart';
import 'cloudinary_service.dart';

class AuthService extends ChangeNotifier {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  User? _user;
  UserModel? _userModel;
  String? _errorMessage;
  bool _isUploadingImage = false;

  User? get user => _user;
  UserModel? get userModel => _userModel;
  String? get errorMessage => _errorMessage;
  bool get isUploadingImage => _isUploadingImage;

  AuthService() {
    _auth.authStateChanges().listen(_onAuthStateChanged);
  }

  Future<void> _onAuthStateChanged(User? user) async {
    _user = user;
    if (user != null) {
      await _loadUserData(user.uid);
    } else {
      _userModel = null;
    }
    notifyListeners();
  }

  Future<void> _loadUserData(String userId) async {
    try {
      DatabaseEvent event = await _database.child('users/$userId').once();
      if (event.snapshot.value != null) {
        Map<String, dynamic> userData =
        Map<String, dynamic>.from(event.snapshot.value as Map);
        _userModel = UserModel.fromMap(userId, userData);

        // Debug print to verify profile picture URL
        debugPrint('Loaded user data - Profile picture URL: ${_userModel?.profilePictureUrl}');
      } else {
        debugPrint('No user data found for userId: $userId');
      }
    } catch (e) {
      debugPrint('Error loading user data: $e');
      _errorMessage = 'Failed to load user data';
    }
    notifyListeners();
  }

  // Add this method - it's missing in your original code
  Future<void> refreshUserData() async {
    final userId = getCurrentUserId();
    if (userId != null) {
      await _loadUserData(userId);
    }
    notifyListeners();
  }

  // Upload profile picture using Cloudinary
  Future<String?> uploadProfilePicture(File imageFile) async {
    try {
      _isUploadingImage = true;
      notifyListeners();

      final userId = getCurrentUserId();
      if (userId == null) {
        _errorMessage = 'User not logged in';
        _isUploadingImage = false;
        notifyListeners();
        return null;
      }

      debugPrint('Starting Cloudinary upload for user: $userId');

      // Upload to Cloudinary
      final imageUrl = await CloudinaryService.uploadImage(imageFile);

      if (imageUrl == null) {
        throw Exception('Failed to upload to Cloudinary');
      }

      debugPrint('Cloudinary upload successful: $imageUrl');

      // Save URL to Firebase Database
      await _database.child('users/$userId').update({
        'profilePictureUrl': imageUrl,
      });
      debugPrint('Database updated successfully');

      // Update local user model
      if (_userModel != null) {
        _userModel!.profilePictureUrl = imageUrl;
      }

      _isUploadingImage = false;
      notifyListeners();

      return imageUrl;
    } catch (e, stackTrace) {
      _isUploadingImage = false;
      _errorMessage = 'Failed to upload profile picture: $e';
      debugPrint('Error uploading profile picture: $e');
      debugPrint('StackTrace: $stackTrace');
      notifyListeners();
      return null;
    }
  }

  Future<bool> signUp({
    required String email,
    required String password,
    required String fullName,
    required String phoneNumber,
  }) async {
    try {
      _errorMessage = null;

      UserCredential userCredential =
      await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      String userId = userCredential.user!.uid;

      UserModel newUser = UserModel(
        id: userId,
        email: email.trim(),
        fullName: fullName,
        phoneNumber: phoneNumber,
        profilePictureUrl: null,
        createdAt: DateTime.now(),
      );

      await _database.child('users/$userId').set(newUser.toMap());
      await userCredential.user!.updateDisplayName(fullName);

      return true;
    } on FirebaseAuthException catch (e) {
      _errorMessage = _getAuthErrorMessage(e.code);
      debugPrint('Sign up error: ${e.message}');
      return false;
    } catch (e) {
      _errorMessage = 'An unexpected error occurred';
      debugPrint('Error: $e');
      return false;
    }
  }

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    try {
      _errorMessage = null;
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return true;
    } on FirebaseAuthException catch (e) {
      _errorMessage = _getAuthErrorMessage(e.code);
      debugPrint('Sign in error: ${e.message}');
      return false;
    } catch (e) {
      _errorMessage = 'An unexpected error occurred';
      debugPrint('Error: $e');
      return false;
    }
  }


  String _getAuthErrorMessage(String code) {
    switch (code) {
      case 'email-already-in-use':
        return 'This email is already registered';
      case 'invalid-email':
        return 'Invalid email address';
      case 'weak-password':
        return 'Password is too weak';
      case 'user-not-found':
        return 'No account found with this email';
      case 'wrong-password':
        return 'Incorrect password';
      case 'network-request-failed':
        return 'Network error. Check your connection';
      default:
        return 'Authentication failed';
    }
  }

  Future<void> signOut() async {
    await _auth.signOut();
  }

  bool isLoggedIn() {
    return _user != null;
  }

  String? getCurrentUserId() {
    return _user?.uid;
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }
}