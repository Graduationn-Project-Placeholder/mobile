import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/config/data_source.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../shared/models/alert.dart';
import '../../../../shared/models/complaint.dart';
import '../../../../shared/models/telemetry_reading.dart';
import '../../../../shared/services/demo_data_service.dart';

class EcoWattRepository {
  final SupabaseClient? _client;
  EcoWattRepository(this._client);

  bool get isLive => DataSourceConfig.authIsLive && _client != null;

  // --- Homes & Devices ---
  Future<List<Map<String, dynamic>>> fetchMyHomes() async {
    if (!isLive) {
      return [
        {
          'id': AppConstants.demoHomeId,
          'name': 'Main Apartment',
          'distribution_area': 'North Cairo',
          'billing_cycle_start_day': 1,
          'opening_kwh': 120.0,
          'monthly_goal_kwh': 450.0,
          'monthly_budget_egp': 650.0,
          'max_power_w': 15000,
        }
      ];
    }
    final rows = await _client!.from('homes').select().order('created_at');
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<Map<String, dynamic>> createHome({
    required String name,
    required String distributionArea,
    String? addressLine,
    int billingCycleStartDay = 1,
    double openingKwh = 0,
  }) async {
    if (!isLive) {
      return {
        'id': AppConstants.demoHomeId,
        'name': name,
        'distribution_area': distributionArea,
        'billing_cycle_start_day': billingCycleStartDay,
        'opening_kwh': openingKwh,
      };
    }
    final uid = _client!.auth.currentUser!.id;
    final res = await _client!.from('homes').insert({
      'owner_id': uid,
      'name': name,
      'address_line': addressLine,
      'distribution_area': distributionArea,
      'billing_cycle_start_day': billingCycleStartDay.clamp(1, 28),
      'opening_kwh': openingKwh,
    }).select().single();
    return Map<String, dynamic>.from(res);
  }

  Future<Map<String, dynamic>> pairDevice({required String homeId, required String name}) async {
    if (!isLive) {
      return {
        'device': {'id': AppConstants.demoDeviceId, 'name': name},
        'plaintext_token': 'ew_demo_one_time_token_123456',
        // Left empty on purpose: the setup Wi-Fi password is random per device and
        // is printed on the serial console, so the WIFI: QR label is made at assembly,
        // not in the app.
        'wifi_qr_payload': '',
      };
    }
    final res = await _client!.functions.invoke('admin-actions', body: {
      'action': 'pair_device',
      'home_id': homeId,
      'name': name,
    });
    return Map<String, dynamic>.from(res.data as Map);
  }

  // --- Live Status & Telemetry ---
  Stream<Map<String, dynamic>?> watchLiveStatus(String deviceId) {
    if (!isLive) {
      return Stream.periodic(const Duration(seconds: 2), (tick) {
        final watts = 680.0 + (tick % 5) * 45.0;
        return {
          'device_id': deviceId,
          'last_recorded_at': DateTime.now().toUtc().toIso8601String(),
          'active_power_w': watts,
          'voltage_v': 221.5,
          'power_factor': 0.91,
          'final_state': {
            'Fridge': {'state': 'ON', 'power_w': 140},
            'Kettle': {'state': 'OFF', 'power_w': 0},
            'Inverter AC': {'state': 'ON', 'power_w': (watts - 140).round()},
          },
        };
      });
    }
    return _client!
        .from('device_live_status')
        .stream(primaryKey: ['device_id'])
        .eq('device_id', deviceId)
        .map((rows) => rows.isEmpty ? null : rows.first);
  }

  Future<List<TelemetryReading>> fetchHistoryReadings({
    required String homeId,
    required Duration window,
  }) async {
    if (!isLive) {
      return DemoDataService.generateReadings(userId: 'demo', hours: window.inHours.clamp(1, 720));
    }
    final since = DateTime.now().toUtc().subtract(window).toIso8601String();
    final rows = await _client!
        .from('readings')
        .select()
        .eq('home_id', homeId)
        .gte('recorded_at', since)
        .order('recorded_at', ascending: false)
        .limit(1000);
    return (rows as List).map((raw) {
      final m = raw as Map<String, dynamic>;
      return TelemetryReading(
        id: m['id'] as String,
        deviceId: m['device_id'] as String,
        measuredAt: DateTime.parse(m['recorded_at'] as String),
        voltageVolts: (m['voltage_v'] as num?)?.toDouble(),
        powerWatts: (m['active_power_w'] as num?)?.toDouble(),
        dataQuality: 'live',
        status: 'ok',
        receivedAt: DateTime.parse(m['created_at'] as String),
      );
    }).toList().reversed.toList();
  }

  Future<Map<String, dynamic>> fetchCycleBill(String homeId) async {
    if (!isLive) {
      return {
        'total_kwh': 312.4,
        'bill_egp': 348.50,
        'metered_kwh': 192.4,
        'opening_applied_kwh': 120.0,
      };
    }
    final res = await _client!.rpc('calculate_home_cycle_bill_egp', params: {'p_home_id': homeId});
    final list = res as List;
    return list.isEmpty ? {'total_kwh': 0, 'bill_egp': 0} : Map<String, dynamic>.from(list.first as Map);
  }

  // --- Guided Setup / Calibration & One-Tap Labels ---
  Future<void> saveCalibratedAppliance({
    required String deviceId,
    required String homeId,
    required String name,
    required String kind,
    required String calibrationId,
    required List<Map<String, dynamic>> states,
  }) async {
    if (!isLive) return;
    await _client!.rpc('save_calibrated_appliance_with_points', params: {
      'p_device_id': deviceId,
      'p_home_id': homeId,
      'p_name': name,
      'p_kind': kind,
      'p_calibration_id': calibrationId,
      'p_states': states,
    });
  }

  Future<void> submitOneTapLabel({
    required String homeId,
    required String deviceId,
    required String applianceId,
    required bool isOn,
    String? stateLabel,
  }) async {
    if (!isLive) return;
    final uid = _client!.auth.currentUser!.id;
    await _client!.from('labels').insert({
      'home_id': homeId,
      'device_id': deviceId,
      'appliance_id': applianceId,
      'labelled_by': uid,
      'labelled_at': DateTime.now().toUtc().toIso8601String(),
      'is_on': isOn,
      'state_label': stateLabel,
    });
  }

  // --- Goals & Gamification ---
  Future<void> updateHomeGoal({required String homeId, required double goalKwh, required double budgetEgp}) async {
    if (!isLive) return;
    await _client!.from('homes').update({
      'monthly_goal_kwh': goalKwh,
      'monthly_budget_egp': budgetEgp,
    }).eq('id', homeId);
  }

  Future<Map<String, dynamic>> fetchGamificationSummary(String homeId) async {
    if (!isLive) {
      return {
        'user_points': 420,
        'household_points': 420,
        'streak_days': 6,
        'multiplier': 1.5,
        'leaderboard': [
          {'nickname': 'SolarFalcon', 'points': 610},
          {'nickname': 'NileSaver', 'points': 420},
          {'nickname': 'CairoEco', 'points': 315},
        ],
      };
    }
    final uid = _client!.auth.currentUser!.id;
    final pts = await _client!.from('points').select('user_id, points').eq('home_id', homeId);
    int userPts = 0;
    int homePts = 0;
    for (final p in (pts as List)) {
      final val = (p['points'] as num).toInt();
      homePts += val;
      if (p['user_id'] == uid) userPts += val;
    }
    final gam = await _client!.from('user_gamification').select().eq('user_id', uid).maybeSingle();
    return {
      'user_points': userPts,
      'household_points': homePts,
      'streak_days': gam?['current_streak'] ?? 0,
      'multiplier': gam?['streak_multiplier'] ?? 1.0,
      'leaderboard': [],
    };
  }

  // --- Complaints (User, Technician, Admin) ---
  Future<List<Complaint>> fetchComplaints() async {
    if (!isLive) return DemoDataService.generateComplaints('demo');
    final rows = await _client!.from('complaints').select().order('created_at', ascending: false);
    return (rows as List).map((raw) {
      final m = raw as Map<String, dynamic>;
      return Complaint(
        id: m['id'] as String,
        referenceNumber: (m['id'] as String).substring(0, 8).toUpperCase(),
        userId: m['raised_by'] as String,
        category: m['category'] as String,
        title: (m['category'] as String).replaceAll('_', ' ').toUpperCase(),
        description: m['description'] as String,
        status: m['status'] as String,
        createdAt: DateTime.parse(m['created_at'] as String),
        assignedAdminId: m['assigned_to'] as String?,
        residentVisibleResponse: m['technician_note'] as String?,
      );
    }).toList();
  }

  Future<void> submitComplaint({
    required String homeId,
    required String category,
    required String description,
    String? photoUrl,
  }) async {
    if (!isLive) return;
    final uid = _client!.auth.currentUser!.id;
    await _client!.from('complaints').insert({
      'home_id': homeId,
      'raised_by': uid,
      'category': category,
      'description': description,
      'photo_url': photoUrl,
    });
  }

  Future<void> assignComplaintToTechnician({required String complaintId, required String technicianId}) async {
    if (!isLive) return;
    await _client!.from('complaints').update({
      'status': AppConstants.statusInProgress,
      'assigned_to': technicianId,
    }).eq('id', complaintId);
  }

  Future<void> resolveComplaintAsTechnician({
    required String complaintId,
    required String finalStatus,
    required String technicianNote,
  }) async {
    if (!isLive) return;
    await _client!.from('complaints').update({
      'status': finalStatus,
      'technician_note': technicianNote,
    }).eq('id', complaintId);
  }

  // --- Tips: the experiment log the results section is built from ---
  Future<List<Map<String, dynamic>>> fetchTips(String homeId) async {
    if (!isLive) return [];
    final rows = await _client!
        .from('tips')
        .select()
        .eq('home_id', homeId)
        .order('shown_at', ascending: false)
        .limit(50);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  /// Records that the person acted on a tip and awards the tip points once.
  ///
  /// Tips are written by the server (the daily generate_tips pass), and the
  /// client cannot write the tips table: 003 revokes insert, update and delete
  /// from authenticated and anon. The award_tip_points function is the only
  /// path in, and it sets acted_on and acted_on_at itself, checks that the
  /// caller owns the home, and awards the point once per tip.
  Future<void> markTipActedOn(String tipId) async {
    if (!isLive) return;
    await _client!.rpc('award_tip_points', params: {'p_tip_id': tipId});
  }

  /// What the results section reports: tips given, tips acted on, and the kWh
  /// saved by the homes that acted.
  Future<Map<String, num>> tipResults(String homeId) async {
    if (!isLive) return {'given': 0, 'acted_on': 0, 'saved_kwh': 0};
    final rows = await _client!
        .from('tips')
        .select('acted_on, meter_result_kwh')
        .eq('home_id', homeId);
    final list = List<Map<String, dynamic>>.from(rows as List);
    final acted = list.where((r) => r['acted_on'] == true).toList();
    num saved = 0;
    for (final r in acted) {
      saved += (r['meter_result_kwh'] as num?) ?? 0;
    }
    return {'given': list.length, 'acted_on': acted.length, 'saved_kwh': saved};
  }

  // --- Alerts & Area Alerts ---
  Future<List<AppAlert>> fetchAlerts() async {
    if (!isLive) return DemoDataService.generateAlerts('demo');
    final rows = await _client!.from('notifications').select().order('created_at', ascending: false);
    return (rows as List).map((raw) {
      final m = raw as Map<String, dynamic>;
      return AppAlert(
        id: m['id'] as String,
        userId: m['user_id'] as String,
        type: m['kind'] as String,
        title: m['title'] as String,
        message: (m['body'] as String?) ?? '',
        createdAt: DateTime.parse(m['created_at'] as String),
        isRead: m['read_at'] != null,
        relatedEntityId: m['ref_id'] as String?,
      );
    }).toList();
  }

  /// Marks one of the person's own notifications read. 002 grants update on
  /// read_at only, so nothing else on the row can be changed from the app.
  Future<void> markNotificationRead(String notificationId) async {
    if (!isLive) return;
    await _client!.from('notifications').update({
      'read_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', notificationId);
  }

  Future<void> approveAreaAlert(String alertId) async {
    if (!isLive) return;
    await _client!.from('area_alerts').update({'status': 'approved'}).eq('id', alertId);
  }

  // --- History (doc: history comes from hourly_summaries, not raw readings) ---
  Future<List<Map<String, dynamic>>> fetchHourlySummaries({
    required String homeId,
    required int days,
  }) async {
    if (!isLive) return [];
    final since = DateTime.now().toUtc().subtract(Duration(days: days)).toIso8601String();
    final rows = await _client!
        .from('hourly_summaries')
        .select('hour_start, energy_kwh')
        .eq('home_id', homeId)
        .gte('hour_start', since)
        .order('hour_start');
    return List<Map<String, dynamic>>.from(rows as List);
  }

  // --- Devices and appliances (pairing, ground truth, calibration) ---
  Future<List<Map<String, dynamic>>> fetchDevices(String homeId) async {
    if (!isLive) {
      return [
        {'id': AppConstants.demoDeviceId, 'home_id': homeId, 'label': 'Demo meter'}
      ];
    }
    final rows = await _client!.from('devices').select().eq('home_id', homeId);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<List<Map<String, dynamic>>> fetchAppliances(String deviceId) async {
    if (!isLive) {
      return const [
        {'id': 'demo-app-1', 'name': 'Fridge'},
        {'id': 'demo-app-2', 'name': 'Kettle'},
      ];
    }
    final rows = await _client!
        .from('appliances')
        .select('id, name, kind, is_enabled')
        .eq('device_id', deviceId)
        .order('created_at');
    return List<Map<String, dynamic>>.from(rows as List);
  }

  // --- Home settings ---
  Future<void> updateHomeSettings({
    required String homeId,
    String? name,
    String? distributionArea,
    String? addressLine,
    int? billingCycleStartDay,
    double? maxPowerW,
  }) async {
    if (!isLive) return;
    final payload = <String, dynamic>{};
    if (name != null) payload['name'] = name;
    if (distributionArea != null) payload['distribution_area'] = distributionArea;
    if (addressLine != null) payload['address_line'] = addressLine;
    if (billingCycleStartDay != null) {
      payload['billing_cycle_start_day'] = billingCycleStartDay.clamp(1, 28);
    }
    if (maxPowerW != null) payload['max_power_w'] = maxPowerW;
    if (payload.isEmpty) return;
    await _client!.from('homes').update(payload).eq('id', homeId);
  }

  /// Records the opening meter reading. opening_kwh_recorded_at marks which
  /// cycle the reading belongs to; the bill only applies it inside that cycle.
  Future<void> recordOpeningKwh({required String homeId, required double openingKwh}) async {
    if (!isLive) return;
    await _client!.from('homes').update({
      'opening_kwh': openingKwh,
      'opening_kwh_recorded_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', homeId);
  }

  // --- Rewards (real tables) ---
  Future<Map<String, dynamic>> fetchRewardsSummary() async {
    if (!isLive) {
      return {
        'level_name': 'Saver',
        'badges': ['first_steps', 'streak_7'],
        'rewards': const [],
      };
    }
    final uid = _client!.auth.currentUser!.id;
    final gam = await _client!
        .from('user_gamification')
        .select('level_id, levels(name)')
        .eq('user_id', uid)
        .maybeSingle();
    final badgeRows = await _client!
        .from('user_badges')
        .select('badge_catalogue(code)')
        .eq('user_id', uid);
    final rewards = await _client!
        .from('partner_rewards')
        .select('id, title, description, points_cost, is_active')
        .eq('is_active', true);
    return {
      'level_name': gam?['levels']?['name'] ?? 'Starter',
      'badges': [
        for (final b in (badgeRows as List))
          (b['badge_catalogue'] as Map?)?['code'] ?? ''
      ],
      'rewards': List<Map<String, dynamic>>.from(rewards as List),
    };
  }

  // --- Ground truth (milestone 1: no accuracy number without it) ---
  Future<void> logGroundTruthEvent({
    required String deviceId,
    required String applianceId,
    required String action,
    required DateTime clientTimestamp,
  }) async {
    if (!isLive) return;
    await _client!.from('ground_truth_events').insert({
      'device_id': deviceId,
      'appliance_id': applianceId,
      'action': action,
      'client_timestamp': clientTimestamp.toUtc().toIso8601String(),
      'synced_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> fetchGroundTruthEvents({required String deviceId}) async {
    if (!isLive) return [];
    final rows = await _client!
        .from('ground_truth_events')
        .select('appliance_id, action, client_timestamp')
        .eq('device_id', deviceId)
        .order('client_timestamp', ascending: false)
        .limit(200);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  // --- Technician jobs (assigned complaints; Phase B policies allow the read) ---
  Future<List<Map<String, dynamic>>> fetchTechnicianJobs() async {
    if (!isLive) return [];
    final uid = _client!.auth.currentUser!.id;
    final rows = await _client!
        .from('complaints')
        .select('id, category, description, status, technician_note, created_at, homes(distribution_area)')
        .eq('assigned_to', uid)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows as List);
  }
}
