part of '../../app.dart';

class GooglePlayPlansScreen extends StatefulWidget {
  const GooglePlayPlansScreen({super.key});
  @override
  State<GooglePlayPlansScreen> createState() => _GooglePlayPlansScreenState();
}

class _GooglePlayPlansScreenState extends State<GooglePlayPlansScreen> {
  String? _selectedId;
  final _subscription = MapLovRepository.instance.subscriptionInfo();

  Future<void> _purchase(NativeStoreOffer offer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(offer.details.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(offer.price),
            Text(
              offer.offer.renewal == CommercialRenewal.automatic
                  ? 'Renews automatically until cancelled.'
                  : offer.offer.renewal == CommercialRenewal.prepaid
                  ? 'Prepaid membership. No automatic renewal.'
                  : 'One-time purchase. No automatic renewal.',
            ),
            if (offer.offer.tier != null)
              const Text(
                'For a plan change, Google Play shows the amount charged now and credits the remaining value of your previous plan. Prepaid top-ups extend your membership.',
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continue with Google Play'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final launched = await PurchaseService.instance.buyGoogleOffer(offer);
    if (!mounted) return;
    if (launched) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PurchaseStatusScreen(planName: offer.details.title),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            PurchaseService.instance.error ?? 'The store is unavailable.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: PurchaseService.instance,
    builder: (context, _) {
      final billing = PurchaseService.instance;
      final offers = billing.googleOffers;
      return _AppPage(
        title: 'Google Play memberships and purchases',
        children: [
          FutureBuilder<SubscriptionInfo>(
            future: _subscription,
            builder: (context, snapshot) => Text(
              '${context.tr('Current plan')}: ${snapshot.data?.displayName ?? 'Free'}',
            ),
          ),
          const Text(
            'Prices and available plans are provided by Google Play for your account.',
          ),
          if (!billing.googlePurchasesEnabled)
            const Text('Google Play purchases are not enabled.'),
          if (billing.loading) const LinearProgressIndicator(),
          if (billing.error != null)
            Text(
              billing.error!,
              style: const TextStyle(color: AppColors.error),
            ),
          if (!billing.loading && offers.isEmpty)
            const Text('No store offers are available for this account yet.'),
          for (final tier in [
            CommercialTier.plus,
            CommercialTier.vip,
            CommercialTier.platinum,
            null,
          ]) ...[
            const SizedBox(height: 16),
            Text(
              switch (tier) {
                CommercialTier.plus => 'Premium Plus',
                CommercialTier.vip => 'Premium VIP',
                CommercialTier.platinum => 'Platinum',
                _ => 'Boosts, Passes and Super Likes',
              },
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            for (final offer in offers.where((item) => item.offer.tier == tier))
              Card(
                child: ListTile(
                  key: Key('play_offer_${offer.offer.id}'),
                  selected: _selectedId == offer.offer.id,
                  leading: Icon(
                    _selectedId == offer.offer.id
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                  ),
                  title: Text(
                    offer.offer.tier == null
                        ? offer.details.title
                        : '${offer.offer.months} ${context.tr('months')}',
                  ),
                  subtitle: Text(switch (offer.offer.renewal) {
                    CommercialRenewal.automatic => 'Automatic renewal',
                    CommercialRenewal.prepaid => 'Prepaid',
                    CommercialRenewal.oneTime => 'One-time purchase',
                  }),
                  trailing: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 135),
                    child: Text(offer.price),
                  ),
                  onTap: billing.purchasing
                      ? null
                      : () => setState(() => _selectedId = offer.offer.id),
                ),
              ),
          ],
          const SizedBox(height: 12),
          FilledButton(
            onPressed:
                !billing.googlePurchasesEnabled ||
                    billing.purchasing ||
                    _selectedId == null
                ? null
                : () {
                    final selected = offers
                        .where((item) => item.offer.id == _selectedId)
                        .firstOrNull;
                    if (selected != null) unawaited(_purchase(selected));
                  },
            child: const Text('Continue with Google Play'),
          ),
          TextButton(
            onPressed: billing.purchasing ? null : billing.restore,
            child: const Text('Restore purchases'),
          ),
          TextButton(
            onPressed: billing.openSubscriptionManagement,
            child: const Text('Manage subscription'),
          ),
        ],
      );
    },
  );
}
