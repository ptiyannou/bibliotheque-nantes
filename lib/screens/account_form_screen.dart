import 'package:barcode_widget/barcode_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/library_service.dart';
import '../models/barcode_format.dart';
import '../models/library_account.dart';
import '../state/accounts_controller.dart';

/// Ajout ou modification d'une carte.
class AccountFormScreen extends StatefulWidget {
  const AccountFormScreen({super.key, this.existing});

  final LibraryAccount? existing;

  @override
  State<AccountFormScreen> createState() => _AccountFormScreenState();
}

class _AccountFormScreenState extends State<AccountFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _card;
  final _password = TextEditingController();
  late CardBarcodeFormat _format;
  bool _obscure = true;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.existing?.holderName);
    _card = TextEditingController(text: widget.existing?.cardNumber);
    _format = widget.existing?.barcodeFormat ?? CardBarcodeFormat.defaultFormat;
    _card.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _card.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final controller = context.read<AccountsController>();
    try {
      if (_isEdit) {
        await controller.updateAccount(
          widget.existing!.copyWith(
            holderName: _name.text.trim(),
            barcodeFormat: _format,
          ),
          newPassword: _password.text,
        );
        if (_password.text.isNotEmpty) {
          controller.refreshLoans(widget.existing!.id);
        }
      } else {
        final account = await controller.addAccount(
          holderName: _name.text,
          cardNumber: _card.text,
          password: _password.text,
          barcodeFormat: _format,
        );
        controller.refreshLoans(account.id);
      }
      if (mounted) Navigator.of(context).pop();
    } on InvalidCredentialsException catch (e) {
      setState(() => _error = e.toString());
    } on LibraryUnavailableException catch (e) {
      setState(() => _error = e.toString());
    } on StateError catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmDelete() async {
    final account = widget.existing!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Supprimer la carte de ${account.holderName} ?'),
        content: const Text(
          'La carte et son mot de passe seront effacés de ce téléphone. '
          'Le compte à la bibliothèque n\'est pas touché.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await context.read<AccountsController>().removeAccount(account.id);
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final number = normalizeCardNumber(_card.text);
    final preview =
        validateCardNumber(number) == null &&
        _format.canEncode(_format.dataFor(number));

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Modifier la carte' : 'Ajouter une carte'),
        actions: [
          if (_isEdit)
            IconButton(
              tooltip: 'Supprimer la carte',
              icon: const Icon(Icons.delete_outline),
              onPressed: _saving ? null : _confirmDelete,
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              key: const Key('name'),
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Prénom',
                hintText: 'Ex. Léa',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Saisis un prénom.' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('card'),
              controller: _card,
              enabled: !_isEdit,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Numéro de carte',
                helperText: '10 chiffres, sous le code-barres de la carte',
                border: OutlineInputBorder(),
              ),
              validator: validateCardNumber,
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('password'),
              controller: _password,
              obscureText: _obscure,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: _isEdit
                    ? 'Nouveau mot de passe (facultatif)'
                    : 'Mot de passe du compte lecteur',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Afficher' : 'Masquer',
                  icon: Icon(
                    _obscure ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              validator: (v) => (!_isEdit && (v == null || v.isEmpty))
                  ? 'Saisis le mot de passe.'
                  : null,
            ),
            const SizedBox(height: 4),
            Text(
              'Le mot de passe est chiffré sur ce téléphone (Trousseau iOS ou '
              'Keystore Android) et n\'est jamais partagé.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 24),
            Text(
              'Format du code-barres',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<CardBarcodeFormat>(
              isExpanded: true,
              initialValue: _format,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                helperText: 'ITF comme sur la carte ; à changer seulement si le lecteur ne lit pas le code',
              ),
              items: [
                for (final f in CardBarcodeFormat.values)
                  DropdownMenuItem(value: f, child: Text(f.label)),
              ],
              onChanged: (f) => setState(() => _format = f ?? _format),
            ),
            if (preview) ...[
              const SizedBox(height: 16),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(12),
                height: 100,
                child: BarcodeWidget(
                  barcode: _format.barcode,
                  data: _format.dataFor(number),
                  color: Colors.black,
                  style: const TextStyle(color: Colors.black),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(_isEdit ? 'Enregistrer' : 'Vérifier et ajouter'),
            ),
          ],
        ),
      ),
    );
  }
}
