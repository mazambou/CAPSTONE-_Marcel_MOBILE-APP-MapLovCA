part of '../../app.dart';

class SecretGardenScreen extends StatefulWidget {
  const SecretGardenScreen({super.key, this.owner, this.albumsLoader});
  final UserProfile? owner;
  final Future<List<GardenAlbumItem>> Function(String? ownerId)? albumsLoader;

  @override
  State<SecretGardenScreen> createState() => _SecretGardenScreenState();
}

class _SecretGardenScreenState extends State<SecretGardenScreen> {
  String duration = '10 min';
  late Future<List<GardenAlbumItem>> albums;
  final Set<String> requesting = {};

  @override
  void initState() {
    super.initState();
    albums = _loadAlbums();
  }

  Future<List<GardenAlbumItem>> _loadAlbums() =>
      widget.albumsLoader?.call(widget.owner?.id) ??
      MapLovRepository.instance.gardenAlbums(ownerId: widget.owner?.id);

  int? get seconds => switch (duration) {
    '5 min' => 300,
    '10 min' => 600,
    '20 min' => 1200,
    '1 hour' => 3600,
    _ => null,
  };

  bool _hasActiveAccess(GardenAlbumItem album) =>
      album.accessStatus == 'approved' &&
      (album.expiresAt == null || album.expiresAt!.isAfter(DateTime.now()));

  Future<void> _request(GardenAlbumItem album) async {
    if (album.photoCount <= 0 || requesting.contains(album.id)) return;
    if (!await _requireSubscriptionFeature(
      context,
      requirement: _SubscriptionRequirement.premiumPlus,
      feature: 'Requesting access to secret albums',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => requesting.add(album.id));
    try {
      await MapLovRepository.instance.requestGardenAccess(album.id, seconds);
      if (mounted) {
        setState(() {
          albums = _loadAlbums();
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Access request sent.')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to request access: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => requesting.remove(album.id));
    }
  }

  @override
  Widget build(BuildContext context) => _AppPage(
    title: widget.owner == null
        ? 'Secret Garden'
        : '${widget.owner!.name}’s Secret Garden',
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Image.asset(
          'assets/secret_garden/secret_garden_locked_placeholder.png',
          height: 250,
          width: double.infinity,
          fit: BoxFit.cover,
        ),
      ),
      const _SectionTitle('Private albums'),
      const Text(
        'Access is time-limited. The owner can revoke it at any time.',
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        children: ['5 min', '10 min', '20 min', '1 hour', 'Permanent']
            .map(
              (value) => ChoiceChip(
                label: Text(value),
                selected: duration == value,
                onSelected: (_) => setState(() => duration = value),
              ),
            )
            .toList(),
      ),
      const SizedBox(height: 14),
      FutureBuilder<List<GardenAlbumItem>>(
        future: albums,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return TextButton.icon(
              onPressed: () => setState(() {
                albums = _loadAlbums();
              }),
              icon: const Icon(Icons.refresh),
              label: const Text('Unable to load private albums. Retry'),
            );
          }
          final items = snapshot.data ?? const <GardenAlbumItem>[];
          if (items.isEmpty) {
            return Card(
              key: const Key('empty_secret_garden'),
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('0 photos', key: Key('empty_garden_photo_count')),
                    SizedBox(height: 8),
                    Text('No private album is available.'),
                    SizedBox(height: 12),
                    FilledButton.icon(
                      key: Key('request_empty_garden_access'),
                      onPressed: null,
                      icon: Icon(Icons.lock_open_outlined),
                      label: Text('Request access'),
                    ),
                  ],
                ),
              ),
            );
          }
          return Column(
            children: items.map((album) {
              final hasAccess = widget.owner == null || _hasActiveAccess(album);
              return Card(
                key: Key('private_album_${album.id}'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      leading: const Icon(
                        Icons.lock_outline,
                        color: AppColors.coral,
                      ),
                      title: Text(album.title),
                      subtitle: Text(
                        '${album.photoCount} private photos',
                        key: Key('album_photo_count_${album.id}'),
                      ),
                      trailing: hasAccess
                          ? const Icon(Icons.chevron_right)
                          : null,
                      onTap: hasAccess
                          ? () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    GardenViewerScreen(album: album),
                              ),
                            )
                          : null,
                    ),
                    if (!hasAccess ||
                        (album.photoCount == 0 && widget.owner != null))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        child: FilledButton.icon(
                          key: Key('request_album_access_${album.id}'),
                          onPressed:
                              album.photoCount <= 0 ||
                                  album.accessStatus == 'pending' ||
                                  requesting.contains(album.id)
                              ? null
                              : () => _request(album),
                          icon: const Icon(Icons.lock_open_outlined),
                          label: Text(
                            album.accessStatus == 'pending'
                                ? 'Pending'
                                : requesting.contains(album.id)
                                ? 'Sending…'
                                : 'Request access',
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }).toList(),
          );
        },
      ),
      if (widget.owner == null) ...[
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () =>
              Navigator.pushNamed(context, AppRoutes.gardenManagement),
          icon: const Icon(Icons.settings_outlined),
          label: const Text('Manage my Secret Garden'),
        ),
      ],
    ],
  );
}
