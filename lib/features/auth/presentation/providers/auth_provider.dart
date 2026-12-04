import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../shared/models/user_profile.dart';
import '../../data/repositories/auth_repository.dart';

final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  if (!AppConfig.hasSupabaseConfig) return null;
  try {
    return Supabase.instance.client;
  } catch (_) {
    return null;
  }
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return AuthRepository(client: client);
});

/// Current authenticated user profile (null if logged out).
final authStateProvider =
    StateNotifierProvider<AuthNotifier, AsyncValue<UserProfile?>>((ref) {
  final repo = ref.watch(authRepositoryProvider);
  return AuthNotifier(repo);
});

class AuthNotifier extends StateNotifier<AsyncValue<UserProfile?>> {
  final AuthRepository _repo;
  bool _busy = false;

  AuthNotifier(this._repo) : super(const AsyncValue.loading()) {
    _restore();
  }

  Future<void> _restore() async {
    try {
      if (!_repo.isConfigured) {
        // Stay logged out in demo until user explicitly logs in
        state = const AsyncValue.data(null);
        return;
      }
      final profile = await _repo.restoreSession();
      state = AsyncValue.data(profile);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    if (_busy) return;
    _busy = true;
    state = const AsyncValue.loading();
    try {
      final profile = await _repo.signIn(email: email, password: password);
      state = AsyncValue.data(profile);
    } on AppException catch (e, st) {
      state = AsyncValue.error(e, st);
    } catch (e, st) {
      state = AsyncValue.error(AppAuthException(e.toString()), st);
    } finally {
      _busy = false;
    }
  }

  Future<void> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async {
    if (_busy) return;
    _busy = true;
    state = const AsyncValue.loading();
    try {
      final profile = await _repo.signUp(
        email: email,
        password: password,
        fullName: fullName,
      );
      state = AsyncValue.data(profile);
    } on AppException catch (e, st) {
      state = AsyncValue.error(e, st);
    } catch (e, st) {
      state = AsyncValue.error(AppAuthException(e.toString()), st);
    } finally {
      _busy = false;
    }
  }

  Future<void> signOut() async {
    await _repo.signOut();
    state = const AsyncValue.data(null);
  }

  Future<void> resetPassword(String email) async {
    await _repo.resetPassword(email);
  }

  Future<void> updateProfile({String? fullName}) async {
    final current = state.valueOrNull;
    if (current == null) return;
    try {
      final updated = await _repo.updateProfile(
        userId: current.id,
        fullName: fullName,
      );
      state = AsyncValue.data(updated);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }
}
