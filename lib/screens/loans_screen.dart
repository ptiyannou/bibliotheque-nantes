import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/loan.dart';
import '../models/reservation.dart';
import '../state/accounts_controller.dart';
import '../widgets/due_label.dart';
import '../widgets/fetched_at.dart';
import 'account_form_screen.dart';
import 'barcode_screen.dart';

/// Emprunts en cours d'une carte.
class LoansScreen extends StatelessWidget {
  const LoansScreen({super.key, required this.accountId});

  final String accountId;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AccountsController>();
    final account = controller.byId(accountId);
    if (account == null) {
      // Le compte vient d'être supprimé.
      return const Scaffold();
    }
    final state = controller.loansOf(accountId);

    return Scaffold(
      appBar: AppBar(
        title: Text(account.holderName),
        actions: [
          IconButton(
            tooltip: 'Mettre à jour',
            icon: const Icon(Icons.sync),
            onPressed: state is LoansLoading
                ? null
                : () => controller.refreshLoans(accountId),
          ),
          IconButton(
            tooltip: 'Modifier la carte',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AccountFormScreen(existing: account),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (_) => BarcodeScreen(account: account),
          ),
        ),
        icon: const Icon(Icons.qr_code_2),
        label: const Text('Code-barres'),
      ),
      body: RefreshIndicator(
        onRefresh: () => controller.refreshLoans(accountId),
        child: _body(context, state, () => controller.refreshLoans(accountId)),
      ),
    );
  }
}

