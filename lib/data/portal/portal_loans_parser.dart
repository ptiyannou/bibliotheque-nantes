import 'dart:convert';

import '../../models/loan.dart';
import '../../models/reservation.dart';

/// Transforme la réponse JSON de `accountPage?type=loans` du portail
/// Portfolio 8 en liste de [Loan].
///
/// Le format exact de l'enveloppe n'est pas documenté : on cherche donc la
/// première liste d'objets qui ressemblent à des prêts (avec un titre et une
/// date de retour), où qu'elle soit dans la réponse. Champs connus (étude du
/// 2026-11-28) : title, author, isbn13, loanDate, returnDate (jj/mm/aaaa),
/// isRenewable, branch.desc.
///
/// VÉRIFIÉ dans le code du site (2026-11-28) : la réponse a la forme
/// `{items: [{data: {...champs du prêt...}}, ...]}` ; chaque prêt est donc
/// sous `data`.
///
/// Lève [FormatException] si la réponse contient des éléments mais qu'aucun
/// n'a pu être lu : mieux vaut une erreur visible qu'un faux « aucun
/// emprunt ».
///
/// [notices] : fiches du catalogue lues dans la réponse `resolveBySeqNo`
/// (voir [parsePortalNotices]), pour la série et la couverture.
List<Loan> parsePortalLoans(
  String body, {
  Map<String, PortalNotice> notices = const {},
}) {
  final decoded = jsonDecode(body);
  final items = _findItems(decoded);
  final loans = <Loan>[];
  for (final item in items) {
    final loan = _parseLoan(_unwrap(item), notices);
    if (loan != null) loans.add(loan);
  }
  if (items.isNotEmpty && loans.isEmpty) {
    throw FormatException(
      'prêts illisibles (champs : ${_describe(_unwrap(items.first))})',
    );
  }
  loans.sort((a, b) => a.dueDate.compareTo(b.dueDate));
  return loans;
}

/// Fusionne `data` (et `resultItem.data` s'il existe) dans l'élément.
Map<String, dynamic> _unwrap(Map<String, dynamic> item) {
  final out = <String, dynamic>{...item};
  final result = item['resultItem'];
  if (result is Map<String, dynamic>) {
    final rd = result['data'];
    if (rd is Map<String, dynamic>) out.addAll(rd);
  }
  final data = item['data'];
  if (data is Map<String, dynamic>) out.addAll(data);
  return out;
}

/// Noms des champs seulement (jamais les valeurs), pour le diagnostic.
String _describe(Map<String, dynamic> m) =>
    (m.keys.toList()..sort()).take(30).join(', ');

/// La liste « items » de la réponse, ou à défaut la première liste d'objets
/// qui ressemblent à des prêts.
List<Map<String, dynamic>> _findItems(Object? root) {
  final items = _findKey(root, 'items');
  if (items is List) return items.whereType<Map<String, dynamic>>().toList();
  return _findLoanList(root) ?? const [];
}

Object? _findKey(Object? node, String key, [int depth = 0]) {
  if (depth > 4) return null;
  if (node is Map<String, dynamic>) {
    if (node.containsKey(key)) return node[key];
    for (final child in node.values) {
      final found = _findKey(child, key, depth + 1);
      if (found != null) return found;
    }
  }
  return null;
}

List<Map<String, dynamic>>? _findLoanList(Object? node, [int depth = 0]) {
  if (depth > 6 || node == null) return null;
  if (node is List) {
    final maps = node.whereType<Map<String, dynamic>>().toList();
    if (maps.isNotEmpty && maps.any(_looksLikeLoan)) return maps;
    for (final child in node) {
      final found = _findLoanList(child, depth + 1);
      if (found != null) return found;
    }
    return null;
  }
  if (node is Map<String, dynamic>) {
    // Une liste vide sous « items » veut dire « aucun prêt ».
    final items = node['items'];
    if (items is List && items.isEmpty) return const [];
    for (final child in node.values) {
      final found = _findLoanList(child, depth + 1);
      if (found != null) return found;
    }
  }
  return null;
}

bool _looksLikeLoan(Map<String, dynamic> m) {
  final u = _unwrap(m);
  return u.containsKey('returnDate') || u.containsKey('dateDue');
}

