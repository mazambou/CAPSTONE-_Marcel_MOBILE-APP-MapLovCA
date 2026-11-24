part of '../../app.dart';

/// A separate reader deliberately avoids the normal chat's read receipts,
/// composer, presence updates and message mutation controls.
class AdminTestChatsPanel extends StatefulWidget {
  const AdminTestChatsPanel({super.key, this.conversationId});

  static const accountId = '4b24a37a-2fb0-44aa-a8e8-1a07eb176139';
  final String? conversationId;

  @override
  State<AdminTestChatsPanel> createState() => _AdminTestChatsPanelState();
}

class _AdminTestChatsPanelState extends State<AdminTestChatsPanel> {
  final List<Map<String, dynamic>> _items = [];
  bool _loading = false;
  bool _more = true;
  bool _failed = false;

  bool get _messages => widget.conversationId != null;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
      if (reset) _items.clear();
    });
    try {
      final page = await MapLovRepository.instance.adminTestChats(
        conversationId: widget.conversationId,
        offset: _items.length,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(page);
        _more = page.length == 100;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('Read-only test account conversations'),
      const SelectableText(AdminTestChatsPanel.accountId),
      Align(
        alignment: Alignment.centerRight,
        child: IconButton(
          tooltip: context.tr('Refresh'),
          onPressed: _loading ? null : () => _load(reset: true),
          icon: const Icon(Icons.refresh),
        ),
      ),
      for (final item in _items)
        if (_messages)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${item['sender_id'] == AdminTestChatsPanel.accountId ? context.tr('Test account') : item['sender_name'] ?? context.tr('MapLov member')} • ${_adminDateTime(item['created_at'])}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  if (item['deleted_at'] != null)
                    const Text('Deleted message')
                  else ...[
                    if ((item['body'] as String? ?? '').isNotEmpty)
                      SelectableText(item['body'] as String),
                    if (item['kind'] != 'text' && item['kind'] != 'system')
                      Text('${context.tr('Attachment')} (${item['kind']})'),
                  ],
                ],
              ),
            ),
          )
        else
          Card(
            child: ListTile(
              leading: const Icon(Icons.chat_bubble_outline),
              title: Text(item['partner_name'] as String? ?? 'MapLov member'),
              subtitle: Text(_adminDateTime(item['last_message_at'])),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => _AppPage(
                    title:
                        item['partner_name'] as String? ?? 'Test account chats',
                    children: [
                      AdminTestChatsPanel(conversationId: item['id'] as String),
                    ],
                  ),
                ),
              ),
            ),
          ),
      if (_loading) const Center(child: CircularProgressIndicator()),
      if (_failed) ...[
        const Text('Unable to load chats.'),
        OutlinedButton(onPressed: _load, child: const Text('Retry')),
      ],
      if (!_loading && !_failed && _items.isEmpty)
        Text(_messages ? 'No messages yet.' : 'No conversations yet.'),
      if (!_loading && !_failed && _more)
        OutlinedButton(
          onPressed: _load,
          child: Text(_messages ? 'Load more messages' : 'Load more chats'),
        ),
    ],
  );
}
