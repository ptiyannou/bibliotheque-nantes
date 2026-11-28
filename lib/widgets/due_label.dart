import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Pastille « à rendre dans N jours » / « en retard ».
class DueLabel extends StatelessWidget {
  const DueLabel({
    super.key,
    required this.dueDate,
    this.compact = false,
    this.today,
  });

  final DateTime dueDate;
  final bool compact;

  /// Pour les tests ; par défaut, la date du jour.
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final now = today ?? DateTime.now();
    final days = DateTime(
      dueDate.year,
      dueDate.month,
      dueDate.day,
    ).difference(DateTime(now.year, now.month, now.day)).inDays;

    final (String text, Color bg, Color fg) = switch (days) {
      < 0 => (
        days == -1 ? 'En retard d\'1 jour' : 'En retard de ${-days} jours',
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
      0 => (
        'À rendre aujourd\'hui',
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
      <= 3 => (
        days == 1 ? 'À rendre demain' : 'À rendre dans $days jours',
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      _ => (
        compact
            ? 'Prochain retour le ${DateFormat('d MMM', 'fr_FR').format(dueDate)}'
            : 'À rendre le ${DateFormat('EEEE d MMMM', 'fr_FR').format(dueDate)}',
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text, style: TextStyle(color: fg, fontSize: 13)),
    );
  }
}
