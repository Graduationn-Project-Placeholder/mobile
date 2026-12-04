import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/config/app_config.dart';
import '../../../complaints/data/repositories/complaints_repository.dart';
import '../../data/repositories/live_telemetry_repository.dart';

SupabaseClient? _optionalSupabaseClient() {
  if (!AppConfig.hasSupabaseConfig) return null;
  try {
    return Supabase.instance.client;
  } catch (_) {
    return null;
  }
}

final ecoWattRepositoryProvider = Provider<EcoWattRepository>((ref) {
  return EcoWattRepository(_optionalSupabaseClient());
});

final complaintsRepositoryProvider = Provider<ComplaintsRepository>((ref) {
  return ComplaintsRepository(_optionalSupabaseClient());
});
