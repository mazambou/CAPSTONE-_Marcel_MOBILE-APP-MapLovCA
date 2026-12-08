import 'package:intl/intl.dart';

import '../config/commercial_catalog.dart';

enum BillingProductKind {
  superLikes,
  boost,
  countryPass,
  internationalPass,
  subscription,
  unknown,
}

enum SubscriptionOrigin { welcomeOffer, administrative, paid, none }

class BillingProductPresentation {
  const BillingProductPresentation(this.id, {this.tier});
  final String id;
  final String? tier;

  CommercialOffer? get offer => CommercialCatalog.offers
      .where(
        (item) =>
            item.playProductId == id ||
            item.id == id ||
            item.legacyIds.contains(id),
      )
      .firstOrNull;
  BillingProductKind get kind {
    if (offer?.tier != null ||
        const {'plus', 'vip', 'elite', 'platinum'}.contains(tier) ||
        const {
          'maplov_plus_monthly',
          'maplov_elite_monthly',
          'maplov_vip_monthly',
        }.contains(id)) {
      return BillingProductKind.subscription;
    }
    if (id.contains('super_likes')) return BillingProductKind.superLikes;
    if (id.contains('boost')) return BillingProductKind.boost;
    if (id.contains('international_pass')) {
      return BillingProductKind.internationalPass;
    }
    if (id.contains('country_pass')) return BillingProductKind.countryPass;
    return BillingProductKind.unknown;
  }

  String label(bool french) => switch (kind) {
    BillingProductKind.superLikes => 'Super Likes',
    BillingProductKind.boost => 'Boost',
    BillingProductKind.countryPass => french ? 'Pass national' : 'Country Pass',
    BillingProductKind.internationalPass =>
      french ? 'Pass international' : 'International Pass',
    BillingProductKind.subscription => switch (tier ??
        offer?.tier?.name ??
        id) {
      'plus' || 'maplov_plus_monthly' => 'Plus',
      'vip' ||
      'elite' ||
      'maplov_elite_monthly' ||
      'maplov_vip_monthly' => 'VIP',
      'platinum' => 'Platinum',
      _ => french ? 'Abonnement' : 'Membership',
    },
    BillingProductKind.unknown => french ? 'Achat' : 'Purchase',
  };

  String offerLabel(bool french) {
    if (kind == BillingProductKind.superLikes && offer?.quantity != null) {
      return '${offer!.quantity} Super Likes';
    }
    if (offer?.durationSeconds != null) {
      return '${label(french)} · ${billingDuration(offer!.durationSeconds!, french)}';
    }
    return label(french);
  }
}

SubscriptionOrigin subscriptionOrigin({
  String? provider,
  required String tier,
  bool promotional = false,
  Map<String, dynamic> metadata = const {},
}) {
  if (const {
    'google',
    'apple',
    'stripe',
    'paypal',
    'flutterwave',
  }.contains(provider)) {
    return SubscriptionOrigin.paid;
  }
  const welcomeTags = {
    'founding_vip_first_1000',
    'founding_vip_1000',
    'founding_vip_promotion',
    'welcome_vip_first_1000',
  };
  final tagged = [
    'purpose',
    'source',
    'promotion_key',
  ].any((key) => welcomeTags.contains(metadata[key]));
  if (promotional || tagged) return SubscriptionOrigin.welcomeOffer;
  if (provider == 'manual' && tier != 'free') {
    return SubscriptionOrigin.administrative;
  }
  return SubscriptionOrigin.none;
}

class BillingPurchaseSummary {
  const BillingPurchaseSummary({
    required this.productId,
    this.tier,
    this.grantedUnits,
    this.durationSeconds,
    this.balance,
    this.startsAt,
    this.expiresAt,
    this.country,
    this.autoRenew,
    this.months,
  });
  final String productId;
  final String? tier;
  final int? grantedUnits;
  final int? durationSeconds;
  final int? balance;
  final DateTime? startsAt;
  final DateTime? expiresAt;
  final String? country;
  final bool? autoRenew;
  final int? months;
  BillingProductPresentation get product =>
      BillingProductPresentation(productId, tier: tier);

  String headline(bool french) {
    if (product.kind == BillingProductKind.superLikes && grantedUnits != null) {
      return '+$grantedUnits Super Likes';
    }
    return product.label(french);
  }

