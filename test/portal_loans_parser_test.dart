import 'package:bibliotheque_nantes/data/portal/portal_loans_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lit les prêts sous d.items avec les champs du portail', () {
    const body = '''
{"success": true, "d": {"items": [
  {"title": "Michel Strogoff", "author": "Jules Verne", "isbn13": "978",
   "loanDate": "02/11/2026", "returnDate": "30/11/2026",
   "isRenewable": true, "branch": {"code": "JDE", "desc": "Médiathèque Jacques Demy"},
   "imageSource": "//covers.example/m.jpg"},
  {"title": "Le Petit Prince", "author": "Saint-Exupéry",
   "loanDate": "01/11/2026", "returnDate": "20/11/2026", "isRenewable": false,
   "branch": {"desc": "Médiathèque Floresca Guépin"}}
], "totalCount": 2}}''';
    final loans = parsePortalLoans(body);
    expect(loans, hasLength(2));
    // Triés par date de retour.
    expect(loans.first.title, 'Le Petit Prince');
    final m = loans.last;
    expect(m.author, 'Jules Verne');
    expect(m.branch, 'Médiathèque Jacques Demy');
    expect(m.dueDate, DateTime(2026, 11, 30));
    expect(m.loanDate, DateTime(2026, 11, 2));
    expect(m.renewable, isTrue);
    expect(m.coverUrl, 'https://covers.example/m.jpg');
  });

  test('une liste vide veut dire aucun prêt', () {
    expect(parsePortalLoans('{"d":{"items":[],"totalCount":0}}'), isEmpty);
  });

  test('formats de date acceptés', () {
    expect(parsePortalDate('05/01/2027'), DateTime(2027, 1, 5));
    expect(parsePortalDate('2027-01-05'), DateTime(2027, 1, 5));
    expect(parsePortalDate('2027-01-05T10:00:00Z'), DateTime(2027, 1, 5));
    expect(parsePortalDate('20270105'), DateTime(2027, 1, 5));
    expect(parsePortalDate('n/a'), isNull);
  });

  test('lit la forme réelle {items: [{data: {...}}]}', () {
    const body = '''
{"items": [
  {"id": 1, "data": {"title": "Les Cahiers d'Esther", "author": "Riad Sattouf",
    "documentNumber": "X1", "loanDate": "10/11/2026", "returnDate": "08/12/2026",
    "isRenewable": true, "branch": {"branchCode": "FG", "desc": "Médiathèque Floresca Guépin"}}}
], "totalCount": 1}''';
    final loans = parsePortalLoans(body);
    expect(loans, hasLength(1));
    expect(loans.single.title, "Les Cahiers d'Esther");
    expect(loans.single.branch, 'Médiathèque Floresca Guépin');
    expect(loans.single.dueDate, DateTime(2026, 12, 8));
  });

  test('des éléments illisibles donnent une erreur, pas « aucun prêt »', () {
    expect(
      () => parsePortalLoans('{"items": [{"data": {"foo": 1}}]}'),
      throwsFormatException,
    );
  });
}
