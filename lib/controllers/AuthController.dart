import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'ConnectivityController.dart';
import 'UserTableController.dart';
import 'package:atl_membership/components/personaldetails.dart';

class AuthController extends GetxController {
  final RxBool isLoading = true.obs;
  final RxBool isAuthenticated = false.obs;
  final RxString authError = ''.obs;
  final RxBool shouldShowPersonalDetailsDialog = false.obs;

  // Dependencies
  late UserController _userController;
  late ConnectivityController _connectivityController;

  @override
  Future onInit() async {
    super.onInit();
    await _initializeController();
  }

  Future _initializeController() async {
    try {
      safePrint('Starting AuthController initialization...');

      // Initialize connectivity first
      _connectivityController = Get.put(ConnectivityController(), permanent: true);
      await _connectivityController.onInitialized;
      safePrint('ConnectivityController initialized');

      // Initialize user controller
      _userController = Get.put(UserController(), permanent: true);
      safePrint('UserController created');

      // Wait for user controller to be ready
      await _userController.onReady();
      safePrint('UserController is ready');

      // Check authentication status
      await _checkAuthenticationStatus();
      safePrint('Authentication status checked');

    } catch (e) {
      authError.value = 'Failed to initialize authentication: ${e.toString()}';
      safePrint('Auth initialization error: $e');
      safePrint('Stack trace: ${StackTrace.current}');
    } finally {
      isLoading.value = false;
      safePrint('AuthController initialization completed. Loading: ${isLoading.value}');
    }
  }

  Future<void> _checkAuthenticationStatus() async {
    try {
      safePrint('Checking authentication status...');

      final session = await Amplify.Auth.fetchAuthSession();
      isAuthenticated.value = session.isSignedIn;

      safePrint('Authentication status: ${isAuthenticated.value}');

      if (session.isSignedIn) {
        safePrint('User is signed in, fetching Cognito attributes...');

        try {
          await _fetchCognitoUserAttributes();
          safePrint("User authenticated: ${_userController.userName.value} (${_userController.userId.value})");

          // Add a small delay to ensure UserController is fully ready
          await Future.delayed(const Duration(milliseconds: 100));

          // Check if user needs to complete personal details
          await _checkPersonalDetailsCompletion();
        } catch (e) {
          safePrint('ERROR in _fetchCognitoUserAttributes: $e');
          authError.value = 'Failed to fetch user data: ${e.toString()}';
          // Try to debug what went wrong
          await _debugAuthenticationDetails();
        }
      } else {
        safePrint('User is not authenticated');
        // IMPORTANT: Clear user data when not authenticated
        await _userController.clearUserData();
      }
    } catch (e) {
      isAuthenticated.value = false;
      authError.value = 'Error checking auth status: ${e.toString()}';
      safePrint('Error checking auth status: $e');
      safePrint('Stack trace: ${StackTrace.current}');
    }
  }

  Future<void> _checkPersonalDetailsCompletion() async {
    try {
      safePrint('Checking personal details completion...');
      // Check if user has completed personal details
      final hasCompletedPersonalDetails = await _userController.hasCompletedPersonalDetails();
      safePrint('Personal details completion check: $hasCompletedPersonalDetails');

      if (!hasCompletedPersonalDetails) {
        // Show personal details dialog after a short delay
        Future.delayed(const Duration(milliseconds: 500), () {
          _showPersonalDetailsDialog();
        });
      }
    } catch (e) {
      safePrint('Error checking personal details completion: $e');
    }
  }

  void _showPersonalDetailsDialog() {
    if (Get.isDialogOpen == true) return; // Prevent multiple dialogs

    safePrint('Showing personal details dialog');
    Get.dialog(
      const PersonalDetailsDialog(),
      barrierDismissible: false, // User must complete the form
      barrierColor: Colors.black54,
    );
  }

