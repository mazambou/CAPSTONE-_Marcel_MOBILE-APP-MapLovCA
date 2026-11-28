import 'dart:convert';
import 'dart:io';

import 'package:maplove/config/commercial_catalog.dart';

/// Offline only: no credentials, network access or provider writes.
void main(List<String> arguments) {
  if (arguments.any((value) => value != '--stripe-drafts')) {
    stderr.writeln(
      'Usage: dart run tool/preview_commercial_catalog.dart [--stripe-drafts]',
    );
    exitCode = 64;
    return;
  }
  final offers = CommercialCatalog.offers;
  final result = <String, Object>{
    'catalog_version': CommercialCatalog.version,
    'status': 'staged_not_connected_to_checkout',
    'subscription_plans': offers.where((offer) => offer.tier != null).length,
    'one_time_products': offers.where((offer) => offer.tier == null).length,
    'offers': [
      for (final offer in offers)
        {
          'offer_id': offer.id,
          'play_product_id': offer.playProductId,
          if (offer.playBasePlanId != null)
            'play_base_plan_id': offer.playBasePlanId,
          if (offer.playPurchaseOptionId != null)
            'play_purchase_option_id': offer.playPurchaseOptionId,
          'cad_minor': offer.cadMinor,
          'xaf_minor': offer.xafMinor,
          'legacy_ids': offer.legacyIds,
          if (arguments.contains('--stripe-drafts'))
            'stripe_price_drafts': [
              for (final currency in CommercialCurrency.values)
                offer.stripePriceDraft(currency),
            ],
        },
    ],
  };
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
}
