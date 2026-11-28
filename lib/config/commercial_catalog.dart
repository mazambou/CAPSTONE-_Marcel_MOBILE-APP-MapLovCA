/// Commercial identifiers used by Android base-plan selection and the offline
/// Stripe draft. Google purchases remain disabled by default at build time.
/// Reference amounts are planning data, never native-store display prices.
library;

enum CommercialTier { free, plus, vip, platinum }

enum CommercialRenewal { automatic, prepaid, oneTime }

enum CommercialCurrency {
  cad('CAD', 2),
  xaf('XAF', 0);

  const CommercialCurrency(this.code, this.decimals);
  final String code;
  final int decimals;
}

class CommercialOffer {
  const CommercialOffer({
    required this.id,
    required this.playProductId,
    required this.renewal,
    required this.cadMinor,
    required this.xafMinor,
    this.playBasePlanId,
    this.playPurchaseOptionId,
    this.tier,
    this.months,
    this.durationSeconds,
    this.quantity,
    this.legacyIds = const [],
  });

  final String id;
  final String playProductId;
  final String? playBasePlanId;
  final String? playPurchaseOptionId;
  final CommercialRenewal renewal;
  final CommercialTier? tier;
  final int? months;
  final int? durationSeconds;
  final int? quantity;
  final int cadMinor;
  final int xafMinor;
  final List<String> legacyIds;

  int amountMinor(CommercialCurrency currency) =>
      currency == CommercialCurrency.cad ? cadMinor : xafMinor;

  /// New namespace avoids taking over existing production lookup keys.
  String stripeLookupKey(CommercialCurrency currency) =>
      'maplov_v2_${id}_${currency.code.toLowerCase()}';

  /// Offline request specification, not a purchase or an entitlement grant.
  /// Prepaid membership uses a one-time Price plus calendar-month metadata;
  /// its future webhook must grant membership, not consumable credits.
  Map<String, Object> stripePriceDraft(CommercialCurrency currency) => {
    'currency': currency.code.toLowerCase(),
    'unit_amount': amountMinor(currency),
    'lookup_key': stripeLookupKey(currency),
    'metadata': {
      'catalog_version': '2',
      'offer_id': id,
      'play_product_id': playProductId,
      'renewal': renewal.name,
      if (tier != null) 'tier': tier!.name,
      if (months != null) 'membership_months': '$months',
      if (durationSeconds != null) 'duration_seconds': '$durationSeconds',
      if (quantity != null) 'quantity': '$quantity',
    },
    if (renewal == CommercialRenewal.automatic)
      'recurring': {'interval': 'month', 'interval_count': months!},
  };
}

class CommercialCatalog {
  const CommercialCatalog._();
  static const version = 2;

  static final List<CommercialOffer> offers = List.unmodifiable([
    ..._membershipOffers(CommercialTier.plus, 'maplov_premium_plus', const [
      (1, 'monthly', 1299, 5000),
      (3, 'quarterly', 3499, 13500),
      (6, 'semiannual', 5999, 23000),
      (12, 'yearly', 9999, 30000),
    ]),
    ..._membershipOffers(CommercialTier.vip, 'maplov_premium_vip', const [
      (1, 'monthly', 1999, 8000),
      (3, 'quarterly', 5499, 19900),
      (6, 'semiannual', 8999, 30000),
      (12, 'yearly', 14999, 40000),
    ]),
    ..._membershipOffers(CommercialTier.platinum, 'maplov_platinum', const [
      (1, 'monthly', 2999, 10000),
      (3, 'quarterly', 7999, 25000),
      (6, 'semiannual', 13999, 35000),
      (12, 'yearly', 22999, 45000),
    ]),
    ..._extrasOffers,
  ]);