  String message(bool french) => switch (product.kind) {
    BillingProductKind.superLikes =>
      french
          ? 'Vos Super Likes ont été ajoutés à votre compte.'
          : 'Your Super Likes have been added to your account.',
    BillingProductKind.boost =>
      french
          ? 'Votre Boost est enregistré sur votre compte.'
          : 'Your Boost has been saved to your account.',
    BillingProductKind.countryPass =>
      french
          ? 'Votre Pass national est disponible sur votre compte.'
          : 'Your Country Pass is available on your account.',
    BillingProductKind.internationalPass =>
      french
          ? 'Votre Pass international est disponible sur votre compte.'
          : 'Your International Pass is available on your account.',
    BillingProductKind.subscription =>
      french
          ? 'Les avantages de votre abonnement sont actifs sur ce compte.'
          : 'Your membership benefits are active on this account.',
    BillingProductKind.unknown =>
      french
          ? 'Votre achat a été confirmé.'
          : 'Your purchase has been confirmed.',
  };
}

List<CommercialOffer> billingOffersForMode(
  Iterable<CommercialOffer> offers,
  CommercialRenewal mode,
  CommercialTier tier,
) =>
    offers.where((o) => o.renewal == mode && o.tier == tier).toList()
      ..sort((a, b) => (a.months ?? 0).compareTo(b.months ?? 0));

bool billingOfferNeedsWarning(String existingTier, CommercialTier? proposed) {
  const rank = {'free': 0, 'plus': 1, 'vip': 2, 'elite': 2, 'platinum': 3};
  return proposed != null &&
      (rank[existingTier] ?? 0) >= (rank[proposed.name] ?? 0);
}

String billingDuration(int seconds, bool french) {
  if (seconds % 86400 == 0) {
    final days = seconds ~/ 86400;
    return '$days ${french ? (days == 1 ? 'jour' : 'jours') : (days == 1 ? 'day' : 'days')}';
  }
  if (seconds % 3600 == 0) {
    final hours = seconds ~/ 3600;
    return '$hours ${french ? (hours == 1 ? 'heure' : 'heures') : (hours == 1 ? 'hour' : 'hours')}';
  }
  return '${seconds ~/ 60} min';
}

String billingProvider(String? provider, bool french) => switch (provider) {
  'google' => 'Google Play',
  'apple' => 'App Store',
  'stripe' => 'Stripe',
  'paypal' => 'PayPal',
  'flutterwave' => 'Flutterwave',
  'manual' => french ? 'Attribution manuelle' : 'Manual grant',
  _ => french ? 'Non précisé' : 'Not specified',
};

String billingStatus(String? status, bool french) {
  const names = {
    'active': ['Active', 'Actif'],
    'available': ['Available', 'Disponible'],
    'suspended': ['Suspended', 'Suspendu'],
    'revoked': ['Revoked', 'Révoqué'],
    'cancelled': ['Cancelled', 'Résilié'],
    'expired': ['Expired', 'Expiré'],
    'pending': ['Pending', 'En attente'],
    'past_due': ['Payment issue', 'Incident de paiement'],
    'refunded': ['Refunded', 'Remboursé'],
    'purchase': ['Purchase', 'Achat'],
    'renewal': ['Renewal', 'Renouvellement'],
    'refund': ['Refund', 'Remboursement'],
    'cancellation': ['Cancellation', 'Résiliation'],
    'expiration': ['Expiration', 'Expiration'],
    'recovery': ['Recovery', 'Rétablissement'],
    'plan_change': ['Plan change', 'Changement de forfait'],
    'grant': ['Grant', 'Attribution'],
    'completed': ['Completed', 'Terminé'],
    'failed': ['Failed', 'Échec'],
    'paid': ['Paid', 'Payé'],
  };
  return names[status]?[french ? 1 : 0] ??
      (french ? 'Non précisé' : 'Not specified');
}

/// Display only verified provider values; never substitute catalogue prices.
String? verifiedBillingAmount(Map<String, dynamic> transaction, String locale) {
  final money = transaction['verified_total'];
  if (money is Map) {
    final currency = money['currencyCode'];
    final units = double.tryParse('${money['units']}');
    final nanos = money['nanos'];
    if (currency is String && units != null && nanos is num) {
      return NumberFormat.currency(
        locale: locale,
        name: currency,
      ).format(units + nanos / 1000000000);
    }
  }
  if (transaction['provider'] == 'google') return null;
  final amount = transaction['amount_minor'];
  final currency = transaction['currency_code'];
  if (amount is! num || currency is! String || currency.isEmpty) return null;
  final format = NumberFormat.currency(locale: locale, name: currency);
  final decimals = format.decimalDigits ?? 2;
  var divisor = 1;
  for (var i = 0; i < decimals; i++) {
    divisor *= 10;
  }
  return format.format(amount / divisor);
}
