import 'package:flutter_test/flutter_test.dart';
import 'package:maplove/config/commercial_catalog.dart';

void main() {
  test(
    'Play catalogue has 3 membership products, 24 base plans and 10 extras',
    () {
      final offers = CommercialCatalog.offers;
      expect(offers, hasLength(34));
      expect(offers.map((offer) => offer.id).toSet(), hasLength(34));
      final memberships = offers.where((offer) => offer.tier != null).toList();
      expect(memberships, hasLength(24));
      expect(memberships.map((offer) => offer.playProductId).toSet(), {
        'maplov_premium_plus',
        'maplov_premium_vip',
        'maplov_platinum',
      });
      expect(
        memberships.where(
          (offer) => offer.renewal == CommercialRenewal.automatic,
        ),
        hasLength(12),
      );
      expect(
        memberships.where(
          (offer) => offer.renewal == CommercialRenewal.prepaid,
        ),
        hasLength(12),
      );
      expect(CommercialCatalog.findPlayOffer('maplov_platinum'), isNull);
      expect(
        CommercialCatalog.findPlayOffer(
          'maplov_platinum',
          basePlanId: 'platinum-prepaid-12m',
        )?.months,
        12,
      );
      expect(
        CommercialCatalog.findPlayOffer(
          'maplov_premium_plus',
          basePlanId: 'vip-monthly',
        ),
        isNull,
      );
    },
  );

  test('all membership durations match the supplied CAD and XAF prices', () {
    const expected = {
      'plus': [
        (1, 'monthly', 1299, 5000),
        (3, 'quarterly', 3499, 13500),
        (6, 'semiannual', 5999, 23000),
        (12, 'yearly', 9999, 30000),
      ],
      'vip': [
        (1, 'monthly', 1999, 8000),
        (3, 'quarterly', 5499, 19900),
        (6, 'semiannual', 8999, 30000),
        (12, 'yearly', 14999, 40000),
      ],
      'platinum': [
        (1, 'monthly', 2999, 10000),
        (3, 'quarterly', 7999, 25000),
        (6, 'semiannual', 13999, 35000),
        (12, 'yearly', 22999, 45000),
      ],
    };
    for (final tier in expected.entries) {
      for (final (months, period, cad, xaf) in tier.value) {
        for (final id in [
          '${tier.key}-$period',
          '${tier.key}-prepaid-${months}m',
        ]) {
          final offer = CommercialCatalog.find(id)!;
          expect(offer.months, months);
          expect(offer.cadMinor, cad);
          expect(offer.xafMinor, xaf);
        }
      }
    }
  });

  test(
    'consumables retain exact Play options, legacy mappings and quantities',
    () {
      const expected = {
        'boost_30min': ('boost-30min', 299, 500, 1800, null),
        'boost_3h': ('boost-3h', 499, 1000, 10800, null),
        'boost_24h': ('boost-24h', 799, 2000, 86400, null),
        'country_pass_24h': ('country-pass-24h', 299, 1000, 86400, null),
        'country_pass_7d': ('country-pass-7d', 699, 2500, 604800, null),
        'international_pass_24h': (
          'international-pass-24h',
          499,
          1500,
          86400,
          null,
        ),
        'international_pass_7d': (
          'international-pass-7d',
          999,
          3500,
          604800,
          null,
        ),
        'super_likes_5': ('super-likes-5', 299, 500, null, 5),
        'super_likes_15': ('super-likes-15', 699, 1200, null, 15),
        'super_likes_30': ('super-likes-30', 1199, 2000, null, 30),
      };
      for (final entry in expected.entries) {
        final offer = CommercialCatalog.findPlayOffer(entry.key)!;
        final (option, cad, xaf, duration, quantity) = entry.value;
        expect(offer.playPurchaseOptionId, option);
        expect(offer.cadMinor, cad);
        expect(offer.xafMinor, xaf);
        expect(offer.durationSeconds, duration);
        expect(offer.quantity, quantity);
        expect(offer.legacyIds, [
          entry.key == 'boost_30min'
              ? 'maplov_boost_30m'
              : 'maplov_${entry.key}',
        ]);
      }
    },
  );

  test(
    'Stripe drafts distinguish currencies, duration and renewal semantics',
    () {
      final keys = <String>{};
      for (final offer in CommercialCatalog.offers) {
        for (final currency in CommercialCurrency.values) {
          final draft = offer.stripePriceDraft(currency);
          expect(keys.add(draft['lookup_key']! as String), isTrue);
          expect(draft['unit_amount'], offer.amountMinor(currency));
          if (offer.renewal == CommercialRenewal.automatic) {
            expect(draft['recurring'], {
              'interval': 'month',
              'interval_count': offer.months,
            });
          } else {
            expect(draft.containsKey('recurring'), isFalse);
          }
        }
      }
      expect(keys, hasLength(68));
      final prepaid = CommercialCatalog.find('platinum-prepaid-1m')!;
      expect(
        prepaid.stripePriceDraft(CommercialCurrency.xaf)['unit_amount'],
        10000,
      );
      expect(
        prepaid.stripePriceDraft(CommercialCurrency.cad)['unit_amount'],
        2999,
      );
      expect(
        prepaid.durationSeconds,
        isNull,
        reason: 'A calendar month is not 30 days.',
      );
    },
  );

  test('Platinum allowances preserve the agreed commercial limits', () {
    final limits = CommercialAllowances.byTier[CommercialTier.platinum]!;
    expect(limits.albums, 20);
    expect(limits.photos, 200);
    expect(limits.dailyGardenRequests, 200);
    expect(limits.monthlyBoosts30m, 4);
    expect(limits.monthlySuperLikes, 30);
    expect(
      CommercialAllowances.byTier[CommercialTier.free]!.dailyGardenRequests,
      isNull,
    );
  });
}
