import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/supabase_config.dart';
import '../config/billing_test_config.dart';
import 'native_billing_controller.dart';

class PremiumProductIds {
  const PremiumProductIds._();
  // Keep Apple/Stripe/legacy receipts compatible. Android uses the official
  // product AND base-plan identifiers through NativeStoreOffer instead.
  static const plusMonthly = 'maplov_plus_monthly';
  static const eliteMonthly = 'maplov_elite_monthly';
  static const vipMonthly = 'maplov_vip_monthly';
  static const plus = 'maplov_premium_plus';
  static const vip = 'maplov_premium_vip';
  static const platinum = 'maplov_platinum';
  static const all = {plusMonthly, eliteMonthly};
}

class PurchaseService extends NativeBillingController {
  PurchaseService._()
    : super(
        android: !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
        web: kIsWeb,
        googlePurchasesEnabled: const bool.fromEnvironment(
          'GOOGLE_PLAY_PURCHASES_ENABLED',
          defaultValue: false,
        ),
        userId: () => SupabaseConfig.client?.auth.currentUser?.id,
        googlePurchaseAccess: () async {
          final client = SupabaseConfig.client;
          if (client?.auth.currentUser == null) return false;
          final response = await client!.functions.invoke(
            'google-play-test-access',
          );
          if (response.status != 200 || response.data is! Map) return false;
          return BillingTestConfig.enabled
              ? response.data['allowed'] == true
              : response.data['commercialEnabled'] == true;
        },
        verify: (receipt) async {
          final client = SupabaseConfig.client;
          if (client?.auth.currentUser == null) {
            throw StateError('AUTHENTICATION_REQUIRED');
          }
          final response = await client!.functions.invoke(
            'verify-store-purchase',
            body: receipt,
          );
          if (response.status < 200 ||
              response.status >= 300 ||
              response.data is! Map) {
            throw StateError('VERIFICATION_FAILED');
          }
          return Map<String, dynamic>.from(response.data as Map);
        },
        registerGoogleIdentity: () async {
          final client = SupabaseConfig.client;
          if (client?.auth.currentUser == null) {
            throw StateError('AUTHENTICATION_REQUIRED');
          }
          return await client!.rpc('register_my_google_billing_identity')
              as String;
        },
        googleBasePlan: (hash) async {
          final client = SupabaseConfig.client;
          if (client?.auth.currentUser == null) return null;
          final rows = await client!
              .from('subscriptions')
              .select('receipt_metadata')
              .eq('user_id', client.auth.currentUser!.id)
              .eq('provider', 'google')
              .eq('external_subscription_id', 'gplay:$hash')
              .limit(1);
          return rows.isEmpty
              ? null
              : (rows.first['receipt_metadata'] as Map?)?['base_plan_id']
                    as String?;
        },
        canStartMembership: () async {
          final client = SupabaseConfig.client;
          if (client?.auth.currentUser == null) return false;
          final rows = await client!
              .from('subscriptions')
              .select('provider,current_period_end,status')
              .eq('user_id', client.auth.currentUser!.id)
              .inFilter('provider', [
                'apple',
                'stripe',
                'paypal',
                'flutterwave',
              ])
              .inFilter('status', ['active', 'cancelled']);
          return !rows.any((row) {
            final end = DateTime.tryParse(
              row['current_period_end'] as String? ?? '',
            );
            return end == null || end.isAfter(DateTime.now());
          });
        },
      );
  static final instance = PurchaseService._();

  @override
  Future<void> initialize() async {
    if (SupabaseConfig.forceUiOnlyForTesting) return;
    await super.initialize();
  }

  Future<bool> openSubscriptionManagement() async {
    final uri = switch (defaultTargetPlatform) {
      TargetPlatform.android => Uri.parse(
        'https://play.google.com/store/account/subscriptions?package=ca.maplov.app',
      ),
      TargetPlatform.iOS => Uri.parse(
        'https://apps.apple.com/account/subscriptions',
      ),
      _ => null,
    };
    return uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
