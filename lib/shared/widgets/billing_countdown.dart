import 'dart:async';
import 'package:flutter/material.dart';
import '../../services/billing_time.dart';

class BillingCountdown extends StatefulWidget {
  const BillingCountdown({super.key, required this.expiresAt, this.startsAt});
  final DateTime expiresAt;
  final DateTime? startsAt;
  @override
  State<BillingCountdown> createState() => _BillingCountdownState();
}

class _BillingCountdownState extends State<BillingCountdown> {
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
      if (!widget.expiresAt.isAfter(DateTime.now())) _timer?.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final now = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.startsAt?.isAfter(now) == true)
          Text(
            '${locale.startsWith('fr') ? 'Programmé pour le' : 'Scheduled for'} ${formatBillingDate(widget.startsAt, locale)}',
          ),
        Text(
          remainingBillingDuration(
            widget.expiresAt,
            now,
            locale.startsWith('fr'),
          ),
        ),
        const SizedBox(height: 5),
        if (widget.startsAt != null)
          LinearProgressIndicator(
            value: billingTimeProgress(widget.startsAt!, widget.expiresAt, now),
          ),
        const SizedBox(height: 5),
        Text(
          '${locale.startsWith('fr') ? 'Expire le' : 'Expires on'} ${formatBillingDate(widget.expiresAt, locale)}',
        ),
      ],
    );
  }
}
