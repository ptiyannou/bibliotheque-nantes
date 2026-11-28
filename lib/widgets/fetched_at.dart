import 'package:intl/intl.dart';

/// « à l'instant », « il y a 5 min », « aujourd'hui à 14:05 », « le 27 nov. à 09:12 ».
String formatFetchedAt(DateTime at, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final diff = n.difference(at);
  if (diff.inMinutes < 1) return 'à l\'instant';
  if (diff.inMinutes < 60) return 'il y a ${diff.inMinutes} min';
  final time = DateFormat('HH:mm', 'fr_FR').format(at);
  if (at.year == n.year && at.month == n.month && at.day == n.day) {
    return 'aujourd\'hui à $time';
  }
  return 'le ${DateFormat('d MMM', 'fr_FR').format(at)} à $time';
}