Loan? _parseLoan(Map<String, dynamic> m, Map<String, PortalNotice> notices) {
  final due = parsePortalDate(m['returnDate'] ?? m['dateDue']);
  if (due == null) return null;
  final notice = notices[noticeIdOf(m)];
  final rawTitle =
      _text(m['title'] ?? m['titleDisplay'] ?? m['mainTitle'] ?? m['name']) ??
      notice?.title;
  return Loan(
    title: cleanTitle(rawTitle, notice?.seriesNumber) ?? 'Titre non communiqué',
    author: _text(m['author']),
    documentType: _docType(m) ?? notice?.documentType,
    branch: _text(m['branch']),
    loanDate: parsePortalDate(m['loanDate'] ?? m['dateIssued']),
    dueDate: due,
    renewable: m['isRenewable'] == true || m['renewable'] == true,
    coverUrl:
        _url(
          m['imageSource'] ?? m['coverUrl'] ?? m['cover'] ?? m['thumbnail'],
        ) ??
        notice?.coverUrl,
    series: notice?.seriesLabel,
  );
}

/// Identifiants des fiches attendues pour une réponse `accountPage`
/// (prêts ou réservations).
Set<String> portalNoticeIds(String body) {
  try {
    final items = _findKey(jsonDecode(body), 'items');
    if (items is! List) return const {};
    return {
      for (final i in items.whereType<Map<String, dynamic>>())
        ?noticeIdOf(_unwrap(i)),
    };
  } catch (_) {
    return const {};
  }
}

/// Fiche du catalogue d'un document, telle que le site la charge pour
/// enrichir les prêts et réservations (couverture, série…).
class PortalNotice {
  const PortalNotice({
    this.title,
    this.seriesName,
    this.seriesNumber,
    this.coverUrl,
    this.documentType,
  });

  final String? title;

  /// Nom de la série (ex. « Animal Jack »).
  final String? seriesName;

  /// Numéro dans la série (ex. « 3 »).
  final String? seriesNumber;

  final String? coverUrl;

  /// Ex. « Bandes Dessinées ».
  final String? documentType;

  /// « Animal Jack · tome 3 », ou null sans série.
  String? get seriesLabel {
    if (seriesName == null) return null;
    return seriesNumber == null
        ? seriesName
        : '$seriesName · tome $seriesNumber';
  }
}

/// Identifiant de fiche d'un prêt ou d'une réservation, calculé comme le
/// site : `p::usmarcdef_` + `seqNo` sur 10 chiffres, sinon + `bacNo`.
/// VÉRIFIÉ dans le code du site (2026-12-19).
String? noticeIdOf(Map<String, dynamic> m) {
  final seq = m['seqNo'] ?? m['seq_no'];
  if (seq != null && '$seq'.trim().isNotEmpty) {
    return 'p::usmarcdef_${'$seq'.trim().padLeft(10, '0')}';
  }
  final bac = m['bacNo'];
  if (bac != null && '$bac'.trim().isNotEmpty) {
    return 'p::usmarcdef_${'$bac'.trim()}';
  }
  return null;
}

/// Lit la réponse `resolveBySeqNo` du site (même forme que la recherche :
/// `{resultSet: [{id: [{value}], title: [{value}], imageSource_256: …,
/// meta: {relationSetLevel: [{display: 'Titre de série', value:
/// 'Animal Jack ; 3'}]}}]}`) et renvoie les fiches par identifiant.
Map<String, PortalNotice> parsePortalNotices(String body) {
  final decoded = jsonDecode(body);
  final set = _findKey(decoded, 'resultSet');
  final out = <String, PortalNotice>{};
  if (set is! List) return out;
  for (final r in set.whereType<Map<String, dynamic>>()) {
    final id = _first(r['id']);
    if (id == null) continue;
    final meta = r['meta'];
    String? series;
    if (meta is Map<String, dynamic>) {
      series = _first(meta['relationSetLevel']);
      if (series == null) {
        for (final v in meta.values) {
          if (v is List &&
              v.whereType<Map>().any(
                (e) => '${e['display']}'.toLowerCase().contains('série'),
              )) {
            series = _first(v);
            break;
          }
        }
      }
    }
    final (name, number) = _splitSeries(series);
    out[id] = PortalNotice(
      title: _first(r['title']),
      seriesName: name,
      seriesNumber: number,
      coverUrl: _url(
        // Grande taille : la couverture s'ouvre aussi en plein écran.
        _first(r['imageSource_512']) ??
            _first(r['imageSource_256']) ??
            _first(r['imageSource_128']),
      ),
      documentType: _first(r['zmatDisplay']),
    );
  }
  return out;
}

