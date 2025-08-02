import 'dart:async';
import 'package:amplify_api/amplify_api.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import '../models/UserTable.dart';

class UserTableAmplifyService {
  // Private method using ModelIdentifier for direct gets
  static Future<UserTable?> _getUserById(String userId) async {
    try {
      safePrint('_getUserById called with ID: $userId');

      // Check if Amplify is properly configured
      if (!Amplify.isConfigured) {
        safePrint('ERROR: Amplify is not configured');
        throw Exception('Amplify is not configured');
      }

      // Check authentication session
      final session = await Amplify.Auth.fetchAuthSession();
      safePrint('Auth session isSignedIn: ${session.isSignedIn}');

      if (!session.isSignedIn) {
        safePrint('ERROR: User is not signed in');
        throw Exception('User is not signed in');
      }

      final modelId = UserTableModelIdentifier(id: userId);
      safePrint('Creating ModelQueries.get request...');

      final request = ModelQueries.get<UserTable>(
        UserTable.classType,
        modelId,
        authorizationMode: APIAuthorizationType.userPools,
      );

      safePrint('Executing GraphQL query...');
      final response = await Amplify.API.query(request: request).response;

      safePrint('GraphQL response received');
      safePrint('Has errors: ${response.hasErrors}');
      safePrint('Response data: ${response.data?.name ?? 'null'}');

      if (response.hasErrors) {
        safePrint("Get user errors: ${response.errors}");
        for (final error in response.errors) {
          safePrint('Error details: ${error.message}');
          safePrint('Error locations: ${error.locations}');
          safePrint('Error path: ${error.path}');
        }
        return null;
      }

      final user = response.data;
      safePrint('Final user result: ${user?.name ?? 'null'}');
      return user;
    } catch (e) {
      safePrint('Get user exception: $e');
      safePrint('Stack trace: ${StackTrace.current}');
      return null;
    }
  }

  /// Check if user has accepted the policy (optimized version)
  static Future<bool?> isPolicyAccepted(String userId) async {
    try {
      safePrint('isPolicyAccepted called for userId: $userId');
      final user = await _getUserById(userId);
      final policyStatus = user?.isPolicy;
      safePrint('Policy status for user $userId: $policyStatus');
      return policyStatus;
    } catch (e) {
      safePrint('Policy check exception: $e');
      return null;
    }
  }

  /// Get user by ID (ENHANCED: Try direct get first, fallback to list)
  static Future<UserTable?> getUserById(String userId) async {
    try {
      safePrint('getUserById called with ID: $userId');

      // First try the direct get method
      safePrint('Attempting direct get method...');
      final directResult = await _getUserById(userId);
      if (directResult != null) {
        safePrint('Direct get successful: ${directResult.name}');
        return directResult;
      }

      safePrint('Direct get returned null, trying list method...');

      // Fallback to list method
      final queryPredicate = UserTable.ID.eq(userId);
      final request = ModelQueries.list<UserTable>(
        UserTable.classType,
        limit: 1,
        where: queryPredicate,
        authorizationMode: APIAuthorizationType.userPools,
      );

      safePrint('Executing list query...');
      final response = await Amplify.API.query(request: request).response;

      safePrint('List query response received');
      safePrint('Has errors: ${response.hasErrors}');

      if (response.hasErrors) {
        safePrint("List user errors: ${response.errors}");
        for (final error in response.errors) {
          safePrint('List error details: ${error.message}');
        }
        return null;
      }

      // Check if items exist before accessing first
      final items = response.data?.items;
      safePrint('Items count: ${items?.length ?? 0}');

      if (items == null || items.isEmpty) {
        safePrint("No user found with ID: $userId");
        return null;
      }

      final user = items.first;
      safePrint('List method successful: ${user?.name ?? 'null'}');
      return user;
    } catch (e) {
      safePrint('getUserById exception: $e');
      safePrint('Stack trace: ${StackTrace.current}');
      return null;
    }
  }

