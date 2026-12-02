part of '../../app.dart';

class SubscriptionManagementScreen extends StatefulWidget {
  const SubscriptionManagementScreen({super.key, this.subscriptionLoader});
  final Future<SubscriptionInfo> Function()? subscriptionLoader;

  @override
  State<SubscriptionManagementScreen> createState() =>
      _SubscriptionManagementScreenState();
}

class _SubscriptionManagementScreenState
    extends State<SubscriptionManagementScreen> {
  late Future<SubscriptionInfo> subscription;
  late Future<List<Map<String, dynamic>>> purchases;
  late Future<List<Map<String, dynamic>>> entitlements;
  late Future<int> superLikes;

  @override
  void initState() {
    super.initState();
    _reload();
    PurchaseService.instance.addListener(_purchaseUpdated);
  }

  int _lastVerifiedRevision = 0;

  void _reload() {
    subscription =
        widget.subscriptionLoader?.call() ??
        MapLovRepository.instance.subscriptionInfo();
    purchases = MapLovRepository.instance.oneTimePurchases();
    entitlements = MapLovRepository.instance.activePaymentEntitlements();
    superLikes = MapLovRepository.instance.superLikesBalance();
  }

  void _purchaseUpdated() {
    final verified = PurchaseService.instance.lastVerifiedProductId;
    final revision = PurchaseService.instance.verificationRevision;
    if (!mounted || verified == null || revision == _lastVerifiedRevision) {
      return;
    }
    _lastVerifiedRevision = revision;
    setState(_reload);
  }

  ExternalPaymentProvider? _externalProvider(String? value) {
    for (final provider in ExternalPaymentProvider.values) {
      if (provider.apiName == value) return provider;
    }
    return null;
  }

  Future<void> _manageExternalSubscription(
    ExternalPaymentProvider provider,
  ) async {
    if (!AppConfig.externalCheckoutEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Gérez cet abonnement sur la version Web sécurisée de MapLov.',
          ),
        ),
      );
      return;
    }

    if (provider == ExternalPaymentProvider.flutterwave) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Annuler le renouvellement ?'),
          content: const Text(
            'Flutterwave ne prélèvera plus les prochains mois. Vos avantages '
            'restent actifs jusqu’à la fin de la période déjà payée.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Conserver'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Confirmer l’annulation'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      final cancelled = await ExternalCheckoutService.instance
          .cancelFlutterwaveSubscription();
      if (!mounted) return;
      if (cancelled) {
        setState(_reload);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Renouvellement annulé.')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ExternalCheckoutService.instance.error ??
                  'Impossible d’annuler le renouvellement.',
            ),
          ),
        );
      }
      return;
    }

    final opened = await ExternalCheckoutService.instance
        .openSubscriptionManagement(provider);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ExternalCheckoutService.instance.error ??
                'Impossible d’ouvrir la gestion de l’abonnement.',
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    PurchaseService.instance.removeListener(_purchaseUpdated);
    super.dispose();
  }

  String _remaining(dynamic value) {
    final fr = Localizations.localeOf(context).languageCode == 'fr';
    final end = DateTime.tryParse(value?.toString() ?? '');
    if (end == null) return fr ? 'Échéance indisponible' : 'Expiry unavailable';
    final duration = end.difference(DateTime.now());
    if (duration.isNegative) return fr ? 'Expiré' : 'Expired';
    if (duration.inDays > 0) {
      return fr
          ? 'Encore ${duration.inDays} jour${duration.inDays == 1 ? '' : 's'}'
          : '${duration.inDays} day${duration.inDays == 1 ? '' : 's'} remaining';
    }
    if (duration.inHours > 0) {
      return fr
          ? 'Encore ${duration.inHours} h ${duration.inMinutes.remainder(60)} min'
          : '${duration.inHours} h ${duration.inMinutes.remainder(60)} min remaining';
    }
    return fr
        ? 'Encore ${duration.inMinutes.clamp(0, 59)} min'
        : '${duration.inMinutes.clamp(0, 59)} min remaining';
  }

  Future<void> _manageCurrent(SubscriptionInfo info) async {
    final provider = _externalProvider(info.provider);
    if (provider != null) {
      await _manageExternalSubscription(provider);
      return;
    }
    await PurchaseService.instance.openSubscriptionManagement();
  }

  @override
  Widget build(BuildContext context) => _AppPage(
    title: 'Mon abonnement et mes achats',
    children: [
      const _PlatinumBenefitsCard(),
      FutureBuilder<SubscriptionInfo>(
        future: subscription,
        builder: (context, snapshot) {
          final info = snapshot.data ?? const SubscriptionInfo();
          return SubscriptionSummaryCard(
            info: info,
            onManage: () => _manageCurrent(info),
          );
        },
      ),
      const _SectionTitle('Mes achats'),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: entitlements,
        builder: (context, snapshot) {
          final active = snapshot.data ?? const [];
          return Column(
            children: [
              for (final item in active)
                Card(
                  child: ListTile(
                    leading: Icon(
                      item['entitlement_kind'] == 'boost'
                          ? Icons.rocket_launch_rounded
                          : Icons.public_rounded,
                      color: AppColors.coral,
                    ),
                    title: Text(
                      BillingProductPresentation(
                        item['product_id']?.toString() ?? '',
                      ).offerLabel(
                        Localizations.localeOf(context).languageCode == 'fr',
                      ),
                    ),
                    subtitle: Text(
                      '${item['entitlement_kind'] == 'boost' ? (Localizations.localeOf(context).languageCode == 'fr' ? 'Actif • ' : 'Active • ') : ''}'
                      '${_remaining(item['expires_at'])}\n'
                      '${Localizations.localeOf(context).languageCode == 'fr' ? 'Expire le' : 'Expires on'} ${_purchaseDate(item['expires_at'])}',
                    ),
                    isThreeLine: true,
                  ),
                ),
              FutureBuilder<int>(
                future: superLikes,
                builder: (context, balanceSnapshot) => Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.favorite_rounded,
                      color: AppColors.coral,
                    ),
                    title: const Text('Super Likes'),
                    subtitle: Text(
                      Localizations.localeOf(context).languageCode == 'fr'
                          ? '${balanceSnapshot.data ?? 0} restant${(balanceSnapshot.data ?? 0) == 1 ? '' : 's'}'
                          : '${balanceSnapshot.data ?? 0} remaining',
                    ),
                  ),
                ),
              ),
              if (active.isEmpty &&
                  snapshot.connectionState == ConnectionState.done)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Aucun Pass ou Boost actif.',
                    style: TextStyle(color: AppColors.grayText),
                  ),
                ),
            ],
          );
        },
      ),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: purchases,
        builder: (context, snapshot) {
          final history = snapshot.data ?? const [];
          if (history.isEmpty) return const SizedBox.shrink();
          return ExpansionTile(
            leading: const Icon(Icons.shopping_bag_outlined),
            title: const Text('Historique des achats ponctuels'),
            children: [
              for (final item in history)
                ListTile(
                  title: Text(
                    BillingProductPresentation(
                      item['product_id']?.toString() ?? '',
                    ).offerLabel(
                      Localizations.localeOf(context).languageCode == 'fr',
                    ),
                  ),
                  subtitle: Text(_purchaseDate(item['created_at'])),
                ),
            ],
          );
        },
      ),
      const _SectionTitle('Actions'),
      ListTile(
        leading: const Icon(Icons.upgrade, color: AppColors.coral),
        title: const Text('Découvrir les offres Premium'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.pushNamed(context, AppRoutes.premium),
      ),
      FutureBuilder<SubscriptionInfo>(
        future: subscription,
        builder: (context, snapshot) {
          final info = snapshot.data;
          if (info == null ||
              !info.hasPaidSubscription ||
              !info.autoRenewEnabled) {
            return const SizedBox.shrink();
          }
          final provider = _externalProvider(snapshot.data?.provider);
          return ListTile(
            leading: const Icon(Icons.cancel_outlined),
            title: const Text('Cancel automatic renewal'),
            subtitle: Text(
              provider == null
                  ? Localizations.localeOf(context).languageCode == 'fr'
                        ? 'Ouvrez les paramètres d’abonnement de votre boutique. Vos avantages restent actifs jusqu’à la fin de la période payée.'
                        : 'Open your store subscription settings. Benefits remain active until the paid period ends.'
                  : Localizations.localeOf(context).languageCode == 'fr'
                  ? 'Gérez cet abonnement avec ${provider.label}. Vos avantages restent actifs jusqu’à la fin de la période payée.'
                  : 'Manage this subscription with ${provider.label}. Benefits remain active until the paid period ends.',
            ),
            onTap: provider == null
                ? () async {
                    final opened = await PurchaseService.instance
                        .openSubscriptionManagement();
                    if (!opened && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Unable to open the store subscription settings.',
                          ),
                        ),
                      );
                    }
                  }
                : () => _manageExternalSubscription(provider),
          );
        },
      ),
      ListTile(
        leading: const Icon(Icons.restore),
        title: const Text('Restore purchases'),
        subtitle: const Text(
          'Restore a subscription purchased on this store account.',
        ),
        onTap: () async {
          await PurchaseService.instance.restore();
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Restore request sent to the store.'),
              ),
            );
          }
        },
      ),
      FutureBuilder<SubscriptionInfo>(
        future: subscription,
        builder: (context, snapshot) {
          final history = snapshot.data?.history ?? const [];
          return ExpansionTile(
            leading: const Icon(Icons.receipt_long_outlined),
            title: const Text('Billing history'),
            children: history.isEmpty
                ? const [ListTile(title: Text('No payment transactions yet.'))]
                : history
                      .map(
                        (item) => ListTile(
                          title: Text(
                            '${BillingProductPresentation(item['product_id']?.toString() ?? '', tier: item['tier']?.toString()).offerLabel(Localizations.localeOf(context).languageCode == 'fr')} • ${billingStatus(item['status']?.toString(), Localizations.localeOf(context).languageCode == 'fr')}',
                          ),
                          subtitle: Text(
                            '${billingProvider(item['provider']?.toString(), Localizations.localeOf(context).languageCode == 'fr')} • ${_purchaseDate(item['created_at'])}',
                          ),
                        ),
                      )
                      .toList(),
          );
        },
      ),
    ],
  );

  String _purchaseDate(dynamic value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    return parsed == null
        ? '—'
        : DateFormat.yMMMd(
            Localizations.localeOf(context).toLanguageTag(),
          ).add_Hm().format(parsed.toLocal());
  }
}

