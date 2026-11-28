part of '../../app.dart';

class PlatinumFirstContactDialog extends StatelessWidget {
  const PlatinumFirstContactDialog({super.key});

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Platinum first contact'),
    content: const Text(
      'A Platinum member sent you a first message. Open the conversation directly, without an acceptance request. You are free not to reply.',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, 'later'),
        child: const Text('Later'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, 'ignore'),
        child: const Text('Ignore first contact'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, 'open'),
        child: const Text('Open conversation'),
      ),
    ],
  );
}

class PlatinumContactBanner extends StatelessWidget {
  const PlatinumContactBanner({
    super.key,
    required this.contact,
    this.onIgnore,
  });
  final PlatinumContact contact;
  final VoidCallback? onIgnore;

  @override
  Widget build(BuildContext context) => Material(
    key: const Key('platinum_contact_status'),
    color: AppColors.palePink,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Platinum first contact',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          Text(contact.label),
          if (contact.status == 'ignored')
            const Text('The recipient chose not to continue this exchange.'),
          if (contact.canIgnore)
            TextButton(
              onPressed: onIgnore,
              child: const Text('Ignore first contact'),
            ),
        ],
      ),
    ),
  );
}
