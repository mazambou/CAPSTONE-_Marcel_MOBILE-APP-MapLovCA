import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../config/supabase_config.dart';

/// Best-effort usage counters. A missing analytics migration never blocks the app.
class UsageAnalyticsService {
  UsageAnalyticsService._();
  static final instance = UsageAnalyticsService._();
  static const _installationKey = 'maplov_analytics_installation_id';
  static const _recordedKey = 'maplov_analytics_first_open_recorded';

  String? _sessionId;
  bool _foreground = false;
  int _generation = 0;

  Future<void> recordFirstOpen() async {
    final client = SupabaseConfig.client;
    if (client == null) return;
    try {
      final preferences = await SharedPreferences.getInstance();
      if (preferences.getBool(_recordedKey) == true) return;
      var installationId = preferences.getString(_installationKey);
      if (installationId == null) {
        installationId = const Uuid().v4();
        await preferences.setString(_installationKey, installationId);
      }
      final platform = kIsWeb
          ? 'web'
          : switch (defaultTargetPlatform) {
              TargetPlatform.android => 'android',
              TargetPlatform.iOS => 'ios',
              _ => 'other',
            };
      await client.rpc(
        'record_app_first_open',
        params: {
          'installation_id_value': installationId,
          'platform_value': platform,
        },
      );
      await preferences.setBool(_recordedKey, true);
    } catch (_) {
      // Retry on the next launch; signup and login must not depend on analytics.
    }
  }

  void start() {
    final client = SupabaseConfig.client;
    if (client?.auth.currentUser == null) return;
    if (_foreground) return;
    _foreground = true;
    final generation = ++_generation;
    unawaited(() async {
      try {
        final id = await client!.rpc('begin_app_usage_session') as String;
        if (_foreground && generation == _generation) {
          _sessionId = id;
        } else {
          await client.rpc(
            'touch_app_usage_session',
            params: {'session_id_value': id, 'end_session': true},
          );
        }
      } catch (_) {
        // Usage analytics is optional when offline or before migration.
      }
    }());
  }

  void heartbeat() {
    final id = _sessionId;
    if (!_foreground || id == null) return;
    unawaited(_touch(id, false));
  }

  void stop() {
    _foreground = false;
    ++_generation;
    final id = _sessionId;
    _sessionId = null;
    if (id != null) unawaited(_touch(id, true));
  }

  Future<void> _touch(String id, bool end) async {
    try {
      await SupabaseConfig.client?.rpc(
        'touch_app_usage_session',
        params: {'session_id_value': id, 'end_session': end},
      );
    } catch (_) {
      // Last successful heartbeat remains the session end when offline.
    }
  }
}