class SubscriptionSummaryCard extends StatelessWidget {
  const SubscriptionSummaryCard({super.key, required this.info, this.onManage});
  final SubscriptionInfo info;
  final VoidCallback? onManage;
  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    final fr = locale.languageCode == 'fr';
    final welcome = info.origin == SubscriptionOrigin.welcomeOffer;
    final administrative = info.origin == SubscriptionOrigin.administrative;
    final canRenew = info.hasPaidSubscription;
    final expiry = info.renewsAt == null
        ? null
        : DateFormat.yMMMd(
            locale.toLanguageTag(),
          ).add_Hm().format(info.renewsAt!.toLocal());
    return Card(
      color: AppColors.palePink,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              fr ? 'Mon abonnement' : 'My membership',
              style: const TextStyle(color: AppColors.grayText),
            ),
            const SizedBox(height: 6),
            Text(
              'MapLov ${context.tr(info.displayName)}${welcome ? (fr ? ' — Offre de bienvenue' : ' — Welcome offer') : ''}',
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            if (welcome) ...[
              Text(fr ? 'Offre : 3 mois gratuits' : 'Offer: 3 months free'),
              Text(
                fr
                    ? 'Origine : Promotion des 1 000 premiers comptes valides'
                    : 'Origin: Promotion for the first 1,000 valid accounts',
              ),
              Text(fr ? 'Prix : Gratuit' : 'Price: Free'),
            ] else if (administrative)
              Text(
                fr
                    ? 'Origine : Attribution administrative'
                    : 'Origin: Administrative grant',
              )
            else if (canRenew)
              Text(
                '${fr ? 'Paiement' : 'Payment'} : ${billingProvider(info.provider, fr)}',
              ),
            if (expiry != null)
              Text(
                '${canRenew && info.autoRenewEnabled ? (fr ? 'Renouvellement le' : 'Renews on') : (fr ? 'Expire le' : 'Expires on')} $expiry',
              )
            else
              Text(
                fr
                    ? 'Date d’expiration non communiquée'
                    : 'Expiration date not provided',
              ),
            Text(
              '${fr ? 'Renouvellement automatique' : 'Automatic renewal'} : ${!canRenew
                  ? (fr ? 'Non applicable' : 'Not applicable')
                  : info.autoRenewEnabled
                  ? (fr ? 'Activé' : 'Enabled')
                  : (fr ? 'Désactivé' : 'Disabled')}',
            ),
            if (info.hasPaidSubscription && info.isPromotionalVip)
              Text(
                '${fr ? 'Abonnement payant conservé' : 'Existing paid membership'} : ${info.baseDisplayName}',
              ),
            if (canRenew && onManage != null) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onManage,
                icon: const Icon(Icons.settings_outlined),
                label: Text(fr ? 'Gérer' : 'Manage'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlatinumBenefitsCard extends StatefulWidget {
  const _PlatinumBenefitsCard();
  @override
  State<_PlatinumBenefitsCard> createState() => _PlatinumBenefitsCardState();
}

class _PlatinumBenefitsCardState extends State<_PlatinumBenefitsCard> {
  late Future<Map<String, dynamic>> benefits;
  String? requestId;
  bool activating = false;
  @override
  void initState() {
    super.initState();
    benefits = MapLovRepository.instance.platinumBenefits();
  }

  Future<void> _activate() async {
    if (activating) return;
    setState(() => activating = true);
    requestId ??= const Uuid().v4();
    try {
      await MapLovRepository.instance.activatePlatinumBoost(requestId!);
      requestId = null;
      if (mounted) {
        setState(() => benefits = MapLovRepository.instance.platinumBenefits());
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Activation indisponible. Vous pouvez réessayer.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => activating = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: benefits,
    builder: (context, snapshot) {
      if (!snapshot.hasData) return const SizedBox.shrink();
      final boosts = (snapshot.data!['boosts'] as num?)?.toInt() ?? 0;
      final likes = (snapshot.data!['super_likes'] as num?)?.toInt() ?? 0;
      if (boosts == 0 && likes == 0) return const SizedBox.shrink();
      return Card(
        child: ListTile(
          title: const Text('Mes avantages Platinum'),
          subtitle: Text(
            '$boosts Boosts de 30 minutes • $likes Super Likes inclus disponibles',
          ),
          trailing: FilledButton(
            onPressed: activating || boosts == 0 ? null : _activate,
            child: const Text('Activer un Boost'),
          ),
        ),
      );
    },
  );
}
