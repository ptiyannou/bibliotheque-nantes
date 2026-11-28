import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/loan.dart';
import '../state/accounts_controller.dart';
import '../widgets/due_label.dart';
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
        child: switch (state) {
          LoansIdle() ||
          LoansLoading() => const Center(child: CircularProgressIndicator()),
          LoansError(:final message, :final invalidCredentials) => _Message(
            icon: invalidCredentials ? Icons.lock_outline : Icons.cloud_off,
            text: invalidCredentials
                ? '$message\nModifie la carte pour mettre à jour le mot de passe.'
                : message,
            onRetry: () => controller.refreshLoans(accountId),
          ),
          LoansLoaded(:final loans) when loans.isEmpty => _Message(
            icon: Icons.menu_book_outlined,
            text: 'Aucun emprunt en cours sur cette carte.',
            onRetry: () => controller.refreshLoans(accountId),
          ),
          LoansLoaded(:final loans) => ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            itemCount: loans.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) => _LoanTile(loan: loans[i]),
          ),
        },
      ),
    );
  }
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
            if (loan.coverUrl != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Image.network(
                  loan.coverUrl!,
                  width: 56,
                  height: 80,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox(width: 56),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(loan.title, style: theme.textTheme.titleMedium),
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

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.text,
    required this.onRetry,
  });

  final IconData icon;
  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    // ListView pour que le « tirer pour rafraîchir » fonctionne aussi ici.
    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        const SizedBox(height: 48),
        Icon(icon, size: 56, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 16),
        Text(text, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        Center(
          child: OutlinedButton(
            onPressed: onRetry,
            child: const Text('Réessayer'),
          ),
        ),
      ],
    );
  }
}