/// Première valeur d'un champ de fiche (`[{value: …}]`).
String? _first(Object? v) {
  if (v is List && v.isNotEmpty) return _first(v.first);
  if (v is Map) return _text(v['value']);
  return _text(v);
}

/// « Animal Jack ; 3 » → (« Animal Jack », « 3 »).
(String?, String?) _splitSeries(String? s) {
  if (s == null) return (null, null);
  final m = RegExp(r'^(.*?)\s*;\s*([0-9]+[A-Za-z]?)\s*$').firstMatch(s);
  if (m == null) return (s.trim(), null);
  final name = m.group(1)!.trim();
  return (name.isEmpty ? null : name, m.group(2));
}

/// Retire du titre les mentions techniques comme « [BD] », et le numéro du
/// tome en fin de titre quand il est déjà affiché avec la série
/// (« La planète du singe [BD]. 3 » → « La planète du singe »).
String? cleanTitle(String? title, String? seriesNumber) {
  if (title == null) return null;
  var t = title.replaceAll(RegExp(r'\s*\[[^\]]*\]'), '').trim();
  if (seriesNumber != null) {
    t = t
        .replaceFirst(RegExp('[\\s.,;:]+${RegExp.escape(seriesNumber)}\$'), '')
        .trim();
  }
  t = t.replaceFirst(RegExp(r'[\s.,;:]+$'), '').trim();
  return t.isEmpty ? title.trim() : t;
}

/// Type de document (livre, DVD…). Le champ `type` de l'élément vaut
/// souvent le nom de la liste (« loans »), pas le type du document : on
/// écarte ces valeurs techniques.
String? _docType(Map<String, dynamic> m) {
  for (final k in const ['materialType', 'docType', 'type']) {
    final t = _text(m[k]);
    if (t != null && !_technicalTypes.contains(t.toLowerCase())) return t;
  }
  return null;
}

const _technicalTypes = {
  'loans',
  'loan',
  'selfloans',
  'pnballloans',
  'reservations',
  'reservation',
};

/// Texte lisible d'une valeur : chaîne, ou objet avec `desc` / `value` /
/// `label` (ex. `branch: {code: 'JDE', desc: 'Médiathèque Jacques Demy'}`).
String? _text(Object? v) {
  if (v is String) {
    final t = v.trim();
    return t.isEmpty ? null : t;
  }
  if (v is Map) {
    for (final k in const ['desc', 'value', 'label', 'name', 'title']) {
      final t = _text(v[k]);
      if (t != null) return t;
    }
  }
  if (v is List && v.isNotEmpty) return _text(v.first);
  return null;
}

String? _url(Object? v) {
  final t = _text(v);
  if (t == null) return null;
  if (t.startsWith('//')) return 'https:$t';
  if (t.startsWith('http')) return t;
  if (t.startsWith('/')) return 'https://catalogue-bibliotheque.nantes.fr$t';
  return null;
}

/// Lit « 28/11/2026 », « 2026-11-28 », « 2026-11-28T10:00:00 » ou
/// « 20261128 ». Renvoie null si la date est illisible.
DateTime? parsePortalDate(Object? v) {
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
  final s = _text(v);
  if (s == null) return null;
  final fr = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})').firstMatch(s);
  if (fr != null) {
    return DateTime(
      int.parse(fr.group(3)!),
      int.parse(fr.group(2)!),
      int.parse(fr.group(1)!),
    );
  }
  final compact = RegExp(r'^(\d{4})(\d{2})(\d{2})$').firstMatch(s);
  if (compact != null) {
    return DateTime(
      int.parse(compact.group(1)!),
      int.parse(compact.group(2)!),
      int.parse(compact.group(3)!),
    );
  }
  final iso = DateTime.tryParse(s);
  return iso == null ? null : DateTime(iso.year, iso.month, iso.day);
}

