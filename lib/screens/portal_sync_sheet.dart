import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../data/library_service.dart';
import '../data/portal/portal_loans_parser.dart';
import '../data/portal/portal_scripts.dart';
import '../models/loan.dart';

sealed class PortalSyncResult {
  const PortalSyncResult();
}

class PortalSyncLoans extends PortalSyncResult {
  const PortalSyncLoans(this.loans);
  final List<Loan> loans;
}

class PortalSyncInvalidCredentials extends PortalSyncResult {
  const PortalSyncInvalidCredentials();
}

class PortalSyncFailed extends PortalSyncResult {
  const PortalSyncFailed(this.reason);
  final String reason;
}

/// Feuille qui affiche le vrai site « Mon compte », s'y connecte avec la
/// carte demandée et renvoie les emprunts lus.
class PortalSyncSheet extends StatefulWidget {
  const PortalSyncSheet({super.key, required this.credentials});

  final LibraryCredentials credentials;

  @override
  State<PortalSyncSheet> createState() => _PortalSyncSheetState();
}

class _PortalSyncSheetState extends State<PortalSyncSheet> {
  late final WebViewController _web;
  String _status = 'Ouverture du site de la bibliothèque…';
  bool _needsHelp = false;
  bool _done = false;
  bool _askedLoans = false;
  final List<String> _apiSeen = [];
  bool _reloaded = false;
  bool _askedAgain = false;
  Timer? _helpTimer;
  Timer? _loansTimer;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        PortalScripts.channel,
        onMessageReceived: _onMessage,
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) => _inject(),
          onNavigationRequest: (req) {
            // Le cadre principal reste sur le site de la bibliothèque.
            final host = Uri.tryParse(req.url)?.host ?? '';
            if (!req.isMainFrame || host == PortalScripts.host) {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
          onWebResourceError: (err) {
            if (err.isForMainFrame ?? false) {
              _finish(const PortalSyncFailed('réseau'));
            }
          },
        ),
      );
    _start();
    // Sans résultat au bout de 25 s, on invite à regarder la page
    // (vérification demandée, message du site…).
    _helpTimer = Timer(const Duration(seconds: 25), () {
      if (!mounted || _done) return;
      setState(() {
        _needsHelp = true;
        _status =
            'La connexion n\'a pas abouti toute seule. Regarde la page '
            'ci-dessous : si elle demande une vérification, fais-la.';
      });
    });
  }

  Future<void> _start() async {
    // Chaque carte est un compte séparé : on repart d'une session vierge.
    await WebViewCookieManager().clearCookies();
    await _web.clearLocalStorage();
    await _web.loadRequest(Uri.parse(PortalScripts.accountUrl));
  }

  Future<void> _inject() async {
    if (_done) return;
    try {
      await _web.runJavaScript(PortalScripts.bridge);
      if (_reloaded) _askLoansAgain();
      await _web.runJavaScript(
        PortalScripts.login(
          widget.credentials.cardNumber,
          widget.credentials.password,
        ),
      );
    } catch (_) {
      // La page n'est pas encore prête ; on réessaiera au prochain chargement.
    }
  }

  void _onMessage(JavaScriptMessage message) {
    if (_done) return;
    Map<String, dynamic> msg;
    try {
      msg = jsonDecode(message.message) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final status = msg['status'] as int? ?? 0;
    final body = msg['body'] as String? ?? '';
    switch (msg['kind']) {
      case 'api':
        final path = msg['path'] as String? ?? '';
        if (!_apiSeen.contains(path)) setState(() => _apiSeen.add(path));
      case 'submitted':
        setState(() => _status = 'Connexion au compte…');
      case 'loggedIn':
        setState(() => _status = 'Connecté. Lecture des emprunts…');
        Future.delayed(const Duration(milliseconds: 800), _askLoans);
      case 'noform':
        // Pas de formulaire : déjà connecté, on va directement aux prêts.
        _askLoans();
      case 'auth':
        if (status == 401 || status == 403 || _saysFailure(body)) {
          _finish(const PortalSyncInvalidCredentials());
        } else if (status >= 400) {
          _finish(const PortalSyncFailed('connexion refusée'));
        } else {
          setState(() => _status = 'Lecture des emprunts…');
          Future.delayed(const Duration(milliseconds: 1500), _askLoans);
        }
      case 'loans':
        if (status >= 400) {
          _finish(const PortalSyncFailed('prêts indisponibles'));
          return;
        }
        try {
          _finish(PortalSyncLoans(parsePortalLoans(body)));
        } on FormatException catch (e) {
          _finish(PortalSyncFailed(e.message));
        } catch (_) {
          _finish(const PortalSyncFailed('réponse illisible'));
        }
    }
  }

  /// Fait afficher la page des prêts ; si le site ne la charge pas, on
  /// recharge l'adresse directement.
  void _askLoans() {
    if (_done || _askedLoans) return;
    _askedLoans = true;
    _web.runJavaScript(PortalScripts.showLoans).catchError((Object _) {});
    _loansTimer = Timer(const Duration(seconds: 8), () {
      if (_done) return;
      _reloaded = true;
      _web.loadRequest(
        Uri.parse('https://${PortalScripts.host}${PortalScripts.loansPath}'),
      );
    });
  }

  /// Après un rechargement, le site a pu demander les prêts avant que
  /// l'appli observe la page : on lui fait réafficher la liste.
  void _askLoansAgain() {
    if (_done || _askedAgain) return;
    _askedAgain = true;
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (_done) return;
      _web.runJavaScript(PortalScripts.showLoans).catchError((Object _) {});
    });
  }

  static bool _saysFailure(String body) {
    try {
      final json = jsonDecode(body);
      if (json is Map) {
        if (json['success'] == false) return true;
        final d = json['d'];
        if (d is Map && d['success'] == false) return true;
      }
    } catch (_) {}
    return false;
  }

  void _finish(PortalSyncResult result) {
    if (_done || !mounted) return;
    _done = true;
    Navigator.of(context).pop(result);
  }

  @override
  void dispose() {
    _helpTimer?.cancel();
    _loansTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final height = MediaQuery.sizeOf(context).height;
    return SizedBox(
      height: height * (_needsHelp ? 0.85 : 0.6),
      child: Column(
        children: [
          ListTile(
            leading: _needsHelp
                ? Icon(Icons.info_outline, color: theme.colorScheme.primary)
                : const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
            title: Text('Carte ${widget.credentials.cardNumber}'),
            subtitle: Text(
              _needsHelp && _apiSeen.isNotEmpty
                  ? '$_status\n(Diagnostic : ${_apiSeen.map((p) => p.split('/').last).join(', ')})'
                  : _status,
            ),
            trailing: IconButton(
              tooltip: 'Annuler',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          const Divider(height: 1),
          Expanded(child: WebViewWidget(controller: _web)),
        ],
      ),
    );
  }
}