  Future _fetchCognitoUserAttributes() async {
    try {
      safePrint('Fetching Cognito user attributes...');

      // First check if we have a valid session
      final session = await Amplify.Auth.fetchAuthSession();
      if (!session.isSignedIn) {
        throw Exception('User session is not valid');
      }

      final attributes = await Amplify.Auth.fetchUserAttributes();
      safePrint('Successfully fetched ${attributes.length} user attributes');

      // Extract user information from Cognito attributes
      final email = _getAttributeValue(attributes, 'email');
      final phoneNumber = _getAttributeValue(attributes, 'phone_number');
      final name = _getAttributeValue(attributes, 'name');
      final userId = _getAttributeValue(attributes, 'sub');

      safePrint('Extracted user info - Name: $name, Email: $email, ID: $userId');

      // Validate that we have the essential information
      if (userId.isEmpty) {
        throw Exception('User ID (sub) not found in Cognito attributes');
      }
      if (name.isEmpty) {
        throw Exception('User name not found in Cognito attributes');
      }

      // IMPORTANT: Clear previous user data before setting new user info
      await _userController.clearUserData();

      // Update user controller with basic info
      await _userController.setUserBasicInfo(
        name: name,
        emailAddress: email,
        phone: phoneNumber,
        id: userId,
      );

      safePrint('Cognito attributes loaded and user basic info set successfully');
    } catch (e) {
      authError.value = 'Failed to load user attributes: ${e.toString()}';
      safePrint('Error fetching user attributes: $e');
      safePrint('Stack trace: ${StackTrace.current}');

      // Additional debugging
      await _debugAuthenticationDetails();
      throw e; // Re-throw to let caller handle it
    }
  }

  String _getAttributeValue(List<AuthUserAttribute> attributes, String key) {
    try {
      final attribute = attributes.firstWhere((attr) => attr.userAttributeKey.key == key);
      safePrint('Found attribute $key: ${attribute.value}');
      return attribute.value;
    } catch (e) {
      safePrint('Attribute $key not found: $e');
      return '';
    }
  }

  // Add debug method for authentication details
  Future<void> _debugAuthenticationDetails() async {
    try {
      safePrint('=== AUTHENTICATION DEBUG ===');

      final session = await Amplify.Auth.fetchAuthSession();
      safePrint('Session isSignedIn: ${session.isSignedIn}');

      if (session.isSignedIn) {
        try {
          final user = await Amplify.Auth.getCurrentUser();
          safePrint('Current user ID: ${user.userId}');
          safePrint('Current user username: ${user.username}');

          final attributes = await Amplify.Auth.fetchUserAttributes();
          safePrint('Total attributes found: ${attributes.length}');

          for (final attr in attributes) {
            safePrint('Attribute: ${attr.userAttributeKey.key} = ${attr.value}');
          }
        } catch (e) {
          safePrint('Error getting user details: $e');
        }
      }

      safePrint('UserController state:');
      safePrint('- userName: ${_userController.userName.value}');
      safePrint('- userId: ${_userController.userId.value}');
      safePrint('- email: ${_userController.email.value}');
      safePrint('============================');
    } catch (e) {
      safePrint('Debug authentication error: $e');
    }
  }

