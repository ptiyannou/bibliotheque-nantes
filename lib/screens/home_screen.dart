import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/library_account.dart';
import '../models/reservation.dart';
import '../state/accounts_controller.dart';
import '../widgets/due_label.dart';
import '../widgets/fetched_at.dart';
import 'account_form_screen.dart';
import 'barcode_screen.dart';
import 'loans_screen.dart';

/// Liste des cartes de la famille.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.demoMode = false});

  final bool demoMode;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _refreshedOnce = false;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AccountsController>();
    if (controller.isLoaded &&
        !_refreshedOnce &&
        controller.refreshesOnLaunch) {
      _refreshedOnce = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => controller.refreshAll(),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cartes de la famille'),
        actions: [
          if (controller.accounts.isNotEmpty)
            controller.isRefreshingAll
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : IconButton(
                    tooltip: 'Tout mettre à jour',
                    icon: const Icon(Icons.sync),
                    onPressed: controller.refreshAll,
                  ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(context),
        icon: const Icon(Icons.add),
        label: const Text('Ajouter une carte'),
      ),
      body: Column(
        children: [
          if (widget.demoMode) const _DemoBanner(),
          Expanded(
            child: !controller.isLoaded
                ? const Center(child: CircularProgressIndicator())
                : controller.accounts.isEmpty
                ? const _EmptyState()
                : RefreshIndicator(
                    onRefresh: controller.refreshAll,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                      itemCount: controller.accounts.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, i) =>
                          _AccountCard(account: controller.accounts[i]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  void _openForm(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const AccountFormScreen()));
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.account});

  final LibraryAccount account;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AccountsController>();
    final state = controller.loansOf(account.id);
    final theme = Theme.of(context);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => LoansScreen(accountId: account.id),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: theme.colorScheme.tertiaryContainer,
                foregroundColor: theme.colorScheme.onTertiaryContainer,
                child: Text(
                  account.holderName.isEmpty
                      ? '?'
                      : account.holderName.characters.first.toUpperCase(),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.holderName,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Carte ${account.cardNumber}',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 6),
                    _LoansSummary(state: state),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Afficher le code-barres',
                iconSize: 28,
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    fullscreenDialog: true,
                    builder: (_) => BarcodeScreen(account: account),
                  ),
                ),
                icon: const Icon(Icons.qr_code_2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoansSummary extends StatelessWidget {
  const _LoansSummary({required this.state});

  final LoansState state;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    final latest = state.latest;
    final error = switch (state) {
      LoansError(:final message) => message,
      _ => null,
    };
    final loading = state is LoansLoading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (latest == null && loading)
          Text('Mise à jour des emprunts…', style: style)
        else if (latest == null && error == null)
          Text('Touche ⟳ pour voir les emprunts', style: style)
        else if (latest != null && latest.loans.isEmpty)
          Text('Aucun emprunt en cours', style: style)
        else if (latest != null)
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                latest.loans.length == 1
                    ? '1 emprunt'
                    : '${latest.loans.length} emprunts',
                style: style,
              ),
              DueLabel(dueDate: latest.loans.first.dueDate, compact: true),
            ],
          ),
        if (latest?.reservations case final resv? when resv.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              _resvSummary(resv),
              style: style?.copyWith(
                color: resv.any((r) => r.readyForPickup)
                    ? Theme.of(context).colorScheme.primary
                    : null,
                fontWeight: resv.any((r) => r.readyForPickup)
                    ? FontWeight.w600
                    : null,
              ),
            ),
          ),
        if (error != null)
          Text(
            error,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: Theme.of(context).colorScheme.error),
          )
        else if (latest != null && !loading)
          Text(
            'Mis à jour ${formatFetchedAt(latest.fetchedAt)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }
}

String _resvSummary(List<Reservation> resv) {
  final ready = resv.where((r) => r.readyForPickup).length;
  final n = resv.length;
  final base = n == 1 ? '1 réservation' : '$n réservations';
  if (ready == 0) return base;
  return ready == 1 ? '$base · 1 à retirer' : '$base · $ready à retirer';
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.local_library_outlined,
              size: 64,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'Aucune carte pour l\'instant',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Ajoute la carte de bibliothèque de chaque membre de la famille '
              'pour voir ses emprunts et afficher son code-barres au comptoir.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _DemoBanner extends StatelessWidget {
  const _DemoBanner();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: scheme.tertiaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        'Démo : les emprunts affichés sont fictifs. Les codes-barres, eux, '
        'utilisent les vrais numéros de carte.',
        style: TextStyle(color: scheme.onTertiaryContainer),
      ),
    );
  }
}
