import 'dart:convert';

/// Scripts injectés dans la page du vrai portail, ouverte dans le
/// navigateur intégré.
///
/// Principe : l'appli ne parle jamais directement à l'API du portail. Elle
/// ouvre la vraie page « Mon compte », la remplit avec le numéro de carte et
/// le mot de passe (comme un gestionnaire de mots de passe), et lit les
/// réponses que le site lui-même reçoit. Tout ce que le portail exige
/// (en-têtes, empreinte, reCAPTCHA) est produit par son propre code.
abstract final class PortalScripts {
  static const host = 'catalogue-bibliotheque.nantes.fr';
  static const accountUrl = 'https://$host/account';
  static const loansPath = '/account/loans';
  static const channel = 'BiblioBridge';

  /// Observe les réponses de connexion et de prêts reçues par le site et
  /// les transmet à l'appli. Idempotent. Vérifié sur le vrai site
  /// (2026-11-28) : les appels passent par fetch, lus via Response.json.
  static const bridge = r'''
(function () {
  if (window.__biblioHooked) return;
  window.__biblioHooked = true;
  function send(o) {
    try { BiblioBridge.postMessage(JSON.stringify(o)); } catch (e) {}
  }
  function seen(url) {
    // Diagnostic : chemin des appels à l'API, sans paramètres.
    var m = String(url || '').match(/\/in\/rest\/api\/[A-Za-z]+/);
    if (m) send({ kind: 'api', path: m[0] });
  }
  function kind(url) {
    seen(url);
    url = String(url || '');
    // Exactement type=loans : pas selfLoans, pnbAllLoans (numérique)…
    if (/accountPage/.test(url) && /[?&]type=loans(&|$)/.test(url)) return 'loans';
    if (/accountPage/.test(url) && /[?&]type=reservations(&|$)/.test(url)) return 'resv';
    // Fiches du catalogue que le site charge pour compléter les prêts et
    // réservations (couverture, série) : il ne les met pas dans accountPage.
    if (/resolveBySeqNo/.test(url)) return 'notices';
    if (/authenticate/i.test(url)) return 'auth';
    return null;
  }
  // Le site garde sa propre référence à fetch, prise au chargement : on
  // observe donc la lecture des réponses (json / text), quelle que soit la
  // façon dont la requête a été faite.
  ['json', 'text'].forEach(function (name) {
    var orig = Response.prototype[name];
    Response.prototype[name] = function () {
      var r = this, k = kind(r.url);
      var p = orig.apply(this, arguments);
      if (k) p.then(function (v) {
        send({ kind: k, status: r.status,
               body: typeof v === 'string' ? v : JSON.stringify(v) });
      }, function () {});
      return p;
    };
  });
  var open = XMLHttpRequest.prototype.open;
  var sendX = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.open = function (m, u) {
    this.__biblioUrl = u;
    return open.apply(this, arguments);
  };
  XMLHttpRequest.prototype.send = function () {
    var x = this, k = kind(x.__biblioUrl);
    if (k) x.addEventListener('loadend', function () {
      var t = '';
      try {
        t = (x.responseType === '' || x.responseType === 'text')
          ? x.responseText : JSON.stringify(x.response);
      } catch (e) {}
      send({ kind: k, status: x.status, body: t });
    });
    return sendX.apply(this, arguments);
  };
  // Le site signale une session perdue par un bandeau : on prévient l'appli.
  var expiredSent = false;
  setInterval(function () {
    if (expiredSent || !document.body) return;
    if (/session utilisateur a expir/i.test(document.body.innerText)) {
      expiredSent = true;
      send({ kind: 'expired' });
    }
  }, 700);
  send({ kind: 'ready' });
})();
''';

