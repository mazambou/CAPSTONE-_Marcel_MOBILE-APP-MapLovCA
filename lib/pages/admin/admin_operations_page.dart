part of '../../app.dart';

String _adminShortId(Object? value) {
  final text = value?.toString() ?? 'Unknown';
  return text.length > 12 ? '${text.substring(0, 8)}…' : text;
}

String _adminDate(Object? value) {
  final parsed = DateTime.tryParse(value?.toString() ?? '');
  return parsed == null ? '—' : DateFormat.yMMMd().format(parsed.toLocal());
}

class AdminProfilesScreen extends StatefulWidget {
  const AdminProfilesScreen({super.key});

  @override
  State<AdminProfilesScreen> createState() => _AdminProfilesScreenState();
}

class _AdminProfilesScreenState extends State<AdminProfilesScreen> {
  late Future<List<Map<String, dynamic>>> _profiles;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() => _profiles = MapLovRepository.instance.adminProfiles();

  Future<void> _status(String id, String status) async {
    await MapLovRepository.instance.setAccountStatus(id, status);
    if (mounted) setState(_reload);
  }

  @override
  Widget build(BuildContext context) => _AppPage(
    title: 'Profiles',
    children: [
      const Text('Discovery, completion and verification status.'),
      _AdminFutureList(
        future: _profiles,
        empty: 'No profiles found.',
        builder: (item) => Card(
          child: ListTile(
            leading: CircleAvatar(
              child: Icon(
                item['is_verified'] == true ? Icons.verified : Icons.person,
              ),
            ),
            title: Text(item['first_name'] as String? ?? 'MapLov member'),
            subtitle: Text(
              '${item['city'] ?? 'No city'} • ${item['status']} • '
              '${item['is_discoverable'] == true ? 'Discoverable' : 'Hidden'}',
            ),
            trailing: PopupMenuButton<String>(
              onSelected: (value) => _status(item['id'] as String, value),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'active', child: Text('Activate')),
                PopupMenuItem(value: 'suspended', child: Text('Suspend')),
                PopupMenuItem(value: 'banned', child: Text('Ban')),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

class AdminPhotosScreen extends StatefulWidget {
  const AdminPhotosScreen({super.key});

  @override
  State<AdminPhotosScreen> createState() => _AdminPhotosScreenState();
}

class _AdminPhotosScreenState extends State<AdminPhotosScreen> {
  late Future<List<Map<String, dynamic>>> _photos;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() => _photos = MapLovRepository.instance.adminPhotos();

  Future<void> _action(Map<String, dynamic> item, String action) async {
    final id = item['id'] as String;
    if (action == 'delete') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete this photo?'),
          content: const Text(
            'The database record and stored file will be removed.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      await MapLovRepository.instance.deleteModeratedPhoto(id);
    } else if (action == 'approve') {
      await MapLovRepository.instance.approveModeratedPhoto(id);
    } else {
      await MapLovRepository.instance.adminVerifyPhoto(id);
    }
    if (mounted) setState(_reload);
  }

  @override
  Widget build(BuildContext context) => _AppPage(
    title: 'Photos',
    children: [
      const Text('Review, verify or permanently remove profile photos.'),
      _AdminFutureList(
        future: _photos,
        empty: 'No photos found.',
        builder: (item) => Card(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Expanded(
                  flex: 1,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: mediaImage(
                        item['url'] as String,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Photo ${_adminShortId(item['id'])}'),
                      Text(
                        'Owner ${_adminShortId(item['user_id'])} • ${item['moderation_status']}',
                      ),
                      Text(
                        '${item['is_primary'] == true ? 'Profile photo' : 'Album photo'} • '
                        '${item['is_verified'] == true ? 'Verified' : 'Not verified'}',
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) => _action(item, value),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'approve', child: Text('Approve')),
                    PopupMenuItem(value: 'verify', child: Text('Verify')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

class AdminSuspensionsScreen extends StatefulWidget {
  const AdminSuspensionsScreen({super.key});

  @override
  State<AdminSuspensionsScreen> createState() => _AdminSuspensionsScreenState();
}

class _AdminSuspensionsScreenState extends State<AdminSuspensionsScreen> {
  late Future<List<Map<String, dynamic>>> _profiles;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() => _profiles = MapLovRepository.instance.adminProfiles().then(
    (all) => all
        .where(
          (item) => item['status'] == 'suspended' || item['status'] == 'banned',
        )
        .toList(),
  );

  @override
  Widget build(BuildContext context) => _AppPage(
    title: 'Suspensions',
    children: [
      _AdminFutureList(
        future: _profiles,
        empty: 'No suspended accounts.',
        builder: (item) => Card(
          child: ListTile(
            leading: const Icon(Icons.person_off_outlined),
            title: Text(item['first_name'] as String? ?? 'MapLov member'),
            subtitle: Text('${item['status']} • hidden from Discover'),
            trailing: FilledButton.tonal(
              onPressed: () async {
                await MapLovRepository.instance.restoreAccount(
                  item['id'] as String,
                  reason: 'Suspension lifted from administrator dashboard',
                );
                if (mounted) setState(_reload);
              },
              child: const Text('Restore'),
            ),
          ),
        ),
      ),
    ],
  );
}

class AdminSubscriptionsScreen extends StatefulWidget {
  const AdminSubscriptionsScreen({super.key});

  @override
  State<AdminSubscriptionsScreen> createState() =>
      _AdminSubscriptionsScreenState();
}

class _AdminSubscriptionsScreenState extends State<AdminSubscriptionsScreen> {
  late Future<List<Map<String, dynamic>>> _items;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() => _items = MapLovRepository.instance.adminSubscriptions();

  Future<void> _change(Map<String, dynamic> item, String tier) async {
    await MapLovRepository.instance.setManualSubscription(
      item['user_id'] as String,
      tier,
      active: tier != 'free',
      reason: 'Administrator dashboard adjustment',
    );
    if (mounted) setState(_reload);
  }

  @override
  Widget build(BuildContext context) => _AppPage(
    title: 'Subscriptions',
    children: [
      const Text(
        'Store subscriptions remain controlled by Apple or Google. Manual grants last 30 days.',
      ),
      _AdminFutureList(
        future: _items,
        empty: 'No subscription records.',
        builder: (item) => Card(
          child: ListTile(
            leading: const Icon(Icons.workspace_premium_outlined),
            title: Text(
              '${(item['tier'] ?? 'free').toString().toUpperCase()} • ${item['status']}',
            ),
            subtitle: Text(
              '${item['provider']} • user ${_adminShortId(item['user_id'])}\n'
              'Ends ${_adminDate(item['current_period_end'])}',
            ),
            isThreeLine: true,
            trailing: PopupMenuButton<String>(
              onSelected: (value) => _change(item, value),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'plus',
                  child: Text('Grant Plus (30 days)'),
                ),
                PopupMenuItem(value: 'vip', child: Text('Grant VIP (30 days)')),
                PopupMenuItem(
                  value: 'platinum',
                  child: Text('Grant Platinum (30 days)'),
                ),
                PopupMenuItem(value: 'free', child: Text('End manual access')),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

class AdminPaymentsScreen extends StatelessWidget {
  const AdminPaymentsScreen({super.key});

  @override
  Widget build(BuildContext context) => _AppPage(
    title: 'Payments',
    children: [
      const Text('Server-validated Apple and Google transaction history.'),
      const _BillingMaintenancePanel(),
      _AdminFutureList(
        future: MapLovRepository.instance.adminPayments(),
        empty: 'No payment transactions.',
        builder: (item) {
          final amount = item['amount_minor'] as num?;
          final amountText = amount == null
              ? 'Amount unavailable'
              : '${(amount / 100).toStringAsFixed(2)} ${item['currency_code'] ?? ''}';
          return Card(
            child: ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text('${item['event_type']} • ${item['status']}'),
              subtitle: Text(
                '${item['provider']} • $amountText • ${_adminDate(item['created_at'])}',
              ),
            ),
          );
        },
      ),
    ],
  );
}

class _BillingMaintenancePanel extends StatefulWidget {
  const _BillingMaintenancePanel();
  @override
  State<_BillingMaintenancePanel> createState() =>
      _BillingMaintenancePanelState();
}

class _BillingMaintenancePanelState extends State<_BillingMaintenancePanel> {
  late Future<Map<String, dynamic>> overview;
  bool saving = false;
  bool checkingGoogle = false;
  Map<String, dynamic>? googleDiagnostic;

  Future<void> _checkGoogle() async {
    setState(() => checkingGoogle = true);
    try {
      final result = await MapLovRepository.instance
          .adminGooglePlayDiagnostic();
      if (mounted) setState(() => googleDiagnostic = result);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Diagnostic indisponible ou accès administrateur refusé.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => checkingGoogle = false);
    }
  }

  @override
  void initState() {
    super.initState();
    overview = MapLovRepository.instance.adminBillingMaintenance();
  }

  Future<void> _policy(String value) async {
    setState(() => saving = true);
    try {
      await MapLovRepository.instance.setPlatinumBenefitPolicy(value);
      if (mounted) {
        setState(
          () => overview = MapLovRepository.instance.adminBillingMaintenance(),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Modification non autorisée ou indisponible.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: overview,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Text(
          'Supervision Billing indisponible. Accès administrateur requis.',
        );
      }
      if (!snapshot.hasData) return const LinearProgressIndicator();
      final data = snapshot.data!;
      return Card(
        child: ExpansionTile(
          key: const Key('admin_billing_maintenance'),
          title: const Text('Supervision Billing'),
          children: [
            TextButton(
              onPressed: checkingGoogle ? null : _checkGoogle,
              child: const Text('Diagnostic Google Play — lecture seule'),
            ),
            if (googleDiagnostic != null)
              ListTile(
                title: Text(
                  googleDiagnostic!['error']?.toString() ??
                      'Diagnostic terminé',
                ),
                subtitle: Text(
                  'Configuration : ${googleDiagnostic!['configurationValid']} • OAuth : ${googleDiagnostic!['oauthObtained']}\n'
                  'Catalogue : ${googleDiagnostic!['catalogReadable']} • ${googleDiagnostic!['counts'] ?? ''}\n'
                  'Les permissions de paiement et remboursement ne sont pas prouvées par cette lecture.',
                ),
              ),
            ListTile(
              title: const Text('Avantages Platinum non utilisés'),
              subtitle: const Text(
                'La règle choisie s’applique aux prochaines allocations.',
              ),
              trailing: PopupMenuButton<String>(
                enabled: !saving,
                onSelected: _policy,
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'expire',
                    child: Text('Expiration en fin de période'),
                  ),
                  PopupMenuItem(
                    value: 'carry',
                    child: Text('Report des avantages'),
                  ),
                ],
                child: Text(
                  data['policy'] == 'carry' ? 'Report' : 'Expiration',
                ),
              ),
            ),
            ListTile(
              title: const Text('Dernier balayage des remboursements'),
              subtitle: Text(
                _adminDate((data['scan'] as Map?)?['last_success_at']),
              ),
            ),
            for (final section in const {
              'errors': 'Transactions à reprendre',
              'refunds': 'Remboursements Google',
              'rtdn': 'Notifications à traiter',
              'allocations': 'Allocations Platinum',
              'jobs': 'Tâches serveur',
            }.entries)
              ExpansionTile(
                title: Text(section.value),
                children: [
                  if ((data[section.key] as List? ?? const []).isEmpty)
                    const ListTile(title: Text('Aucun élément.')),
                  for (final row in (data[section.key] as List? ?? const []))
                    ListTile(
                      title: Text(
                        (row['product_id'] ??
                                row['task'] ??
                                row['order_id'] ??
                                row['user_id'] ??
                                row['message_id'] ??
                                '')
                            .toString(),
                      ),
                      subtitle: Text(
                        [
                          'État : ${row['state'] ?? row['status'] ?? 'attribué'}',
                          if (row['starts_at'] != null)
                            'Début : ${_adminDate(row['starts_at'])}',
                          if (row['ends_at'] != null)
                            'Fin : ${_adminDate(row['ends_at'])}',
                          if (row['boosts_remaining'] != null)
                            'Boosts : ${row['boosts_remaining']} • Super Likes : ${row['super_likes_remaining']}',
                          if (row['attempts'] != null ||
                              row['finalization_attempts'] != null)
                            'Tentatives : ${row['attempts'] ?? row['finalization_attempts']}',
                          if (row['quantity'] != null)
                            'Quantité remboursée : ${row['quantity']}',
                          if (row['last_error_code'] != null)
                            'Code : ${row['last_error_code']}',
                          if (row['reference'] != null)
                            'Référence : ${row['reference']}',
                        ].join('\n'),
                      ),
                    ),
                ],
              ),
            TextButton(
              onPressed: () => setState(
                () => overview = MapLovRepository.instance
                    .adminBillingMaintenance(),
              ),
              child: const Text('Actualiser'),
            ),
          ],
        ),
      );
    },
  );
}

class AdminPromotionsScreen extends StatefulWidget {
  const AdminPromotionsScreen({super.key});

  @override
  State<AdminPromotionsScreen> createState() => _AdminPromotionsScreenState();
}

class AdminStripeCatalogScreen extends StatefulWidget {
  const AdminStripeCatalogScreen({super.key});

  @override
  State<AdminStripeCatalogScreen> createState() =>
      _AdminStripeCatalogScreenState();
}

class _AdminStripeCatalogScreenState extends State<AdminStripeCatalogScreen> {
  bool loading = false;
  String? error;
  List<Map<String, dynamic>> products = const [];

  Future<void> _synchronize() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await MapLovRepository.instance.synchronizeStripeCatalog();
      if (!mounted) return;
      setState(() => products = result);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        error =
            'La synchronisation Stripe a échoué. Vérifiez la fonction '
            'déployée et le secret STRIPE_SECRET_KEY.';
      });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AppPage(
    title: 'Catalogue Stripe',
    children: [
      const Text(
        'Crée ou vérifie les 14 produits et Price IDs de test. Cette action '
        'est idempotente et réservée aux administrateurs MapLov.',
      ),
      const SizedBox(height: 16),
      _PrimaryButton(
        loading ? 'Synchronisation…' : 'Synchroniser avec Stripe',
        onPressed: loading ? () {} : _synchronize,
      ),
      if (loading) ...[
        const SizedBox(height: 16),
        const LinearProgressIndicator(),
      ],
      if (error != null) ...[
        const SizedBox(height: 16),
        Text(error!, style: const TextStyle(color: AppColors.error)),
      ],
      if (products.isNotEmpty) ...[
        const SizedBox(height: 22),
        Text(
          '${products.length} tarifs Stripe vérifiés',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        for (final product in products)
          Card(
            child: ListTile(
              leading: Icon(
                product['status'] == 'unchanged'
                    ? Icons.verified_rounded
                    : Icons.add_circle_rounded,
                color: Colors.green,
              ),
              title: Text(product['productId']?.toString() ?? 'Produit'),
              subtitle: Text(
                '${product['stripePriceId'] ?? ''}\n${product['status'] ?? ''}',
              ),
              isThreeLine: true,
            ),
          ),
      ],
    ],
  );
}

class _AdminPromotionsScreenState extends State<AdminPromotionsScreen> {
  late Future<List<Map<String, dynamic>>> _promotions;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _promotions = MapLovRepository.instance.adminBillingPromotions();
  }

  int? _minorUnits(String value) {
    final parsed = double.tryParse(value.replaceAll(',', '.').trim());
    return parsed == null ? null : (parsed * 100).round();
  }

  Future<DateTime?> _pickDateTime(DateTime initial, DateTime first) async {
    final last = DateTime.now().add(const Duration(days: 1825));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _edit([Map<String, dynamic>? item]) async {
    final name = TextEditingController(text: item?['name']?.toString());
    final original = TextEditingController(
      text: item == null
          ? ''
          : ((item['original_amount_minor'] as num) / 100).toStringAsFixed(2),
    );
    final promotional = TextEditingController(
      text: item == null
          ? ''
          : ((item['promotional_amount_minor'] as num) / 100).toStringAsFixed(
              2,
            ),
    );
    final stripePrice = TextEditingController(
      text: item?['stripe_price_id']?.toString(),
    );
    var productId =
        item?['product_id']?.toString() ?? ExternalPaymentProduct.vipYearly.id;
    var startsAt =
        DateTime.tryParse(item?['starts_at']?.toString() ?? '') ??
        DateTime.now();
    var endsAt =
        DateTime.tryParse(item?['ends_at']?.toString() ?? '') ??
        DateTime.now().add(const Duration(days: 7));
    var enabled = item?['is_enabled'] as bool? ?? true;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            item == null ? 'Nouvelle promotion' : 'Modifier la promotion',
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    decoration: InputDecoration(
                      labelText: context.tr(
                        'Name (Black Friday, Valentine’s Day…)',
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: productId,
                    decoration: InputDecoration(
                      labelText: context.tr('Product'),
                    ),
                    items: ExternalPaymentProduct.values
                        .map(
                          (product) => DropdownMenuItem(
                            value: product.id,
                            child: Text(product.label),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => productId = value ?? productId,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: original,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: context.tr('Regular price CAD'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: promotional,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: context.tr('Promotional price CAD'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: stripePrice,
                    decoration: InputDecoration(
                      labelText: context.tr('Promotional Stripe Price ID'),
                      hintText: 'price_...',
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Début'),
                    subtitle: Text(
                      DateFormat.yMMMd().add_Hm().format(startsAt),
                    ),
                    trailing: const Icon(Icons.calendar_month_outlined),
                    onTap: () async {
                      final date = await _pickDateTime(
                        startsAt,
                        DateTime.now().subtract(const Duration(days: 365)),
                      );
                      if (date != null) {
                        setDialogState(() => startsAt = date);
                      }
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Fin'),
                    subtitle: Text(DateFormat.yMMMd().add_Hm().format(endsAt)),
                    trailing: const Icon(Icons.event_busy_outlined),
                    onTap: () async {
                      final date = await _pickDateTime(endsAt, startsAt);
                      if (date != null) setDialogState(() => endsAt = date);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Promotion activée'),
                    value: enabled,
                    onChanged: (value) => setDialogState(() => enabled = value),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () async {
                final originalMinor = _minorUnits(original.text);
                final promotionalMinor = _minorUnits(promotional.text);
                if (name.text.trim().isEmpty ||
                    originalMinor == null ||
                    promotionalMinor == null ||
                    promotionalMinor >= originalMinor ||
                    !stripePrice.text.trim().startsWith('price_') ||
                    !endsAt.isAfter(startsAt)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Configuration invalide.')),
                  );
                  return;
                }
                await MapLovRepository.instance.saveBillingPromotion(
                  id: item?['id']?.toString(),
                  name: name.text,
                  productId: productId,
                  originalAmountMinor: originalMinor,
                  promotionalAmountMinor: promotionalMinor,
                  stripePriceId: stripePrice.text,
                  startsAt: startsAt,
                  endsAt: endsAt,
                  enabled: enabled,
                );
                if (dialogContext.mounted) Navigator.pop(dialogContext, true);
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    original.dispose();
    promotional.dispose();
    stripePrice.dispose();
    if (saved == true && mounted) setState(_reload);
  }

  @override
  Widget build(BuildContext context) => _AppPage(
    title: 'Promotions',
    actions: [
      IconButton(
        tooltip: context.tr('New promotion'),
        onPressed: _edit,
        icon: const Icon(Icons.add),
      ),
    ],
    children: [
      const Text(
        'Planifiez les prix promotionnels Stripe. Le Price ID doit correspondre au montant CAD saisi.',
      ),
      _AdminFutureList(
        future: _promotions,
        empty: 'Aucune promotion configurée.',
        builder: (item) {
          final now = DateTime.now();
          final starts = DateTime.tryParse(item['starts_at']?.toString() ?? '');
          final ends = DateTime.tryParse(item['ends_at']?.toString() ?? '');
          final active =
              item['is_enabled'] == true &&
              starts != null &&
              ends != null &&
              !starts.isAfter(now) &&
              ends.isAfter(now);
          return Card(
            child: ListTile(
              leading: Icon(
                Icons.local_offer,
                color: active ? Colors.green : AppColors.grayText,
              ),
              title: Text(item['name']?.toString() ?? 'Promotion'),
              subtitle: Text(
                '${item['product_id']}\n'
                '${((item['original_amount_minor'] as num) / 100).toStringAsFixed(2)} → '
                '${((item['promotional_amount_minor'] as num) / 100).toStringAsFixed(2)} CAD • '
                '${active ? 'Active' : 'Inactive'}',
              ),
              isThreeLine: true,
              trailing: IconButton(
                tooltip: context.tr('Edit'),
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _edit(item),
              ),
            ),
          );
        },
      ),
    ],
  );
}

class AdminStatisticsScreen extends StatefulWidget {
  const AdminStatisticsScreen({super.key});

  @override
  State<AdminStatisticsScreen> createState() => _AdminStatisticsScreenState();
}

class _AdminStatisticsScreenState extends State<AdminStatisticsScreen> {
  String _period = '24h';
  DateTime? _selectedMonth;
  late Future<Map<String, int>> _usage;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    final now = DateTime.now();
    final (start, end) = switch (_period) {
      '7d' => (now.subtract(const Duration(days: 7)), now),
      '30d' => (now.subtract(const Duration(days: 30)), now),
      'month' => (
        DateTime(_selectedMonth!.year, _selectedMonth!.month),
        DateTime(_selectedMonth!.year, _selectedMonth!.month + 1),
      ),
      _ => (now.subtract(const Duration(hours: 24)), now),
    };
    _usage = MapLovRepository.instance.adminUsageStatistics(
      start,
      end.isAfter(now) ? now : end,
    );
  }

  Future<void> _chooseMonth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedMonth ?? now,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDatePickerMode: DatePickerMode.year,
      helpText: Localizations.localeOf(context).languageCode == 'fr'
          ? 'Choisir un mois'
          : 'Choose a month',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedMonth = picked;
      _period = 'month';
      _reload();
    });
  }

  String _duration(int seconds) {
    final minutes = (seconds / 60).round();
    if (minutes < 60) return '$minutes min';
    return '${minutes ~/ 60} h ${minutes % 60} min';
  }

  Widget _usageMetric(String title, String value, String detail) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(value, style: Theme.of(context).textTheme.headlineMedium),
          Text(detail, style: const TextStyle(color: AppColors.grayText)),
        ],
      ),
    ),
  );

  static const _labels = {
    'users': 'Users',
    'discoverable_profiles': 'Discoverable',
    'photos': 'Photos',
    'open_reports': 'Open reports',
    'suspensions': 'Suspensions',
    'active_subscriptions': 'Paid subscriptions',
    'payments': 'Payments',
    'pending_recoveries': 'Recoveries',
  };

  @override
  Widget build(BuildContext context) {
    final fr = Localizations.localeOf(context).languageCode == 'fr';
    return _AppPage(
      title: fr ? 'Statistiques' : 'Statistics',
      children: [
        Text(
          fr ? 'Inscriptions et activité' : 'Registration and activity',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (value, label) in [
              ('24h', '24 h'),
              ('7d', fr ? '7 jours' : '7 days'),
              ('30d', fr ? '30 jours' : '30 days'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _period == value,
                onSelected: (_) => setState(() {
                  _period = value;
                  _reload();
                }),
              ),
            ActionChip(
              label: Text(
                _period == 'month' && _selectedMonth != null
                    ? DateFormat.yMMMM(fr ? 'fr' : 'en').format(_selectedMonth!)
                    : fr
                    ? 'Choisir un mois'
                    : 'Choose a month',
              ),
              onPressed: _chooseMonth,
            ),
            IconButton(
              tooltip: fr ? 'Actualiser' : 'Refresh',
              onPressed: () => setState(_reload),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FutureBuilder<Map<String, int>>(
          future: _usage,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Text(
                fr
                    ? 'Statistiques indisponibles : ${snapshot.error}'
                    : 'Statistics unavailable: ${snapshot.error}',
              );
            }
            final values = snapshot.data ?? const <String, int>{};
            return Column(
              children: [
                _usageMetric(
                  fr ? 'Comptes terminés' : 'Completed accounts',
                  '${values['completed_accounts'] ?? 0}',
                  fr
                      ? 'Comptes actifs admissibles, au total'
                      : 'Eligible active accounts, all time',
                ),
                _usageMetric(
                  fr
                      ? 'Inscriptions terminées pendant la période'
                      : 'Registrations completed in this period',
                  '${values['completed_in_period'] ?? 0}',
                  fr
                      ? 'Par date de fin du profil'
                      : 'By profile completion date',
                ),
                _usageMetric(
                  fr ? 'Utilisateurs actifs' : 'Active users',
                  '${values['active_users'] ?? 0}',
                  fr
                      ? 'Comptes ayant ouvert l’application pendant la période'
                      : 'Accounts that opened the app during this period',
                ),
                _usageMetric(
                  fr ? 'Sessions ouvertes' : 'Sessions started',
                  '${values['sessions'] ?? 0}',
                  fr
                      ? 'Ouvertures de l’application pendant la période'
                      : 'App sessions started in this period',
                ),
                _usageMetric(
                  fr ? 'Durée moyenne par session' : 'Average session duration',
                  _duration(values['average_session_seconds'] ?? 0),
                  fr
                      ? 'Temps au premier plan mesuré pendant la période'
                      : 'Foreground time measured in this period',
                ),
                _usageMetric(
                  fr
                      ? 'Durée moyenne par utilisateur actif'
                      : 'Average time per active user',
                  _duration(values['average_user_seconds'] ?? 0),
                  fr
                      ? 'Durée cumulée par utilisateur pendant la période'
                      : 'Cumulative time per user in this period',
                ),
                _usageMetric(
                  fr ? 'Premières ouvertures Android' : 'Android first opens',
                  '${values['android_first_opens'] ?? 0}',
                  fr
                      ? 'Total conservé sur 13 mois : ${values['android_first_opens_total'] ?? 0}. Ce chiffre diffère des installations Play Store.'
                      : 'Retained 13-month total: ${values['android_first_opens_total'] ?? 0}. This differs from Play Store installs.',
                ),
                TextButton.icon(
                  onPressed: () =>
                      launchUrl(Uri.parse('https://play.google.com/console/')),
                  icon: const Icon(Icons.open_in_new),
                  label: Text(
                    fr
                        ? 'Voir les installations officielles dans Play Console'
                        : 'View official installs in Play Console',
                  ),
                ),
                Text(
                  fr
                      ? 'Le suivi commence après la mise à jour de l’application et de Supabase. Les périodes antérieures ne peuvent pas être reconstituées.'
                      : 'Tracking begins after the app and Supabase update. Earlier periods cannot be reconstructed.',
                  style: const TextStyle(color: AppColors.grayText),
                ),
              ],
            );
          },
        ),
        _SectionTitle(fr ? 'Autres totaux' : 'Other totals'),
        FutureBuilder<Map<String, int>>(
          future: MapLovRepository.instance.adminDashboardStatistics(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Text('Unable to load statistics: ${snapshot.error}');
            }
            final values = snapshot.data ?? const {};
            return GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1,
              children: _labels.entries
                  .map(
                    (entry) => _AdminMetric(
                      entry.value,
                      '${values[entry.key] ?? 0}',
                      Icons.analytics_outlined,
                    ),
                  )
                  .toList(),
            );
          },
        ),
      ],
    );
  }
}

class AdminGlobalNotificationsScreen extends StatefulWidget {
  const AdminGlobalNotificationsScreen({super.key});

  @override
  State<AdminGlobalNotificationsScreen> createState() =>
      _AdminGlobalNotificationsScreenState();
}

class _AdminGlobalNotificationsScreenState
    extends State<AdminGlobalNotificationsScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_title.text.trim().length < 2 || _body.text.trim().length < 2) return;
    setState(() => _sending = true);
    try {
      final count = await MapLovRepository.instance.sendGlobalNotification(
        _title.text,
        _body.text,
      );
      _title.clear();
      _body.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Notification sent to $count active accounts.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AppPage(
    title: 'Global notifications',
    children: [
      const Text('Send an in-app system notification to every active account.'),
      TextField(
        controller: _title,
        maxLength: 100,
        decoration: InputDecoration(labelText: context.tr('Title')),
      ),
      TextField(
        controller: _body,
        maxLength: 1000,
        maxLines: 6,
        decoration: InputDecoration(labelText: context.tr('Message')),
      ),
      FilledButton.icon(
        onPressed: _sending ? null : _send,
        icon: const Icon(Icons.send_outlined),
        label: Text(_sending ? 'Sending…' : 'Send notification'),
      ),
    ],
  );
}

class AdminAccountRecoveryScreen extends StatefulWidget {
  const AdminAccountRecoveryScreen({super.key});

  @override
  State<AdminAccountRecoveryScreen> createState() =>
      _AdminAccountRecoveryScreenState();
}

class _AdminAccountRecoveryScreenState
    extends State<AdminAccountRecoveryScreen> {
  late Future<List<Map<String, dynamic>>> _requests;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() =>
      _requests = MapLovRepository.instance.adminRecoveryRequests();

  @override
  Widget build(BuildContext context) => _AppPage(
    title: 'Account recovery',
    children: [
      const Text(
        'Cancel a pending deletion and restore the profile when the authentication account still exists.',
      ),
      _AdminFutureList(
        future: _requests,
        empty: 'No account recovery requests.',
        builder: (item) => Card(
          child: ListTile(
            leading: const Icon(Icons.restore_outlined),
            title: Text('User ${_adminShortId(item['user_id'])}'),
            subtitle: Text(
              '${item['status']} • scheduled ${_adminDate(item['scheduled_for'])}',
            ),
            trailing: item['status'] == 'completed'
                ? null
                : FilledButton.tonal(
                    onPressed: () async {
                      await MapLovRepository.instance.restoreAccount(
                        item['user_id'] as String,
                        reason: 'Restored from administrator dashboard',
                      );
                      if (mounted) setState(_reload);
                    },
                    child: const Text('Recover'),
                  ),
          ),
        ),
      ),
    ],
  );
}

class _AdminFutureList extends StatelessWidget {
  const _AdminFutureList({
    required this.future,
    required this.empty,
    required this.builder,
  });

  final Future<List<Map<String, dynamic>>> future;
  final String empty;
  final Widget Function(Map<String, dynamic>) builder;

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<Map<String, dynamic>>>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Text('Access denied or unavailable: ${snapshot.error}');
          }
          final items = snapshot.data ?? const [];
          if (items.isEmpty) return Text(empty);
          return Column(children: items.map(builder).toList());
        },
      );
}
