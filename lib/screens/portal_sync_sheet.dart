import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../data/library_service.dart';
import '../data/portal/portal_loans_parser.dart';
import '../data/portal/portal_scripts.dart';
import '../models/loan.dart';
import '../models/reservation.dart';

sealed class PortalSyncResult {
  const PortalSyncResult();
}

class PortalSyncLoans extends PortalSyncResult {
  const PortalSyncLoans(this.snapshot);
  final AccountSnapshot snapshot;
}

class PortalSyncInvalidCredentials extends PortalSyncResult {
  const PortalSyncInvalidCredentials();
}

class PortalSyncFailed extends PortalSyncResult {
  const PortalSyncFailed(this.reason);
  final String reason;
}

enum _Step { login, loans, reservations, logout }

/// Feuille qui affiche le vrai site « Mon compte », s'y connecte avec la
/// carte demandée, lit les prêts puis les réservations, et se déconnecte.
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
  _Step _step = _Step.login;
  int _attempt = 0;
  final List<String> _apiSeen = [];

  List<Loan>? _loans;
  String? _loansBody;
  String? _resvBody;

  /// Fiches du catalogue (série, couverture) chargées par le site.
  final Map<String, PortalNotice> _notices = {};
  Timer? _helpTimer;
  Timer? _stepTimer;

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
  }

  Future<void> _start() async {
    _helpTimer?.cancel();
    _stepTimer?.cancel();
    _step = _Step.login;
    _loans = null;
    _loansBody = null;
    _resvBody = null;
    _notices.clear();
    // Chaque carte est un compte séparé : on repart d'une session vierge.
    await WebViewCookieManager().clearCookies();
    await _web.clearCache();
    await _web.clearLocalStorage();
    await _web.loadRequest(Uri.parse(PortalScripts.accountUrl));
    // Sans résultat au bout de 30 s, on invite à regarder la page
    // (vérification demandée, message du site…).
    _helpTimer = Timer(const Duration(seconds: 30), () {
      if (!mounted || _done) return;
      setState(() {
        _needsHelp = true;
        _status =
            'La connexion n\'a pas abouti toute seule. Regarde la page '
            'ci-dessous : si elle demande une vérification, fais-la.';
      });
    });
  }

  Future<void> _inject() async {
    if (_done) return;
    try {
      await _web.runJavaScript(PortalScripts.bridge);
      if (_step == _Step.login) {
        await _web.runJavaScript(
          PortalScripts.login(
            widget.credentials.cardNumber,
            widget.credentials.password,
          ),
        );
      }
    } catch (_) {
      // La page n'est pas encore prête ; on réessaiera au prochain chargement.
    }
  }

  void _setStatus(String s) {
    if (mounted) setState(() => _status = s);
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
        _setStatus('Connexion au compte…');
      case 'expired':
        _onExpired();
      case 'loggedIn':
        if (_step != _Step.login) return;
        _setStatus('Connecté. Lecture des emprunts…');
        Future.delayed(const Duration(milliseconds: 1000), _goLoans);
      case 'noform':
        // Pas de formulaire : déjà connecté, on va directement aux prêts.
        if (_step == _Step.login) _goLoans();
      case 'auth':
        if (status == 401 || status == 403 || _saysFailure(body)) {
          _finish(const PortalSyncInvalidCredentials());
        } else if (status >= 400) {
          _finish(const PortalSyncFailed('connexion refusée'));
        } else {
          _setStatus('Connexion acceptée…');
        }
      case 'loans':
        if (_step == _Step.logout || _loans != null) return;
        if (status >= 400) {
          _finish(const PortalSyncFailed('prêts indisponibles'));
          return;
        }
        try {
          _loans = parsePortalLoans(body);
          _loansBody = body;
        } on FormatException catch (e) {
          _finish(PortalSyncFailed(e.message));
          return;
        } catch (_) {
          _finish(const PortalSyncFailed('réponse illisible'));
          return;
        }
        _goReservations();
      case 'notices':
        if (status >= 400) return;
        try {
          _notices.addAll(parsePortalNotices(body));
        } catch (_) {
          // Sans fiches : pas de couverture ni de série, rien de plus.
        }
      case 'resv':
        if (_loans == null || _step == _Step.logout) return;
        _resvBody = status < 400 ? body : null;
        _complete();
    }
  }

  /// Le site a perdu la session (souvent celle de la carte précédente) :
  /// on recommence une fois depuis une page vierge.
  void _onExpired() {
    if (_step == _Step.logout) return;
    if (_attempt >= 1) {
      _finish(const PortalSyncFailed('session expirée'));
      return;
    }
    _attempt++;
    _setStatus('Session expirée, nouvel essai…');
    _web.runJavaScript(PortalScripts.clearStorage).catchError((Object _) {});
    _start();
  }

  void _goLoans() {
    if (_done || _step != _Step.login) return;
    _step = _Step.loans;
    _web.runJavaScript(PortalScripts.showLoans).catchError((Object _) {});
    // Pas de rechargement complet : la session ne vit que dans la page.
    _stepTimer?.cancel();
    _stepTimer = Timer(const Duration(seconds: 10), () {
      if (_done || _loans != null) return;
      _web.runJavaScript(PortalScripts.showLoans).catchError((Object _) {});
    });
  }

  void _goReservations() {
    if (_done) return;
    _step = _Step.reservations;
    _setStatus('Lecture des réservations…');
    _web
        .runJavaScript(PortalScripts.showReservations)
        .catchError((Object _) {});
    _stepTimer?.cancel();
    // Si la page des réservations ne répond pas, on garde au moins les prêts.
    _stepTimer = Timer(const Duration(seconds: 10), _complete);
  }

  Future<void> _complete() async {
    if (_done || _loans == null || _step == _Step.logout) return;
    _stepTimer?.cancel();
    _step = _Step.logout; // affiché par _setStatus ci-dessous
    _setStatus('Lecture des couvertures…');
    // Le site charge les fiches (couverture, série) juste après la liste :
    // on les attend un peu, sans bloquer si elles ne viennent pas.
    final wanted = {
      ...portalNoticeIds(_loansBody ?? ''),
      ...portalNoticeIds(_resvBody ?? ''),
    };
    for (var i = 0; i < 15 && !_notices.keys.toSet().containsAll(wanted); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (_done) return;
    }
    final loans = _loansBody == null
        ? _loans!
        : parsePortalLoans(_loansBody!, notices: _notices);
    List<Reservation>? reservations;
    if (_resvBody != null) {
      try {
        reservations = parsePortalReservations(_resvBody!, notices: _notices);
      } catch (_) {
        reservations = null; // On garde les prêts, sans réservations.
      }
    }
    _setStatus('Emprunts lus, déconnexion…');
    // Se déconnecter proprement pour que la carte suivante parte de zéro.
    try {
      await _web.runJavaScript(PortalScripts.logout);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      await _web.runJavaScript(PortalScripts.clearStorage);
    } catch (_) {}
    _finish(
      PortalSyncLoans(
        AccountSnapshot(loans: loans, reservations: reservations),
      ),
    );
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
    _stepTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final height = MediaQuery.sizeOf(context).height;
    final diag = _apiSeen.map((p) => p.split('/').last).join(', ');
    // La page du site reste chargée (c'est elle qui se connecte), mais on ne
    // la montre que si la connexion ne passe pas toute seule.
    final showPage = _needsHelp && _step != _Step.logout;
    final pageHeight = height * 0.85;
    const headerHeight = 96.0;
    final header = Material(
      color: theme.colorScheme.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: _needsHelp
                ? Icon(Icons.info_outline, color: theme.colorScheme.primary)
                : _step == _Step.logout
                ? Icon(
                    Icons.check_circle_outline,
                    color: theme.colorScheme.primary,
                  )
                : const Icon(Icons.sync),
            title: Text('Carte ${widget.credentials.cardNumber}'),
            subtitle: Text(
              _needsHelp && diag.isNotEmpty
                  ? '$_status\n(Diagnostic : $diag)'
                  : _status,
              maxLines: _needsHelp ? null : 2,
              overflow: _needsHelp ? null : TextOverflow.ellipsis,
            ),
            trailing: IconButton(
              tooltip: 'Annuler',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          if (!_needsHelp) const LinearProgressIndicator(minHeight: 2),
        ],
      ),
    );
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      alignment: Alignment.topCenter,
      child: SizedBox(
        height: showPage
            ? pageHeight
            : headerHeight + MediaQuery.paddingOf(context).bottom,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            // Toujours à sa vraie taille, même cachée sous l'en-tête, pour
            // que le site s'affiche et se comporte normalement (une page
            // hors de l'écran peut être mise en pause par le système).
            Positioned(
              left: 0,
              right: 0,
              top: showPage ? headerHeight : 0,
              height: pageHeight - headerHeight,
              child: WebViewWidget(controller: _web),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              // Replié : l'en-tête opaque couvre toute la feuille et la page.
              bottom: showPage ? null : 0,
              child: showPage
                  ? Column(children: [header, const Divider(height: 1)])
                  : ColoredBox(
                      color: theme.colorScheme.surface,
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: header,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