  /// Remplit le formulaire de connexion (champs React) et clique sur
  /// « Connexion ». Les identifiants sont encodés en JSON, jamais collés
  /// tels quels dans le script.
  static String login(String cardNumber, String password) {
    final cred = jsonEncode({'u': cardNumber, 'p': password});
    return '''
(function (cred) {
  if (window.__biblioSubmitted) return;
  var tries = 0;
  function setVal(el, v) {
    var d = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value');
    d.set.call(el, v);
    el.dispatchEvent(new Event('input', { bubbles: true }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
  }
  // Après le clic : la connexion a réussi quand la page « Mon compte »
  // affiche le numéro de la carte (le formulaire seul peut disparaître
  // pendant le chargement, trop tôt pour changer de page).
  function watch() {
    var n = 0;
    var t = setInterval(function () {
      n++;
      var text = document.body ? document.body.innerText : '';
      if (/session utilisateur a expir/i.test(text)) {
        clearInterval(t);
        BiblioBridge.postMessage(JSON.stringify({ kind: 'expired' }));
        return;
      }
      if (!document.getElementById('passwordField') &&
          text.indexOf(cred.u) >= 0) {
        clearInterval(t);
        BiblioBridge.postMessage(JSON.stringify({ kind: 'loggedIn' }));
      } else if (n > 120) {
        clearInterval(t);
      }
    }, 500);
  }
  function tick() {
    var l = document.getElementById('loginField');
    var p = document.getElementById('passwordField');
    if (l && p) {
      window.__biblioSubmitted = true;
      setVal(l, cred.u);
      setVal(p, cred.p);
      setTimeout(function () {
        var b = [].slice.call(document.querySelectorAll('button')).filter(
          function (b) { return /connexion/i.test(b.innerText || ''); })[0];
        if (b) b.click();
        BiblioBridge.postMessage(JSON.stringify({ kind: 'submitted', found: !!b }));
        watch();
      }, 400);
      return;
    }
    if (++tries < 60) setTimeout(tick, 250);
    else BiblioBridge.postMessage(JSON.stringify({ kind: 'noform' }));
  }
  tick();
})($cred);
''';
  }

  static const reservationsPath = '/account/reservations';

  /// Navigation interne du site (sans recharger la page, qui perdrait la
  /// session). Repasser par « Mon compte » force le site à recharger la
  /// liste si on est déjà sur la page.
  static String goTo(String path) =>
      '''
(function () {
  function go(p) {
    history.pushState({}, '', p);
    window.dispatchEvent(new PopStateEvent('popstate', { state: {} }));
  }
  if (location.pathname === '$path') {
    go('/account');
    setTimeout(function () { go('$path'); }, 600);
  } else {
    go('$path');
  }
})();
''';

  static final showLoans = goTo(loansPath);

  /// Page des réservations : /account/reservations (confirmé). On
  /// clique d'abord sur le lien du site qui y mène, sinon on y va par
  /// l'adresse.
  static final showReservations =
      '''
(function () {
  var a = [].slice.call(document.querySelectorAll('a[href]')).filter(function (a) {
    return /\\/account\\/[a-z]*reserv/i.test(a.getAttribute('href'));
  })[0];
  if (a) { a.click(); return; }
  ${goTo(reservationsPath)}
})();
''';

  /// Déconnexion par le bouton du site lui-même (lien ou bouton
  /// « Déconnexion »), pour que la carte suivante parte d'une session propre
  /// côté serveur. Pas de navigation forcée vers /logout : le site y répond
  /// par une page « FORBIDDEN ». Si le bouton est introuvable, on ne fait
  /// rien : la carte suivante efface de toute façon cookies et stockage.
  static const logout = r'''
(function () {
  var els = [].slice.call(document.querySelectorAll('a, button'));
  var el = els.filter(function (e) {
    return /d[ée]connexion|se d[ée]connecter/i.test(e.innerText || e.textContent || '');
  })[0] || els.filter(function (e) {
    return /logout/i.test(e.getAttribute('href') || '');
  })[0];
  if (el) el.click();
  return !!el;
})();
''';

  /// Efface ce que le site garde dans la page (session, préférences).
  static const clearStorage = '''
(function () {
  try { sessionStorage.clear(); } catch (e) {}
  try { localStorage.clear(); } catch (e) {}
})();
''';
}
