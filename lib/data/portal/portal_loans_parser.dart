import 'dart:convert';

import '../../models/loan.dart';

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
List<Loan> parsePortalLoans(String body) {
  final decoded = jsonDecode(body);
  final items = _findItems(decoded);
  final loans = <Loan>[];
  for (final item in items) {
    final loan = _parseLoan(_unwrap(item));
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

Loan? _parseLoan(Map<String, dynamic> m) {
  final due = parsePortalDate(m['returnDate'] ?? m['dateDue']);
  if (due == null) return null;
  final title = _text(
    m['title'] ?? m['titleDisplay'] ?? m['mainTitle'] ?? m['name'],
  );
  return Loan(
    title: title ?? 'Titre non communiqué',
    author: _text(m['author']),
    documentType: _text(m['materialType'] ?? m['docType'] ?? m['type']),
    branch: _text(m['branch']),
    loanDate: parsePortalDate(m['loanDate'] ?? m['dateIssued']),
    dueDate: due,
    renewable: m['isRenewable'] == true || m['renewable'] == true,
    coverUrl: _url(
      m['imageSource'] ?? m['coverUrl'] ?? m['cover'] ?? m['thumbnail'],
    ),
  );
}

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
