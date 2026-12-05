import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../shared/models/user_profile.dart';

class AuthRepository {
  final SupabaseClient? _client;
  AuthRepository({SupabaseClient? client}) : _client = client;

  bool get isConfigured => AppConfig.hasSupabaseConfig && _client != null;

  UserProfile _mapUser(User user) {
    final appRole = (user.appMetadata['role'] as String?) ?? AppConstants.roleUser;
    final name = (user.userMetadata?['full_name'] as String?) ?? user.email?.split('@').first;
    return UserProfile(
      id: user.id,
      email: user.email ?? '',
      fullName: name,
      role: appRole,
      createdAt: DateTime.tryParse(user.createdAt) ?? DateTime.now(),
    );
  }

  Future<UserProfile?> restoreSession() async {
    if (!isConfigured) return null;
    final user = _client!.auth.currentUser;
    if (user == null) return null;
    return _mapUser(user);
  }

  Future<UserProfile> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async {
    if (!isConfigured) {
      return UserProfile(
        id: 'demo-user-${email.hashCode}',
        email: email,
        fullName: fullName,
        role: AppConstants.roleUser,
        createdAt: DateTime.now(),
      );
    }
    final res = await _client!.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'full_name': fullName.trim()},
    );
    if (res.user == null) throw const AppAuthException('Sign-up failed');
    return _mapUser(res.user!);
  }

  Future<UserProfile> signIn({
    required String email,
    required String password,
  }) async {
    if (!isConfigured) {
      final lower = email.trim().toLowerCase();
      if (AppConfig.hasDemoAdmin &&
          lower == AppConfig.demoAdminEmail.trim().toLowerCase() &&
          password == AppConfig.demoAdminPassword) {
        return UserProfile(
          id: 'demo-admin',
          email: email,
          fullName: 'App Admin',
          role: AppConstants.roleAdmin,
          createdAt: DateTime.now(),
        );
      }
      if (lower == 'tech@ecowatt.demo') {
        return UserProfile(
          id: 'demo-tech',
          email: email,
          fullName: 'Field Technician',
          role: AppConstants.roleTechnician,
          createdAt: DateTime.now(),
        );
      }
      return UserProfile(
        id: 'demo-user-${email.hashCode}',
        email: email,
        fullName: 'Home Owner',
        role: AppConstants.roleUser,
        createdAt: DateTime.now(),
      );
    }
    final res = await _client!.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    if (res.user == null) throw const AppAuthException('Invalid credentials');
    return _mapUser(res.user!);
  }

  Future<void> signOut() async {
    if (isConfigured) await _client!.auth.signOut();
  }

  Future<void> resetPassword(String email) async {
    if (!isConfigured) return;
    await _client!.auth.resetPasswordForEmail(email.trim());
  }

  Future<UserProfile> updateProfile({required String userId, String? fullName}) async {
    if (!isConfigured) {
      return UserProfile(
        id: userId,
        email: 'demo@ecowatt.local',
        fullName: fullName,
        role: AppConstants.roleUser,
        createdAt: DateTime.now(),
      );
    }
    final res = await _client!.auth.updateUser(
      UserAttributes(data: {'full_name': fullName?.trim()}),
    );
    return _mapUser(res.user!);
  }
}
