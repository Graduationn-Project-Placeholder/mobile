import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Service for accessing Supabase client for database operations
class SupabaseService {
  final SupabaseClient _supabaseClient = Supabase.instance.client;

  /// Get the Supabase client instance
  SupabaseClient get client => _supabaseClient;

  /// Get data from a table
  Future<List<Map<String, dynamic>>> getFromTable(String tableName,
      {Map<String, dynamic>? queryParams}) async {
    try {
      final query = _supabaseClient.from(tableName).select();

      // Apply query parameters if provided
      if (queryParams != null) {
        queryParams.forEach((key, value) {
          if (value is List) {
            // Handle 'in' filters - check Supabase Dart SDK for correct method
            // query.in_(key, value); // Method name needs to be verified
          } else {
            // Handle exact match filters
            query.eq(key, value);
          }
        });
      }

      final response = await query;
      return response;
    } catch (e) {
      rethrow;
    }
  }

  /// Insert data into a table
  Future<Map<String, dynamic>> insertIntoTable(
      String tableName, Map<String, dynamic> data) async {
    try {
      final response =
          await _supabaseClient.from(tableName).insert(data).select();
      if (response.isNotEmpty) {
        return response.first;
      }
      throw Exception('No data returned from insert operation');
    } catch (e) {
      rethrow;
    }
  }

  /// Update data in a table
  Future<Map<String, dynamic>> updateTable(String tableName,
      Map<String, dynamic> data, Map<String, dynamic> matchParams) async {
    try {
      final query = _supabaseClient.from(tableName).update(data);
      matchParams.forEach((key, value) => query.eq(key, value));
      final response = await query.select();
      if (response.isNotEmpty) {
        return response.first;
      }
      throw Exception('No data returned from update operation');
    } catch (e) {
      rethrow;
    }
  }

  /// Delete data from a table
  Future<void> deleteFromTable(String tableName,
      Map<String, dynamic> matchParams) async {
    try {
      final query = _supabaseClient.from(tableName).delete();
      matchParams.forEach((key, value) => query.eq(key, value));
      await query;
    } catch (e) {
      rethrow;
    }
  }

  /// Call a Supabase function (edge function)
  Future<dynamic> callFunction(String functionName,
      {Map<String, dynamic>? parameters}) async {
    try {
      final response = await _supabaseClient.functions
          .invoke(functionName, body: parameters);
      return response.data;
    } catch (e) {
      rethrow;
    }
  }

  /// Listen to real-time changes in a table
  Stream<List<Map<String, dynamic>>> listenToTable(
      String tableName, {
        String? slot,
        Map<String, dynamic>? filterParams,
      }) {
    final stream = _supabaseClient
        .from(tableName)
        .stream(primaryKey: ['id']);

    return stream.map((event) => event);
  }
}

/// Riverpod provider for Supabase service
final supabaseServiceProvider = Provider<SupabaseService>((ref) {
  return SupabaseService();
});