  static Iterable<CommercialOffer> _membershipOffers(
    CommercialTier tier,
    String productId,
    List<(int, String, int, int)> prices,
  ) sync* {
    for (final renewal in [
      CommercialRenewal.automatic,
      CommercialRenewal.prepaid,
    ]) {
      for (final (months, period, cad, xaf) in prices) {
        final basePlanId = renewal == CommercialRenewal.automatic
            ? '${tier.name}-$period'
            : '${tier.name}-prepaid-${months}m';
        yield CommercialOffer(
          id: basePlanId,
          playProductId: productId,
          playBasePlanId: basePlanId,
          renewal: renewal,
          tier: tier,
          months: months,
          cadMinor: cad,
          xafMinor: xaf,
        );
      }
    }
  }

  static const _extras = [
    ('boost_30min', 'boost-30min', 299, 500, 1800, null, 'maplov_boost_30m'),
    ('boost_3h', 'boost-3h', 499, 1000, 10800, null, 'maplov_boost_3h'),
    ('boost_24h', 'boost-24h', 799, 2000, 86400, null, 'maplov_boost_24h'),
    (
      'country_pass_24h',
      'country-pass-24h',
      299,
      1000,
      86400,
      null,
      'maplov_country_pass_24h',
    ),
    (
      'country_pass_7d',
      'country-pass-7d',
      699,
      2500,
      604800,
      null,
      'maplov_country_pass_7d',
    ),
    (
      'international_pass_24h',
      'international-pass-24h',
      499,
      1500,
      86400,
      null,
      'maplov_international_pass_24h',
    ),
    (
      'international_pass_7d',
      'international-pass-7d',
      999,
      3500,
      604800,
      null,
      'maplov_international_pass_7d',
    ),
    (
      'super_likes_5',
      'super-likes-5',
      299,
      500,
      null,
      5,
      'maplov_super_likes_5',
    ),
    (
      'super_likes_15',
      'super-likes-15',
      699,
      1200,
      null,
      15,
      'maplov_super_likes_15',
    ),
    (
      'super_likes_30',
      'super-likes-30',
      1199,
      2000,
      null,
      30,
      'maplov_super_likes_30',
    ),
  ];

  static Iterable<CommercialOffer> get _extrasOffers sync* {
    for (final (id, option, cad, xaf, seconds, quantity, legacy) in _extras) {
      yield CommercialOffer(
        id: id,
        playProductId: id,
        playPurchaseOptionId: option,
        renewal: CommercialRenewal.oneTime,
        cadMinor: cad,
        xafMinor: xaf,
        durationSeconds: seconds,
        quantity: quantity,
        legacyIds: [legacy],
      );
    }
  }

  static CommercialOffer? find(String id) {
    for (final offer in offers) {
      if (offer.id == id) return offer;
    }
    return null;
  }

  /// A subscription product ID alone is ambiguous: require its base plan.
  static CommercialOffer? findPlayOffer(
    String productId, {
    String? basePlanId,
  }) {
    for (final offer in offers) {
      if (offer.playProductId == productId &&
          offer.playBasePlanId == basePlanId) {
        return offer;
      }
    }
    return null;
  }
}

/// Target allowances, not runtime authorization. PostgreSQL must enforce these
/// before this catalogue can be enabled in the app.
class CommercialAllowances {
  const CommercialAllowances({
    required this.albums,
    required this.photos,
    required this.dailyGardenRequests,
    this.monthlyBoosts30m = 0,
    this.monthlySuperLikes = 0,
  });

  final int albums;
  final int photos;
  // Free's "Standard" allowance is unspecified in the supplied matrix.
  final int? dailyGardenRequests;
  final int monthlyBoosts30m;
  final int monthlySuperLikes;

  static const byTier = {
    CommercialTier.free: CommercialAllowances(
      albums: 1,
      photos: 10,
      dailyGardenRequests: null,
    ),
    CommercialTier.plus: CommercialAllowances(
      albums: 3,
      photos: 30,
      dailyGardenRequests: 20,
    ),
    CommercialTier.vip: CommercialAllowances(
      albums: 10,
      photos: 100,
      dailyGardenRequests: 100,
    ),
    CommercialTier.platinum: CommercialAllowances(
      albums: 20,
      photos: 200,
      dailyGardenRequests: 200,
      monthlyBoosts30m: 4,
      monthlySuperLikes: 30,
    ),
  };
}
