import 'dart:async';

import 'package:amplify_api/amplify_api.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:atl_membership/screens/PolicyScreen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart' hide GraphQLResponse;

import '../components/personaldetails.dart';
import '../models/UserTable.dart';
import '../models/UserTableGender.dart';
import '../services/user_table_amplify_service.dart';
import '../utils/CacheManager.dart';
import '../utils/bgcolorconverter.dart';
import 'ConnectivityController.dart';

class UserController extends GetxController {
  // Observable properties
  final Rx<UserTable?> currentUser = Rx<UserTable?>(null);
  final RxString userName = ''.obs;
  final RxString email = ''.obs;
  final RxString phoneNumber = ''.obs;
  final Rx<Color> profileColor = const Color(0xFF000000).obs;
  final RxString userId = ''.obs;
  final RxBool isUserDataLoaded = false.obs;
  final RxBool isPolicyAccepted = false.obs;
  final RxBool isOfflineMode = false.obs;
  final RxBool shouldShowDialog = false.obs;
  final RxBool isInitialized = false.obs;
  final RxString userError = ''.obs;

  // Additional observable properties for user details
  final RxString university = ''.obs;
  final RxString district = ''.obs;
  final RxString mandal = ''.obs;
  final RxString college = ''.obs;
  final RxString rollNumber = ''.obs;

  // Dependencies
  late final CacheManager _cacheManager;
  late ConnectivityController _connectivityController;

  // Subscription stream
  StreamSubscription<GraphQLResponse<UserTable>>? _userSubscription;

  // Completer for initialization
  Completer<void>? _initCompleter;

  @override
  Future<void> onInit() async {
    super.onInit();
    _initCompleter = Completer<void>();
    await _initializeController();
  }

  @override
  void onClose() {
    _userSubscription?.cancel();
    _initCompleter?.complete();
    super.onClose();
  }

  Future<void> _initializeController() async {
    try {
      safePrint('UserController: Starting initialization...');
      _cacheManager = CacheManager();
      _connectivityController = Get.find<ConnectivityController>();

      // IMPORTANT: Don't load cached data automatically here
      // Only load it when explicitly requested
      safePrint('UserController initialized - cache loading skipped for clean slate');

      isInitialized.value = true;
      _initCompleter?.complete();

      safePrint('UserController initialized successfully');
    } catch (e) {
      userError.value = 'Failed to initialize user controller';
      safePrint('UserController initialization error: $e');
      safePrint('Stack trace: ${StackTrace.current}');
      _initCompleter?.complete();
    }
  }

  // Wait for controller to be ready
  Future<void> onReady() async {
    if (_initCompleter != null && !_initCompleter!.isCompleted) {
      await _initCompleter!.future;
    }
  }

  // UPDATED: Only load cached data when requested, not automatically
  Future<void> _loadCachedUserData() async {
    try {
      final cachedData = await _cacheManager.getUserData();
      if (cachedData != null) {
        _updateUserDataFromCache(cachedData);
        safePrint('Cached user data loaded successfully');
      } else {
        safePrint('No cached user data found');
      }
    } catch (e) {
      safePrint('Error loading cached user data: $e');
    }
  }

  Future<void> loadFullUserData() async {
    safePrint('loadFullUserData called for userId: ${userId.value}');

    if (userId.value.isEmpty) {
      safePrint('Cannot load user data: userId is empty');
      userError.value = 'User ID is empty';
      return;
    }

    safePrint('Checking connectivity status: ${_connectivityController.isOnline.value}');

    if (_connectivityController.isOnline.value) {
      safePrint('Loading online user data...');
      await _loadOnlineUserData();
    } else {
      safePrint('No connectivity - handling offline mode');
      // Load cached data only when offline
      await _loadCachedUserData();
      _handleOfflineMode();
    }
  }

