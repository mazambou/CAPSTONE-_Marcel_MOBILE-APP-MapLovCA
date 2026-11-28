part of '../../app.dart';

class PublicProfileScreen extends StatefulWidget {
  const PublicProfileScreen({super.key, this.profile});

  final UserProfile? profile;

  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  String _blockState = 'checking';
  Timer? _blockRefreshTimer;
  late bool liked = widget.profile?.likedByMe ?? false;
  FriendshipItem? friendship;
  bool friendshipLoading = true;
  Future<List<GardenAlbumItem>>? _privateAlbums;

  @override
  void initState() {
    super.initState();
    if (AuthService.instance.needsEmailVerificationReminder) return;
    _reloadPrivateAlbums();
    final id = widget.profile?.id;
    if (id != null && id.isNotEmpty) {
      unawaited(_refreshBlockState(id));
      _blockRefreshTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => unawaited(_refreshBlockState(id)),
      );
    } else {
      _blockState = 'none';
    }
    if (id != null && id.isNotEmpty) {
      unawaited(MapLovRepository.instance.recordProfileView(id));
    }
    unawaited(_loadFriendship());
  }

  @override
  void dispose() {
    _blockRefreshTimer?.cancel();
    super.dispose();
  }

  void _reloadPrivateAlbums() {
    _privateAlbums = MapLovRepository.instance.gardenAlbums(
      ownerId: (widget.profile ?? demoProfileOrUnavailable).id,
    );
  }

  Future<void> _refreshBlockState(String id) async {
    try {
      final state = await MapLovRepository.instance.chatBlockState(id);
      if (mounted) setState(() => _blockState = state);
    } catch (_) {
      if (mounted) setState(() => _blockState = 'unavailable');
    }
  }

  Future<bool> _allowProfileAction(String action) async {
    final id = widget.profile?.id;
    if (id == null) return true;
    final state = await MapLovRepository.instance.chatBlockState(id);
    if (mounted) setState(() => _blockState = state);
    final notice = _blockedActionText(state, action);
    if (notice == null) return true;
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(notice)));
    }
    return false;
  }

  Future<void> _toggleLike(UserProfile profile) async {
    if (!await _allowProfileAction('other') || !mounted) return;
    final result = await _toggleProfileLikeFromDetails(context, profile);
    if (result != null && mounted) setState(() => liked = result.liked);
  }

  Future<void> _loadFriendship() async {
    final profile = widget.profile ?? demoProfileOrUnavailable;
    try {
      final loaded = await MapLovRepository.instance.friendshipWith(
        profile.id,
        profile: profile,
      );
      if (mounted) setState(() => friendship = loaded);
    } catch (_) {
      if (mounted) setState(() => friendship = null);
    } finally {
      if (mounted) setState(() => friendshipLoading = false);
    }
  }

  Future<bool> _confirmRemoveFriend(UserProfile profile) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Remove ${profile.name} from friends?'),
          content: const Text(
            'You can send a new friend request later if you change your mind.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Remove friend'),
            ),
          ],
        ),
      ) ??
      false;

  Future<bool?> _chooseRequestResponse(UserProfile profile) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Friend request from ${profile.name}'),
      content: const Text('Would you like to accept this request?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Decline'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Accept'),
        ),
      ],
    ),
  );

  Future<void> _friendAction(UserProfile profile) async {
    if (!await _allowProfileAction('other')) return;
    if (friendshipLoading) return;
    setState(() => friendshipLoading = true);
    try {
      final current = friendship;
      String confirmation;
      if (current == null) {
        await MapLovRepository.instance.sendFriendRequest(profile.id);
        confirmation = 'Friend request sent.';
      } else if (current.status == 'accepted') {
        if (!await _confirmRemoveFriend(profile)) return;
        await MapLovRepository.instance.removeFriendship(current.id);
        confirmation = 'Friend removed.';
      } else if (current.sentByMe) {
        await MapLovRepository.instance.removeFriendship(
          current.id,
          cancel: true,
        );
        confirmation = 'Friend request cancelled.';
      } else {
        final accept = await _chooseRequestResponse(profile);
        if (accept == null) return;
        await MapLovRepository.instance.respondToFriendRequest(
          current.id,
          accept,
        );
        confirmation = accept
            ? 'Friend request accepted.'
            : 'Friend request declined.';
      }
      if (!mounted) return;
      friendship = await MapLovRepository.instance.friendshipWith(
        profile.id,
        profile: profile,
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(confirmation)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to update friendship: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => friendshipLoading = false);
    }
  }

  String get _friendActionLabel {
    final current = friendship;
    if (current == null) return 'Add friend';
    if (current.status == 'accepted') return 'Remove friend';
    return current.sentByMe ? 'Cancel request' : 'Respond';
  }

  IconData get _friendActionIcon {
    final current = friendship;
    if (current == null) return Icons.person_add_alt;
    if (current.status == 'accepted') return Icons.person_remove_outlined;
    return current.sentByMe
        ? Icons.cancel_schedule_send_outlined
        : Icons.how_to_reg;
  }

  @override
  Widget build(BuildContext context) {
    if (AuthService.instance.needsEmailVerificationReminder) {
      return const _EmailVerificationRequiredPage();
    }
    final selectedProfile = widget.profile ?? demoProfileOrUnavailable;
    if (_blockState == 'checking') {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final blockedNotice = _blockedActionText(_blockState, 'profile');
    if (blockedNotice != null || _blockState == 'unavailable') {
      return _AppPage(
        title: 'Profil',
        children: [
          Text(blockedNotice ?? 'Ce profil n’est pas disponible.'),
          TextButton(
            onPressed: () => _refreshBlockState(selectedProfile.id),
            child: const Text('Actualiser'),
          ),
        ],
      );
    }
    return _AppPage(
      title: '${selectedProfile.name}, ${selectedProfile.age}',
      children: [
        GestureDetector(
          key: Key('public_profile_photo_${selectedProfile.name}'),
          onTap: () async {
            if (!await _allowProfileAction('other') || !context.mounted) return;
            if (!await _requireProfilePhotos(context, minimum: 1) ||
                !context.mounted) {
              return;
            }
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PhotoViewerScreen(profile: selectedProfile),
              ),
            );
          },
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              border: selectedProfile.isArrivingSoon
                  ? Border.all(color: const Color(0xFFD4AF37), width: 3)
                  : null,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: SizedBox(
                height: 360,
                width: double.infinity,
                child: profileImage(selectedProfile),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          children: [
            Chip(
              avatar: Icon(
                selectedProfile.isFaceVerified
                    ? Icons.check_circle
                    : Icons.remove_circle,
                color: selectedProfile.isFaceVerified
                    ? const Color(0xFF008A22)
                    : const Color(0xFFEF7600),
                size: 20,
              ),
              label: Text(
                context.tr(
                  selectedProfile.isFaceVerified
                      ? 'Profile verified'
                      : 'Profile not verified',
                ),
              ),
            ),
            if (!selectedProfile.isFaceVerified)
              Chip(
                avatar: Icon(
                  selectedProfile.photoIsVerified(0)
                      ? Icons.check_circle
                      : Icons.remove_circle,
                  color: selectedProfile.photoIsVerified(0)
                      ? const Color(0xFF008A22)
                      : const Color(0xFFEF7600),
                  size: 20,
                ),
                label: Text(
                  context.tr(
                    selectedProfile.photoIsVerified(0)
                        ? 'Photo verified'
                        : 'Photo not verified',
                  ),
                ),
              ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${selectedProfile.name}, ${selectedProfile.age}',
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (selectedProfile.isPlatinum)
                    const Chip(
                      avatar: Icon(Icons.diamond_outlined, size: 18),
                      label: Text('Platinum'),
                    )
                  else if (selectedProfile.isVip)
                    const _VipBadge(),
                ],
              ),
            ),
            ActionChip(
              avatar: const Icon(
                Icons.favorite,
                color: AppColors.coral,
                size: 18,
              ),
              label: Text('${selectedProfile.compatibilityScore}%'),
              onPressed: () async {
                if (!await _allowProfileAction('other') || !context.mounted) {
                  return;
                }
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        CompatibilityDetailsScreen(profile: selectedProfile),
                  ),
                );
              },
            ),
          ],
        ),
        Text(
          '${selectedProfile.country}${selectedProfile.city.isEmpty ? '' : ', ${selectedProfile.city}'}',
          style: const TextStyle(color: AppColors.grayText),
        ),
        if (selectedProfile.showsOriginOnProfile &&
            selectedProfile.originCountry.isNotEmpty)
          Text(
            'Originally from ${selectedProfile.originCountry}${selectedProfile.originCity.isEmpty ? '' : ', ${selectedProfile.originCity}'}',
            style: const TextStyle(color: AppColors.grayText),
          ),
        if (selectedProfile.isArrivingSoon)
          Container(
            key: const Key('public_profile_arriving_soon'),
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF6D6),
              border: Border.all(color: const Color(0xFFD4AF37)),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(Icons.flight_land, color: Color(0xFF8A6800)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '✈️ Arrive bientôt à ${selectedProfile.arrivalDestinationLabel}'
                    '${selectedProfile.arrivalMonth == null ? '' : ' • ${DateFormat.yMMMM().format(selectedProfile.arrivalMonth!)}'}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            key: Key('public_profile_like_${selectedProfile.name}'),
            onPressed: () => _toggleLike(selectedProfile),
            icon: Transform.scale(
              scale: 1.35,
              child: Icon(liked ? Icons.favorite : Icons.favorite_border),
            ),
            label: Text(liked ? 'Liked' : 'Like profile'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.deepPink,
            ),
          ),
        ),
        const _SectionTitle('About'),
        Text(
          selectedProfile.bio.isEmpty
              ? 'Warm, curious and always ready to discover a new neighbourhood or live concert.'
              : selectedProfile.bio,
        ),
        const _SectionTitle('Interests'),
        const Wrap(
          spacing: 8,
          children: [
            Chip(label: Text('Travel')),
            Chip(label: Text('Music')),
            Chip(label: Text('Coffee')),
            Chip(label: Text('Hiking')),
          ],
        ),
        const _SectionTitle('Photo albums'),
        Row(
          children: [
            Expanded(
              child: _ProfileAlbumCard(
                key: const Key('public_photos_album'),
                title: 'Public Photos',
                subtitle: 'Visible to everyone',
                imagePath: selectedProfile.imagePath,
                icon: Icons.photo_library_outlined,
                onTap: () async {
                  if (!await _allowProfileAction('other') || !context.mounted) {
                    return;
                  }
                  if (!await _requireProfilePhotos(context, minimum: 1) ||
                      !context.mounted) {
                    return;
                  }
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          PhotoViewerScreen(profile: selectedProfile),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FutureBuilder<List<GardenAlbumItem>>(
                future: _privateAlbums,
                builder: (context, snapshot) => _ProfileAlbumCard(
                  key: const Key('secret_garden_album'),
                  title: 'Secret Garden',
                  showPhotoCount: true,
                  photoCount: snapshot.hasData
                      ? snapshot.data!.fold<int>(
                          0,
                          (total, album) => total + album.photoCount,
                        )
                      : null,
                  subtitle: 'Permission required',
                  imagePath:
                      'assets/secret_garden/secret_garden_locked_placeholder.png',
                  icon: Icons.lock_outline,
                  locked: true,
                  onTap: () async {
                    if (!await _allowProfileAction('other') ||
                        !context.mounted) {
                      return;
                    }
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            SecretGardenScreen(owner: selectedProfile),
                      ),
                    ).then((_) {
                      if (mounted) setState(_reloadPrivateAlbums);
                    });
                  },
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('public_profile_friend_action'),
                onPressed: friendshipLoading
                    ? null
                    : () => _friendAction(selectedProfile),
                icon: friendshipLoading
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(_friendActionIcon),
                label: Text(
                  friendshipLoading ? 'Loading…' : _friendActionLabel,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('public_profile_report_action'),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ReportUserScreen(profile: selectedProfile),
                  ),
                ),
                icon: const Icon(Icons.flag_outlined),
                label: Text(context.tr('Report profile')),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () async {
              if (!await _allowProfileAction('message') || !context.mounted) {
                return;
              }
              final id = await MapLovRepository.instance.startConversation(
                selectedProfile.id,
              );
              if (context.mounted) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatScreen(
                      conversationId: id,
                      profile: selectedProfile,
                    ),
                  ),
                );
              }
            },
            icon: const Icon(Icons.chat_bubble_outline),
            label: const Text('Message'),
          ),
        ),
      ],
    );
  }
}

class _ProfileAlbumCard extends StatelessWidget {
  const _ProfileAlbumCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.imagePath,
    required this.icon,
    required this.onTap,
    this.locked = false,
    this.showPhotoCount = false,
    this.photoCount,
  });

  final String title;
  final String subtitle;
  final String imagePath;
  final IconData icon;
  final VoidCallback onTap;
  final bool locked;
  final bool showPhotoCount;
  final int? photoCount;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                imagePath.startsWith('http')
                    ? Image.network(
                        imagePath,
                        height: 128,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      )
                    : Image.asset(
                        imagePath,
                        height: 128,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                if (locked)
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.64),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.lock, color: Colors.white),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, color: AppColors.coral, size: 18),
                      const SizedBox(width: 5),
                      Expanded(
                        child: showPhotoCount
                            ? Wrap(
                                spacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    photoCount == null
                                        ? '…'
                                        : '$photoCount photos',
                                    key: const Key('secret_garden_photo_count'),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.grayText,
                                    ),
                                  ),
                                ],
                              )
                            : Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.grayText,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
