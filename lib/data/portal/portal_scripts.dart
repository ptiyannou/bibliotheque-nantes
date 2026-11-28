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
  /// les transmet à l'appli. Idempotent.
  static const bridge = r'''
(function () {
  if (window.__biblioHooked) return;
  window.__biblioHooked = true;
  function send(o) {
    try { BiblioBridge.postMessage(JSON.stringify(o)); } catch (e) {}
  }
  function kind(url) {
    url = String(url || '');
    if (/accountPage/.test(url) && /type=loans/.test(url)) return 'loans';
    if (/\/authenticate/.test(url)) return 'auth';
    return null;
  }
  var of = window.fetch;
  if (of) {
    window.fetch = function (input, init) {
      var url = typeof input === 'string' ? input : (input && input.url);
      return of.apply(this, arguments).then(function (r) {
        var k = kind(url);
        if (k) r.clone().text().then(function (t) {
          send({ kind: k, status: r.status, body: t });
        });
        return r;
      });
    };
  }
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

  /// Fait afficher la page des prêts par l'application du site, sans
  /// recharger la page (le site appelle alors lui-même l'API des prêts).
  static const showLoans =
      '''
(function () {
  history.pushState({}, '', '$loansPath');
  window.dispatchEvent(new PopStateEvent('popstate', { state: {} }));
})();
''';
}
