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

  test('le champ type « loans » n\'est pas un type de document', () {
    const body = '''
{"items": [
  {"type": "loans", "data": {"title": "Astérix", "returnDate": "30/11/2026"}},
  {"type": "loans", "data": {"title": "Dune", "returnDate": "01/12/2026",
   "materialType": "Livre"}}
]}''';
    final loans = parsePortalLoans(body);
    expect(loans.first.documentType, isNull);
    expect(loans.last.documentType, 'Livre');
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

  test('réservations : à retirer en premier, rang lu', () {
    const body = '''
{"items": [
  {"data": {"title": "Dune", "author": "Frank Herbert", "resvDate": "01/11/2026",
    "rank": 3, "pickupBranch": {"desc": "Médiathèque Jacques Demy"}}},
  {"data": {"title": "Le Voyage de Chihiro", "resvDate": "20/10/2026",
    "dateHoldForPickup": "05/12/2026", "status": "Disponible"}}
]}''';
    final r = parsePortalReservations(body);
    expect(r, hasLength(2));
    expect(r.first.title, 'Le Voyage de Chihiro');
    expect(r.first.readyForPickup, isTrue);
    // Sans expiryDate, la date de mise de côté n'est pas une date limite.
    expect(r.first.pickupUntil, isNull);
    expect(r.first.heldSince, DateTime(2026, 12, 5));
    expect(r.last.position, 3);
    expect(r.last.readyForPickup, isFalse);
    expect(r.last.branch, 'Médiathèque Jacques Demy');
  });

  test('réservation disponible : fin de mise de côté = expiryDate', () {
    const body = '''
{"items": [{"data": {"title": "Jurassic mamie [BD] 16", "author": "Mr Tan",
  "resvDate": "10/11/2026", "dateHoldForPickup": "03/12/2026",
  "expiryDate": "17/12/2026", "status": "À votre disposition",
  "pickupBranch": {"desc": "Médiathèque Floresca Guépin"}}}]}''';
    final r = parsePortalReservations(body).single;
    expect(r.readyForPickup, isTrue);
    expect(r.pickupUntil, DateTime(2026, 12, 17));
    expect(r.heldSince, DateTime(2026, 12, 3));
  });

  test('aucune réservation', () {
    expect(parsePortalReservations('{"items": []}'), isEmpty);
  });

  test('« Pas encore disponible » n\'est pas « à retirer »', () {
    const body = '''
{"items": [{"data": {"title": "Quelques mots d'amour [BD]. 6", "author": "Béka",
  "rank": 11, "resvDate": "28/11/2026", "status": "Pas encore disponible",
  "dateHoldForPickup": "", "pickupBranch": {"desc": "Médiathèque Floresca Guépin"}}}]}''';
    final r = parsePortalReservations(body).single;
    expect(r.readyForPickup, isFalse);
    expect(r.position, 11);
    expect(r.status, 'Pas encore disponible');
  });

  test('série et couverture lues dans les fiches resolveBySeqNo', () {
    const notices = '''
{"resultSet": [{"id": [{"value": "p::usmarcdef_0001034157"}],
  "title": [{"value": "La planète du singe [BD]. 3"}],
  "imageSource_512": [{"value": "/in/rest/Thumb/image?id=p%3A%3Ausmarcdef_0001034157&isbn=9791034748068&size=512"}],
  "zmatDisplay": [{"display": "Type de document", "value": "Bandes Dessinées"}],
  "meta": {"relationSetLevel": [{"display": "Titre de série", "value": "Animal Jack ; 3"}]}}]}''';
    final map = parsePortalNotices(notices);
    expect(map.keys, ['p::usmarcdef_0001034157']);
    const loansBody = '''
{"items": [{"data": {"title": "La planète du singe [BD]. 3", "seqNo": 1034157,
  "returnDate": "08/01/2027"}}]}''';
    expect(portalNoticeIds(loansBody), {'p::usmarcdef_0001034157'});
    final loan = parsePortalLoans(loansBody, notices: map).single;
    expect(loan.title, 'La planète du singe');
    expect(loan.series, 'Animal Jack · tome 3');
    expect(loan.documentType, 'Bandes Dessinées');
    expect(
      loan.coverUrl,
      startsWith(
        'https://catalogue-bibliotheque.nantes.fr/in/rest/Thumb/image?',
      ),
    );
  });

  test('sans fiche, le titre garde son numéro mais perd « [BD] »', () {
    expect(cleanTitle('Jurassic mamie [BD] 16', null), 'Jurassic mamie 16');
    expect(
      cleanTitle('Quelques mots d\'amour [BD]. 6', '6'),
      'Quelques mots d\'amour',
    );
    expect(cleanTitle('Catch-22', '22'), 'Catch-22');
  });
}