  Future<void> _loadOnlineUserData() async {
    try {
      safePrint('Starting to fetch user data for ID: ${userId.value}');
      userError.value = '';

      // Debug Amplify status first
      await debugAmplifyStatus();

      // Use the retry method for better reliability after hot restart
      safePrint('Attempting to fetch user with retry logic...');
      final user = await _getUserByIdWithRetry(userId.value);

      safePrint("User data fetched with retry: ${user != null ? user.name : 'null'}");

      if (user != null) {
        safePrint('User found in database, updating user data...');
        await _updateUserData(user);
        await _setupUserSubscription();
        isUserDataLoaded.value = true;

        // Check policy status
        final policyAccepted = user.isPolicy ?? false;
        isPolicyAccepted.value = policyAccepted;

        if (!policyAccepted) {
          safePrint('User exists but policy not accepted - showing policy dialog');
          _showPolicyDialog();
        } else {
          safePrint('User exists and policy is accepted');
        }
      } else {
        safePrint('User not found in database after all retry attempts - showing personal details dialog');
        // User not found in database, show dialog to collect details
        _showPersonalDetailsDialog();
      }
    } catch (e) {
      userError.value = 'Failed to load user data: ${e.toString()}';
      safePrint('Error loading online user data: $e');
      safePrint('Stack trace: ${StackTrace.current}');

      // Try to debug what went wrong
      await debugAmplifyStatus();

      // Load cached data as fallback
      await _loadCachedUserData();
      _handleOfflineMode();
    }
  }

  /// Enhanced method with retry logic for hot restart scenarios
  Future<UserTable?> _getUserByIdWithRetry(String userId, {int maxRetries = 3}) async {
    int retryCount = 0;

    while (retryCount < maxRetries) {
      try {
        safePrint('getUserByIdWithRetry attempt ${retryCount + 1} for userId: $userId');

        final user = await UserTableAmplifyService.getUserById(userId);
        if (user != null) {
          safePrint('Retry successful on attempt ${retryCount + 1}');
          return user;
        }

        retryCount++;
        if (retryCount < maxRetries) {
          safePrint('Retry ${retryCount} failed, waiting before next attempt...');
          await Future.delayed(Duration(milliseconds: 500 * retryCount));
        }
      } catch (e) {
        safePrint('Retry attempt ${retryCount + 1} failed: $e');
        retryCount++;
        if (retryCount < maxRetries) {
          await Future.delayed(Duration(milliseconds: 500 * retryCount));
        }
      }
    }

    safePrint('All retry attempts failed for userId: $userId');
    return null;
  }

  /// Debug method to check Amplify configuration
  Future<void> debugAmplifyStatus() async {
    try {
      safePrint('=== AMPLIFY DEBUG STATUS ===');
      safePrint('Amplify configured: ${Amplify.isConfigured}');

      if (Amplify.isConfigured) {
        final session = await Amplify.Auth.fetchAuthSession();
        safePrint('Auth session signed in: ${session.isSignedIn}');

        if (session.isSignedIn) {
          try {
            final attributes = await Amplify.Auth.fetchUserAttributes();
            final userId = attributes.firstWhere((attr) => attr.userAttributeKey.key == 'sub').value;
            safePrint('Current user ID: $userId');
          } catch (e) {
            safePrint('Error fetching user attributes: $e');
          }
        }
      }
      safePrint('===========================');
    } catch (e) {
      safePrint('Debug status error: $e');
    }
  }

  /// Debug method for UserController state
  Future<void> debugUserControllerState() async {
    safePrint('=== USER CONTROLLER DEBUG STATE ===');
    safePrint('userId: ${userId.value}');
    safePrint('userName: ${userName.value}');
    safePrint('email: ${email.value}');
    safePrint('isUserDataLoaded: ${isUserDataLoaded.value}');
    safePrint('isPolicyAccepted: ${isPolicyAccepted.value}');
    safePrint('isInitialized: ${isInitialized.value}');
    safePrint('userError: ${userError.value}');
    safePrint('shouldShowDialog: ${shouldShowDialog.value}');
    safePrint('isOfflineMode: ${isOfflineMode.value}');

    try {
      if (_connectivityController != null) {
        safePrint('connectivity isOnline: ${_connectivityController.isOnline.value}');
      }
    } catch (e) {
      safePrint('Error getting connectivity status: $e');
    }

    safePrint('currentUser is null: ${currentUser.value == null}');
    safePrint('==================================');
  }

  void _showPersonalDetailsDialog() {
    shouldShowDialog.value = true;
    Future.delayed(const Duration(milliseconds: 200), () {
      if (Get.context != null) {
        showDialog(
          context: Get.context!,
          barrierDismissible: false,
          builder: (context) => PersonalDetailsDialog(),
        );
      }
    });
  }