/// Transforme la réponse de `accountPage?type=reservations` en liste de
/// [Reservation]. Même enveloppe que les prêts (`items[].data`). Les noms
/// de champs ne sont pas tous connus : on essaie les plus probables, et une
/// réponse non vide mais illisible lève [FormatException].
List<Reservation> parsePortalReservations(
  String body, {
  Map<String, PortalNotice> notices = const {},
}) {
  final decoded = jsonDecode(body);
  final items = _findKey(decoded, 'items');
  final list = items is List
      ? items.whereType<Map<String, dynamic>>().toList()
      : const <Map<String, dynamic>>[];
  final out = <Reservation>[];
  for (final raw in list) {
    final m = _unwrap(raw);
    final notice = notices[noticeIdOf(m)];
    final title =
        _text(m['title'] ?? m['titleDisplay'] ?? m['mainTitle'] ?? m['name']) ??
        notice?.title;
    final status = _text(
      m['statusDesc'] ??
          m['statusLabel'] ??
          m['resvStatus'] ??
          m['holdStatus'] ??
          m['availability'] ??
          m['status'] ??
          m['state'],
    );
    // VÉRIFIÉ dans les libellés du site (2026-12-03) : `expiryDate` =
    // « Délai pour le retrait » (fin de la mise de côté), alors que
    // `dateHoldForPickup` = « Date de mise de côté » (jour où le document
    // a été mis de côté, celui du mail de disponibilité).
    final holdUntil = parsePortalDate(m['expiryDate'] ?? m['pickupDeadline']);
    final heldSince = parsePortalDate(m['dateHoldForPickup']);
    final ready = _isReady(m, status, holdUntil ?? heldSince);
    if (title == null && status == null && m['resvDate'] == null) continue;
    out.add(
      Reservation(
        title:
            cleanTitle(title, notice?.seriesNumber) ?? 'Titre non communiqué',
        author: _text(m['author']),
        series: notice?.seriesLabel,
        coverUrl: notice?.coverUrl,
        branch: _text(m['pickupBranch'] ?? m['pickupLocation'] ?? m['branch']),
        reservedOn: parsePortalDate(
          m['resvDate'] ?? m['reservationDate'] ?? m['created'],
        ),
        position: _int(
          m['rank'] ?? m['position'] ?? m['queuePosition'] ?? m['priority'],
        ),
        readyForPickup: ready,
        pickupUntil: ready ? holdUntil : null,
        heldSince: ready ? heldSince : null,
        status: status,
      ),
    );
  }
  if (list.isNotEmpty && out.isEmpty) {
    throw FormatException(
      'réservations illisibles (champs : ${_describe(_unwrap(list.first))})',
    );
  }
  // Les documents à retirer d'abord.
  out.sort((a, b) {
    if (a.readyForPickup != b.readyForPickup) return a.readyForPickup ? -1 : 1;
    return (a.position ?? 999).compareTo(b.position ?? 999);
  });
  return out;
}

int? _int(Object? v) {
  if (v is int) return v;
  if (v is String) return int.tryParse(v.trim());
  return null;
}

/// Le document attend-il en médiathèque ? Le statut du site fait foi :
/// « Pas encore disponible » contient « disponible », il faut donc d'abord
/// écarter les formulations négatives.
bool _isReady(Map<String, dynamic> m, String? status, DateTime? holdUntil) {
  for (final k in const ['isAvailable', 'available', 'readyForPickup']) {
    final v = m[k];
    if (v is bool) return v;
  }
  if (status != null) {
    final s = status.toLowerCase();
    if (RegExp(
      r'pas encore|non disponible|indisponible|en attente|en transit|en cours',
    ).hasMatch(s)) {
      return false;
    }
    if (RegExp(r'disponible|à retirer|a retirer|arrivé|en rayon réservé')
        .hasMatch(s)) {
      return true;
    }
  }
  return holdUntil != null;
}
