import 'package:intl/intl.dart';

DateTime? parseBillingDate(Object? value) {
  if (value is DateTime) return value;
  final text = value?.toString();
  if (text == null || text.isEmpty) return null;
  final hasZone = RegExp(
    r'(Z|[+-]\d{2}:?\d{2})$',
    caseSensitive: false,
  ).hasMatch(text);
  return DateTime.tryParse(hasZone ? text : '${text}Z');
}

String formatBillingDate(Object? value, String locale) {
  final date = parseBillingDate(value)?.toLocal();
  if (date == null) return '—';
  return locale.startsWith('fr')
      ? DateFormat("d MMMM y 'à' HH 'h' mm", locale).format(date)
      : DateFormat.yMMMMd(locale).add_jm().format(date);
}

String remainingBillingDuration(DateTime expiry, DateTime now, bool french) {
  final seconds = expiry.difference(now).inSeconds;
  if (seconds <= 0) return french ? 'Expiré' : 'Expired';
  final d = seconds ~/ 86400,
      h = seconds ~/ 3600 % 24,
      m = seconds ~/ 60 % 60,
      s = seconds % 60;
  if (d > 0) return '$d${french ? 'j' : 'd'} ${h}h ${m}min';
  if (h >= 3) return '${h}h ${m}min';
  if (h > 0) return '${h}h ${m}min ${s}s';
  return '${m}min ${s}s';
}

double billingTimeProgress(DateTime start, DateTime end, DateTime now) {
  final total = end.difference(start).inMilliseconds;
  return total <= 0
      ? 1
      : (now.difference(start).inMilliseconds / total).clamp(0, 1);
}