  void _showPolicyDialog() {
    shouldShowDialog.value = true;
    Future.delayed(const Duration(milliseconds: 200), () {
      if (Get.context != null) {
        showDialog(
            context: Get.context!,
            barrierDismissible: false,
            builder: (context) => AlertDialog(content: PolicyDialog()));
      }
    });
  }

  // Method called from PersonalDetailsDialog
  Future<void> updateUiAndSaveUserDetails({
    required String university,
    required String district,
    required String mandal,
    required String college,
    required String rollNumber,
    required UserTableGender gender,
  }) async {
    try {
      final success = await saveUserDetails(
        university: university,
        district: district,
        mandal: mandal,
        college: college,
        rollNumber: rollNumber,
        gender: gender,
      );

      safePrint("User details save result: $success");

      if (success) {
        shouldShowDialog.value = false;
        userError.value = '';

        // Check policy status
        final policyAccepted = await checkPolicyStatus();
        isPolicyAccepted.value = policyAccepted;

        if (!policyAccepted) {
          // User exists but hasn't accepted policy - show policy dialog
          _showPolicyDialog();
          safePrint('User exists but policy not accepted - showing policy dialog');
        } else {
          safePrint('User exists and policy is accepted');
        }
      }
    } catch (e) {
      userError.value = 'Failed to save user details';
      safePrint('Error in updateUiAndSaveUserDetails: $e');
    }
  }

  void _handleOfflineMode() {
    isOfflineMode.value = true;
    safePrint('Running in offline mode with cached data');

    if (userName.value.isEmpty) {
      safePrint('No cached user name available');
    } else {
      safePrint('Using cached user data: ${userName.value}');
    }
  }

  void _updateUserDataFromCache(Map<String, dynamic> cachedData) {
    safePrint('Updating user data from cache...');
    userName.value = cachedData['userName'] ?? '';
    email.value = cachedData['email'] ?? '';
    phoneNumber.value = cachedData['phoneNumber'] ?? '';
    userId.value = cachedData['userId'] ?? '';
    isPolicyAccepted.value = cachedData['isPolicyAccepted'] ?? false;

    // Update additional user details
    university.value = cachedData['university'] ?? '';
    district.value = cachedData['district'] ?? '';
    mandal.value = cachedData['mandal'] ?? '';
    college.value = cachedData['college'] ?? '';
    rollNumber.value = cachedData['rollNumber'] ?? '';

    safePrint('Cache data loaded - User: ${userName.value}, ID: ${userId.value}');

    if (userName.value.isNotEmpty) {
      _updateProfileColor();
    }
  }

  Future<void> _updateUserData(UserTable user) async {
    safePrint('Updating user data with: ${user.name}');
    currentUser.value = user;
    userName.value = user.name ?? '';
    email.value = user.email ?? '';
    phoneNumber.value = user.phone ?? '';
    userId.value = user.id;
    isPolicyAccepted.value = user.isPolicy ?? false;

    // Update additional user details
    university.value = user.university ?? '';
    district.value = user.district ?? '';
    mandal.value = user.mandal ?? '';
    college.value = user.college ?? '';
    rollNumber.value = user.reg_no ?? '';

    await _updateProfileColor();
    await _cacheUserData();
    safePrint('User data updated and cached successfully');
  }

  Future<void> _updateProfileColor() async {
    try {
      if (userName.value.isNotEmpty) {
        profileColor.value = await getColorFromStringAsync(userName.value);
      }
    } catch (e) {
      safePrint('Error updating profile color: $e');
    }
  }

  Future<void> _cacheUserData() async {
    try {
      final userData = {
        'userName': userName.value,
        'email': email.value,
        'phoneNumber': phoneNumber.value,
        'userId': userId.value,
        'isPolicyAccepted': isPolicyAccepted.value,
        // Cache additional user details
        'university': university.value,
        'district': district.value,
        'mandal': mandal.value,
        'college': college.value,
        'rollNumber': rollNumber.value,
      };
      await _cacheManager.saveUserData(userData);
      safePrint('User data cached successfully');
    } catch (e) {
      safePrint('Error caching user data: $e');
    }
  }