  /// Enhanced method with retry logic for hot restart scenarios
  static Future<UserTable?> getUserByIdWithRetry(String userId, {int maxRetries = 3}) async {
    int retryCount = 0;

    while (retryCount < maxRetries) {
      try {
        safePrint('getUserByIdWithRetry attempt ${retryCount + 1} for userId: $userId');

        final user = await getUserById(userId);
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

  /// Update user policy acceptance status (IMPROVED: Better error handling)
  static Future<bool> updatePolicy(String userId) async {
    try {
      safePrint("Attempting to update policy for user: $userId");

      // Use the more efficient _getUserById method
      final user = await _getUserById(userId);
      if (user == null) {
        safePrint("User not found for policy update: $userId");
        return false;
      }

      safePrint("Found user: ${user.name}, current policy status: ${user.isPolicy}");

      final updatedUser = user.copyWith(isPolicy: true);
      final request = ModelMutations.update(
        updatedUser,
        authorizationMode: APIAuthorizationType.userPools,
      );
      final response = await Amplify.API.mutate(request: request).response;

      if (response.hasErrors) {
        safePrint("Update policy errors: ${response.errors}");
        return false;
      }

      safePrint("Policy update successful for user: $userId");
      return response.data != null;
    } catch (e) {
      safePrint('Update policy exception: $e');
      return false;
    }
  }

  /// Create a new user with enhanced logging
  static Future<UserTable?> createUser(UserTable user) async {
    try {
      safePrint('Creating user: ${user.name} with ID: ${user.id}');

      final request = ModelMutations.create(
        user,
        authorizationMode: APIAuthorizationType.userPools,
      );
      final response = await Amplify.API.mutate(request: request).response;

      if (response.hasErrors) {
        safePrint("Create user errors: ${response.errors}");
        for (final error in response.errors) {
          safePrint('Create error details: ${error.message}');
        }
        return null;
      }

      safePrint('User created successfully: ${response.data?.name}');
      return response.data;
    } catch (e) {
      safePrint('Create user exception: $e');
      return null;
    }
  }

  /// Update user information
  static Future<UserTable?> updateUser(UserTable user) async {
    try {
      safePrint('Updating user: ${user.name} with ID: ${user.id}');

      final request = ModelMutations.update(
        user,
        authorizationMode: APIAuthorizationType.userPools,
      );
      final response = await Amplify.API.mutate(request: request).response;

      if (response.hasErrors) {
        safePrint("Update user errors: ${response.errors}");
        return null;
      }
      return response.data;
    } catch (e) {
      safePrint('Update user exception: $e');
      return null;
    }
  }

  /// Delete user
  static Future<bool> deleteUser(String userId) async {
    try {
      final user = await getUserById(userId);
      if (user == null) return false;

      final request = ModelMutations.delete(
        user,
        authorizationMode: APIAuthorizationType.userPools,
      );
      final response = await Amplify.API.mutate(request: request).response;

      if (response.hasErrors) {
        safePrint("Delete user errors: ${response.errors}");
        return false;
      }
      return response.data != null;
    } catch (e) {
      safePrint('Delete user exception: $e');
      return false;
    }
  }

  /// Subscription for user updates
  static Stream<GraphQLResponse<UserTable>> userUpdatesSubscription(String userId) {
    safePrint('Setting up user subscription for: $userId');
    final queryPredicate = UserTable.ID.eq(userId);
    return Amplify.API.subscribe<UserTable>(
      ModelSubscriptions.onUpdate(
        UserTable.classType,
        authorizationMode: APIAuthorizationType.userPools,
        where: queryPredicate,
      ),
    );
  }

  /// Check if user exists with enhanced logging
  static Future<bool> userExists(String userId) async {
    try {
      safePrint('Checking if user exists: $userId');
      final user = await _getUserById(userId);
      final exists = user != null;
      safePrint('User exists result: $exists');
      return exists;
    } catch (e) {
      safePrint('User exists check exception: $e');
      return false;
    }
  }

  /// Get users by university
  static Future<List<UserTable>> getUsersByUniversity(String university) async {
    try {
      final queryPredicate = UserTable.UNIVERSITY.eq(university);
      final request = ModelQueries.list<UserTable>(
        UserTable.classType,
        where: queryPredicate,
        authorizationMode: APIAuthorizationType.userPools,
      );
      final response = await Amplify.API.query(request: request).response;

      if (response.hasErrors) {
        safePrint("University query errors: ${response.errors}");
        return [];
      }
      return response.data?.items.whereType<UserTable>().toList() ?? [];
    } catch (e) {
      safePrint('University query exception: $e');
      return [];
    }
  }

  /// Get users who haven't accepted policy
  static Future<List<UserTable>> getUsersWithoutPolicyAcceptance() async {
    try {
      final queryPredicate = UserTable.ISPOLICY.eq(false);
      final request = ModelQueries.list<UserTable>(
        UserTable.classType,
        where: queryPredicate,
        authorizationMode: APIAuthorizationType.userPools,
      );
      final response = await Amplify.API.query(request: request).response;

      if (response.hasErrors) {
        safePrint("Policy query errors: ${response.errors}");
        return [];
      }
      return response.data?.items.whereType<UserTable>().toList() ?? [];
    } catch (e) {
      safePrint('Policy query exception: $e');
      return [];
    }
  }

  /// Debug method to check Amplify configuration
  static Future<void> debugAmplifyStatus() async {
    try {
      safePrint('=== AMPLIFY DEBUG STATUS ===');
      safePrint('Amplify configured: ${Amplify.isConfigured}');

      if (Amplify.isConfigured) {
        final session = await Amplify.Auth.fetchAuthSession();
        safePrint('Auth session signed in: ${session.isSignedIn}');

        if (session.isSignedIn) {
          final attributes = await Amplify.Auth.fetchUserAttributes();
          final userId = attributes.firstWhere((attr) => attr.userAttributeKey.key == 'sub').value;
          safePrint('Current user ID: $userId');
        }
      }
      safePrint('===========================');
    } catch (e) {
      safePrint('Debug status error: $e');
    }
  }
}