  // Add a method to refresh everything after hot restart
  Future<void> refreshAfterHotRestart() async {
    try {
      safePrint('Refreshing AuthController after hot restart...');

      isLoading.value = true;
      authError.value = '';

      // Clear any existing error states
      _userController.userError.value = '';

      // Debug states
      await _debugControllerStates();

      // Re-check authentication
      await _checkAuthenticationStatus();

      // Also refresh user controller
      await _userController.refreshAfterHotRestart();

      safePrint('Hot restart refresh completed');
    } catch (e) {
      authError.value = 'Hot restart refresh failed: ${e.toString()}';
      safePrint('Error during hot restart refresh: $e');
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> _debugControllerStates() async {
    safePrint('=== AUTH CONTROLLER DEBUG STATE ===');
    safePrint('isAuthenticated: ${isAuthenticated.value}');
    safePrint('isLoading: ${isLoading.value}');
    safePrint('authError: ${authError.value}');
    safePrint('shouldShowPersonalDetailsDialog: ${shouldShowPersonalDetailsDialog.value}');

    // Debug user controller state
    await _userController.debugUserControllerState();

    safePrint('=====================================');
  }

  // Public methods
  Future<bool> signOut() async {
    try {
      isLoading.value = true;
      safePrint('Starting sign out process...');

      // IMPORTANT: Clear user data FIRST before signing out
      await _userController.clearUserData();
      safePrint('User data cleared');

      // Sign out from Amplify
      await Amplify.Auth.signOut();
      safePrint('Amplify sign out completed');

      // Update authentication state
      isAuthenticated.value = false;
      authError.value = '';
      shouldShowPersonalDetailsDialog.value = false;

      safePrint('Sign out successful - all states reset');
      return true;
    } catch (e) {
      authError.value = 'Failed to sign out';
      safePrint('Error signing out: $e');
      Get.snackbar(
        'Error',
        'Failed to sign out. Please try again.',
        snackPosition: SnackPosition.TOP,
        backgroundColor: Colors.red.shade100,
        colorText: Colors.red.shade700,
      );
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> refreshAuthState() async {
    safePrint('Refreshing auth state...');
    isLoading.value = true;
    authError.value = '';

    try {
      await _checkAuthenticationStatus();
      safePrint('Auth state refresh completed successfully');
    } catch (e) {
      safePrint('Error during auth state refresh: $e');
      authError.value = 'Failed to refresh authentication: ${e.toString()}';
    } finally {
      isLoading.value = false;
    }
  }

  // Add method to manually trigger authentication check
  Future<void> forceAuthenticationCheck() async {
    safePrint('Force authentication check requested...');
    await _checkAuthenticationStatus();
  }

  // Handle email verification completion
  Future<void> onEmailVerificationCompleted() async {
    await refreshAuthState();

    // Wait for any navigation to complete
    await Future.delayed(const Duration(milliseconds: 1000));

    // Force show dialog regardless of route
    _showPersonalDetailsDialog();
  }

  // Handle policy acceptance
  Future<void> onPolicyAccepted() async {
    try {
      safePrint('Policy accepted by user: ${_userController.userId.value}');
    } catch (e) {
      safePrint('Error handling policy acceptance: $e');
      authError.value = 'Failed to process policy acceptance';
      throw e;
    }
  }

  // Handle personal details completion
  Future<void> onPersonalDetailsCompleted() async {
    try {
      safePrint('Personal details completed for user: ${_userController.userId.value}');

      // Mark that personal details are complete
      shouldShowPersonalDetailsDialog.value = false;

      // You can add additional logic here like updating user preferences

    } catch (e) {
      safePrint('Error handling personal details completion: $e');
      authError.value = 'Failed to complete profile setup';
      throw e;
    }
  }

  Future<void> onSignupCompleted() async {
    try {
      safePrint('Signup completed for user: ${_userController.userId.value}');

      // Refresh authentication state to get latest user info
      await refreshAuthState();

      // Check if user is already registered in database
      final isRegistered = await _userController.isUserRegistered();

      if (!isRegistered) {
        // New user - show personal details dialog
        Future.delayed(const Duration(milliseconds: 500), () {
          _showPersonalDetailsDialog();
        });
        safePrint('New user detected - showing personal details dialog');
      } else {
        // Existing user - check policy status
        final hasCompletedPersonalDetails = await _userController.hasCompletedPersonalDetails();
        if (!hasCompletedPersonalDetails) {
          Future.delayed(const Duration(milliseconds: 500), () {
            _showPersonalDetailsDialog();
          });
        } else {
          // Check policy acceptance
          await _checkPersonalDetailsCompletion();
        }
      }

    } catch (e) {
      safePrint('Error handling signup completion: $e');
      authError.value = 'Failed to complete signup process';
      throw e;
    }
  }

  Future<void> refreshUserData() async {
    try {
      if (isAuthenticated.value) {
        await _fetchCognitoUserAttributes();
      }
    } catch (e) {
      safePrint('Error refreshing user data: $e');
      authError.value = 'Failed to refresh user data';
    }
  }

  // Method to manually trigger personal details dialog (if needed)
  void showPersonalDetailsDialog() {
    _showPersonalDetailsDialog();
  }

  // Getters
  bool get isPolicyAccepted {
    return _userController.isPolicyAccepted.value;
  }

  UserController get userController => _userController;
  ConnectivityController get connectivityController => _connectivityController;
  String? get userId => _userController.userId.value;
  bool get hasError => authError.value.isNotEmpty;
  bool get isReady => !isLoading.value && !hasError;
  bool get needsPersonalDetails => shouldShowPersonalDetailsDialog.value;
}