  Future<void> _setupUserSubscription() async {
    if (userId.value.isEmpty) return;

    try {
      await _userSubscription?.cancel();

      final queryPredicate = UserTable.ID.eq(userId.value);
      final stream = Amplify.API.subscribe<UserTable>(
        ModelSubscriptions.onUpdate(
          UserTable.classType,
          authorizationMode: APIAuthorizationType.userPools,
          where: queryPredicate,
        ),
      );

      _userSubscription = stream.listen(
            (event) {
          final updatedUser = event.data;
          if (updatedUser != null) {
            _handleUserUpdate(updatedUser);
          }
        },
        onError: (error) {
          safePrint('User subscription error: $error');
        },
      );

      safePrint('User subscription setup for userId: ${userId.value}');
    } catch (e) {
      safePrint('Error setting up user subscription: $e');
    }
  }

  void _handleUserUpdate(UserTable updatedUser) {
    safePrint('Received user update: ${updatedUser.id}');

    // Update reactive variables
    _updateUserData(updatedUser);

    // Show notification if policy status changed
    if (currentUser.value?.isPolicy != updatedUser.isPolicy) {
      _showPolicyUpdateNotification(updatedUser.isPolicy ?? false);
    }
  }

  void _showPolicyUpdateNotification(bool isPolicyAccepted) {
    Get.snackbar(
      'Policy Update',
      isPolicyAccepted
          ? 'Your policy acceptance has been confirmed'
          : 'Policy acceptance status updated',
      snackPosition: SnackPosition.TOP,
      backgroundColor: isPolicyAccepted
          ? Colors.green.shade100
          : Colors.orange.shade100,
      colorText: isPolicyAccepted
          ? Colors.green.shade700
          : Colors.orange.shade700,
    );
  }

  // Public methods for external use
  Future<bool> acceptPolicy() async {
    if (userId.value.isEmpty) {
      userError.value = 'User ID not available';
      return false;
    }

    try {
      safePrint('Accepting policy for user: ${userId.value}');
      // Optimistic UI update
      isPolicyAccepted.value = true;

      // Update remote
      final result = await UserTableAmplifyService.updatePolicy(userId.value);

      if (result != true) {
        // Revert if update failed
        isPolicyAccepted.value = false;
        userError.value = 'Failed to update policy status';
        return false;
      }

      // Update local user model
      if (currentUser.value != null) {
        currentUser.value = currentUser.value!.copyWith(isPolicy: true);
        await _cacheUserData();
      }

      safePrint('Policy accepted successfully');
      return true;
    } catch (e) {
      // Revert on error
      isPolicyAccepted.value = false;
      userError.value = 'Policy update error: ${e.toString()}';
      safePrint('Error accepting policy: $e');
      return false;
    }
  }

  Future<bool> checkPolicyStatus() async {
    if (userId.value.isEmpty) {
      userError.value = 'User ID not available';
      return false;
    }

    try {
      safePrint('Checking policy status for user: ${userId.value}');
      final policyStatus = await UserTableAmplifyService.isPolicyAccepted(userId.value);
      if (policyStatus == null) {
        userError.value = 'Failed to verify policy status';
        return false;
      }

      isPolicyAccepted.value = policyStatus;

      // Update local user model if needed
      if (currentUser.value != null && currentUser.value!.isPolicy != policyStatus) {
        currentUser.value = currentUser.value!.copyWith(isPolicy: policyStatus);
        await _cacheUserData();
      }

      safePrint('Policy status checked: $policyStatus');
      return policyStatus;
    } catch (e) {
      userError.value = 'Policy check error: ${e.toString()}';
      safePrint('Error checking policy status: $e');
      return false;
    }
  }

  Future<void> refreshUserData() async {
    if (userId.value.isEmpty) return;

    try {
      safePrint('Refreshing user data for: ${userId.value}');
      final user = await UserTableAmplifyService.getUserById(userId.value);
      if (user != null) {
        await _updateUserData(user);
        safePrint('User data refreshed successfully');
      } else {
        safePrint('No user data found during refresh');
      }
    } catch (e) {
      userError.value = 'Failed to refresh user data';
      safePrint('Error refreshing user data: $e');
    }
  }