Widget _body(BuildContext context, LoansState state, VoidCallback onRetry) {
  final latest = state.latest;
  final banner = switch (state) {
    LoansLoading() => const LinearProgressIndicator(),
    LoansError(:final message, :final invalidCredentials) => MaterialBanner(
      content: Text(
        invalidCredentials
            ? '$message Modifie la carte pour mettre à jour le mot de passe.'
            : message,
      ),
      leading: Icon(invalidCredentials ? Icons.lock_outline : Icons.cloud_off),
      actions: [TextButton(onPressed: onRetry, child: const Text('Réessayer'))],
    ),
    _ => null,
  };
  final List<Widget> children;
  if (latest == null) {
    children = [
      const SizedBox(height: 64),
      Icon(Icons.sync, size: 56, color: Theme.of(context).colorScheme.primary),
      const SizedBox(height: 16),
      Text(
        state is LoansLoading
            ? 'Connexion au site de la bibliothèque…'
            : 'Touche « Mettre à jour » pour lire les emprunts sur le site '
                  'de la bibliothèque.',
        textAlign: TextAlign.center,
      ),
    ];
  } else if (latest.loans.isEmpty) {
    children = <Widget>[
      const SizedBox(height: 64),
      Icon(
        Icons.menu_book_outlined,
        size: 56,
        color: Theme.of(context).colorScheme.primary,
      ),
      const SizedBox(height: 16),
      const Text(
        'Aucun emprunt en cours sur cette carte.',
        textAlign: TextAlign.center,
      ),
    ];
  } else {
    children = <Widget>[
      for (final loan in latest.loans) ...[
        _LoanTile(loan: loan),
        const SizedBox(height: 8),
      ],
    ];
  }
  final resv = latest?.reservations;
  if (resv != null && resv.isNotEmpty) {
    children.addAll([
      const SizedBox(height: 16),
      Text('Réservations', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      for (final r in resv) ...[
        _ReservationTile(reservation: r),
        const SizedBox(height: 8),
      ],
    ]);
  }
  return ListView(
    padding: EdgeInsets.zero,
    children: [
      ?banner,
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...children,
            if (latest != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Mis à jour ${formatFetchedAt(latest.fetchedAt)}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

class _LoanTile extends StatelessWidget {
  const _LoanTile({required this.loan});

  final Loan loan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle = [
      if (loan.author != null) loan.author!,
      if (loan.documentType != null) loan.documentType!,
    ].join(' · ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Cover(url: loan.coverUrl, title: loan.title),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ..._titleLines(theme, loan.title, loan.series),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(subtitle, style: theme.textTheme.bodyMedium),
                  ],
                  if (loan.branch != null) ...[
                    const SizedBox(height: 2),
                    Text(loan.branch!, style: theme.textTheme.bodySmall),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      DueLabel(dueDate: loan.dueDate),
                      if (loan.loanDate != null)
                        Text(
                          'Emprunté le ${DateFormat('d MMM', 'fr_FR').format(loan.loanDate!)}',
                          style: theme.textTheme.bodySmall,
                        ),
                      if (loan.renewable)
                        Text('Prolongeable', style: theme.textTheme.bodySmall),
                    ],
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

class _ReservationTile extends StatelessWidget {
  const _ReservationTile({required this.reservation});

  final Reservation reservation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = reservation;
    final scheme = theme.colorScheme;
    final String state;
    if (r.readyForPickup) {
      final day = DateFormat('d MMM', 'fr_FR');
      if (r.pickupUntil != null) {
        state = 'À retirer jusqu\'au ${day.format(r.pickupUntil!)}';
      } else if (r.heldSince != null) {
        state = 'À retirer · mis de côté le ${day.format(r.heldSince!)}';
      } else {
        state = 'À retirer';
      }
    } else if (r.position != null) {
      final rank = r.position == 1
          ? 'Prochain sur la liste'
          : '${r.position}e sur la liste';
      state = r.status != null ? '${r.status} · $rank' : rank;
    } else {
      state = r.status ?? 'En attente';
    }
    return Card(
      color: r.readyForPickup ? scheme.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Cover(url: r.coverUrl, title: r.title),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ..._titleLines(theme, r.title, r.series),
                  if (r.author != null) ...[
                    const SizedBox(height: 2),
                    Text(r.author!, style: theme.textTheme.bodyMedium),
                  ],
                  if (r.branch != null) ...[
                    const SizedBox(height: 2),
                    Text(r.branch!, style: theme.textTheme.bodySmall),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        r.readyForPickup
                            ? Icons.inventory_2_outlined
                            : Icons.schedule,
                        size: 18,
                        color: r.readyForPickup ? scheme.primary : null,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          state,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: r.readyForPickup
                                ? FontWeight.w600
                                : null,
                          ),
                        ),
                      ),
                    ],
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

/// Série (petite ligne au-dessus) puis titre. Si le titre n'est que le nom
/// de la série, on n'affiche que la série avec son numéro.
List<Widget> _titleLines(ThemeData theme, String title, String? series) {
  if (series == null) {
    return [Text(title, style: theme.textTheme.titleMedium)];
  }
  if (series == title || series.startsWith('$title · ')) {
    return [Text(series, style: theme.textTheme.titleMedium)];
  }
  return [
    Text(
      series,
      style: theme.textTheme.labelLarge?.copyWith(
        color: theme.colorScheme.primary,
      ),
    ),
    const SizedBox(height: 2),
    Text(title, style: theme.textTheme.titleMedium),
  ];
}

/// Vignette de couverture ; un toucher l'ouvre en grand.
class _Cover extends StatelessWidget {
  const _Cover({required this.url, required this.title});

  final String? url;
  final String title;

  static const _w = 56.0;
  static const _h = 80.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      width: _w,
      height: _h,
      color: scheme.surfaceContainerHighest,
      child: Icon(Icons.menu_book_outlined, color: scheme.onSurfaceVariant),
    );
    final image = url == null
        ? placeholder
        : Image.network(
            url!,
            width: _w,
            height: _h,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder,
            loadingBuilder: (_, child, progress) =>
                progress == null ? child : placeholder,
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: url == null
          ? image
          : InkWell(
              onTap: () => showDialog<void>(
                context: context,
                builder: (context) => Dialog(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    child: Image.network(
                      url!,
                      fit: BoxFit.contain,
                      semanticLabel: 'Couverture de $title',
                      errorBuilder: (_, _, _) => const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('Couverture indisponible'),
                      ),
                    ),
                  ),
                ),
              ),
              child: image,
            ),
    );
  }
}