  // FIXED: Enhanced setUserBasicInfo with better user switching and hot restart logic
  Future<void> setUserBasicInfo({
    required String name,
    required String emailAddress,
    required String phone,
    required String id,
  }) async {
    try {
      safePrint('Setting user basic info for ID: $id');

      // Check if this is a different user than currently loaded
      final isDifferentUser = userId.value.isNotEmpty && userId.value != id;
      if (isDifferentUser) {
        safePrint('Different user detected. Previous: ${userId.value}, New: $id');
        safePrint('Clearing previous user data before setting new user...');
        // Clear previous user data first
        await clearUserData();
      } else if (userId.value == id && userName.value.isNotEmpty) {
        // FIXED: Same user already loaded, don't reload unless data is incomplete
        safePrint('Same user already loaded - checking data completeness');
        if (userName.value == name && email.value == emailAddress) {
          safePrint('User data is already complete and up-to-date - skipping reload');
          return; // Exit early to prevent unnecessary reloading
        }
      }

      userName.value = name;
      email.value = emailAddress;
      phoneNumber.value = phone;
      userId.value = id;

      await _updateProfileColor();
      await _cacheUserData();

      // Add explicit check for connectivity and user ID
      if (userId.value.isNotEmpty) {
        safePrint('Loading full user data for user: $id');
        await loadFullUserData();

        // Debug the state after loading
        await debugUserControllerState();
      } else {
        safePrint('Cannot load user data: userId is empty');
        userError.value = 'User ID is empty';
      }
    } catch (e) {
      safePrint('Error in setUserBasicInfo: $e');
      userError.value = 'Failed to set user basic info: ${e.toString()}';

      // Debug state on error
      await debugUserControllerState();
    }
  }

  // Method to save user details (moved from AuthController)
  Future<bool> saveUserDetails({
    required String university,
    required String district,
    required String mandal,
    required String college,
    required String rollNumber,
    required UserTableGender gender,
  }) async {
    if (userId.value.isEmpty) return false;

    try {
      safePrint("Creating user with ID: ${userId.value}");

      final newUser = UserTable(
        id: userId.value,
        university: university,
        district: district,
        mandal: mandal,
        college: college,
        reg_no: rollNumber,
        email: email.value,
        phone: phoneNumber.value,
        name: userName.value,
        gender: gender,
        isPolicy: false,
      );

      final request = ModelMutations.create(
        newUser,
        authorizationMode: APIAuthorizationType.userPools,
      );
      final response = await Amplify.API.mutate(request: request).response;

      if (response.errors.isNotEmpty) {
        for (final error in response.errors) {
          safePrint('GraphQL Error: ${error.message}');
        }
        return false;
      }

      if (response.data != null) {
        await _updateUserData(response.data!);
        safePrint("User creation successful: ${response.data}");
        await _setupUserSubscription();
        Get.snackbar('Success', 'Personal details saved successfully!');
        return true;
      }

      return false;
    } catch (e) {
      userError.value = 'Failed to save user details';
      safePrint('Error saving user details: $e');
      Get.snackbar('Error', 'Failed to save personal details. Please try again.');
      return false;
    }
  }

  Future<bool> hasCompletedPersonalDetails() async {
    try {
      // Check if user has completed personal details
      final isComplete = university.value.isNotEmpty &&
          district.value.isNotEmpty &&
          mandal.value.isNotEmpty &&
          college.value.isNotEmpty &&
          rollNumber.value.isNotEmpty;

      safePrint('Personal details completion check: $isComplete');
      return isComplete;
    } catch (e) {
      safePrint('Error checking personal details completion: $e');
      return false;
    }
  }

  Future<bool> isUserRegistered() async {
    if (userId.value.isEmpty) return false;

    try {
      safePrint('Checking if user is registered: ${userId.value}');
      final user = await UserTableAmplifyService.getUserById(userId.value);
      final isRegistered = user != null;
      safePrint('User registration status: $isRegistered');
      return isRegistered;
    } catch (e) {
      safePrint('Error checking user registration: $e');
      return false;
    }
  }

  /// FIXED: Enhanced refresh method for hot restart scenarios - preserve valid data
  Future<void> refreshAfterHotRestart() async {
    try {
      safePrint('Refreshing UserController after hot restart...');

      // Clear any error states
      userError.value = '';

      // Debug current state
      await debugUserControllerState();

      // FIXED: Only reload data if we don't have valid user data or if it's incomplete
      if (userId.value.isNotEmpty) {
        if (userName.value.isEmpty || !isUserDataLoaded.value) {
          safePrint('Incomplete user data detected after hot restart - reloading');
          await loadFullUserData();
        } else {
          safePrint('Valid user data exists after hot restart - skipping reload');
          safePrint('Current user: ${userName.value} (${userId.value})');
        }
      } else {
        safePrint('No userId found after hot restart');
      }

      safePrint('Hot restart refresh completed');
    } catch (e) {
      userError.value = 'Hot restart refresh failed: ${e.toString()}';
      safePrint('Error during hot restart refresh: $e');
    }
  }

  /// ENHANCED: Clear all user data and reset state with immediate UI update - with selective clearing option
  Future<void> clearUserData({bool preserveBasicInfo = false}) async {
    safePrint('Clearing user data (preserveBasicInfo: $preserveBasicInfo)...');

    try {
      // Cancel any active subscriptions FIRST
      if (_userSubscription != null) {
        await _userSubscription!.cancel();
        _userSubscription = null;
        safePrint('User subscription cancelled');
      }

      if (!preserveBasicInfo) {
        // Clear cache data
        await _cacheManager.clearUserData();
        safePrint('Cache cleared');

        // Reset basic user info
        currentUser.value = null;
        userName.value = '';
        email.value = '';
        phoneNumber.value = '';
        userId.value = '';
        profileColor.value = const Color(0xFF000000);
      }

      // Always reset these regardless of preserveBasicInfo
      isPolicyAccepted.value = false;
      isUserDataLoaded.value = false;
      isOfflineMode.value = false;
      shouldShowDialog.value = false;
      userError.value = '';

      // Reset additional user details
      university.value = '';
      district.value = '';
      mandal.value = '';
      college.value = '';
      rollNumber.value = '';

      // CRITICAL: Force immediate UI update
      update();

      // Additional safety: Trigger reactive updates for basic info (only if not preserving)
      if (!preserveBasicInfo) {
        currentUser.refresh();
        userName.refresh();
        email.refresh();
        phoneNumber.refresh();
        userId.refresh();
        profileColor.refresh();
      }

      // Always refresh these
      isPolicyAccepted.refresh();
      isUserDataLoaded.refresh();

      safePrint('All user data cleared successfully (preserveBasicInfo: $preserveBasicInfo)');

      // Debug state after clearing
      await Future.delayed(const Duration(milliseconds: 50));
      safePrint('Post-clear verification: userId=${userId.value}, userName=${userName.value}');

    } catch (e) {
      safePrint('Error clearing user data: $e');

      // Emergency reset - ensure values are cleared even if cache fails
      if (!preserveBasicInfo) {
        currentUser.value = null;
        userName.value = '';
        email.value = '';
        phoneNumber.value = '';
        userId.value = '';
        profileColor.value = const Color(0xFF000000);
      }

      isPolicyAccepted.value = false;
      isUserDataLoaded.value = false;
      isOfflineMode.value = false;
      shouldShowDialog.value = false;
      userError.value = '';
      university.value = '';
      district.value = '';
      mandal.value = '';
      college.value = '';
      rollNumber.value = '';

      // Force UI update even on error
      update();

      // Trigger reactive updates
      if (!preserveBasicInfo) {
        currentUser.refresh();
        userName.refresh();
        email.refresh();
        phoneNumber.refresh();
        userId.refresh();
      }

      safePrint('Emergency user data reset completed');
    }
  }

  /// NEW: Add method to verify data is actually cleared
  void verifyDataCleared() {
    safePrint('=== DATA CLEAR VERIFICATION ===');
    safePrint('userId: "${userId.value}" (should be empty)');
    safePrint('userName: "${userName.value}" (should be empty)');
    safePrint('email: "${email.value}" (should be empty)');
    safePrint('currentUser: ${currentUser.value} (should be null)');
    safePrint('==============================');
  }

  static Future<UserTable?> getUserById(String userId) async {
    try {
      return await UserTableAmplifyService.getUserById(userId);
    } catch (e) {
      safePrint('Error getting user by ID: $e');
      return null;
    }
  }

  // Getters for convenience
  bool get hasUserData => currentUser.value != null;
  bool get isUserComplete => hasUserData &&
      userName.value.isNotEmpty &&
      email.value.isNotEmpty;
  String get displayName => userName.value.isNotEmpty
      ? userName.value
      : 'User';
  bool get hasError => userError.value.isNotEmpty;
  bool get isReady => isInitialized.value && !hasError;
}