# Biblio Nantes

Appli Flutter (iOS et Android) pour gérer les cartes de la famille à la
bibliothèque municipale de Nantes.

- Identifiant de l'appli : `com.yann.bibliothequenantes` (Android et iOS).
  Projet distinct de l'appli PMR Access (`com.yann.pmraccess`).
- Nom affiché sur le téléphone : « Biblio Nantes ».

## Ce que fait la première version

- **Plusieurs cartes** : prénom, numéro de carte (10 chiffres) et mot de passe.
  Tout est enregistré dans le stockage sécurisé du téléphone (Trousseau iOS,
  Keystore Android) ; le mot de passe est stocké à part, sous sa propre clé.
- **Emprunts en cours** par carte : titre, auteur, type, bibliothèque, date de
  retour avec alerte (retard, à rendre aujourd'hui, dans 3 jours…). Résumé sur
  l'écran d'accueil, tirer pour rafraîchir.
- **Code-barres plein écran** : fond blanc, luminosité au maximum, numéro en
  clair dessous, au format ITF de la carte plastique. À présenter au comptoir ou à l'automate de prêt.

## Hypothèses à vérifier

| Sujet | Hypothèse actuelle | Où la changer |
|---|---|---|
| Connexion au portail | Le compte lecteur tourne sur Portfolio 8 (InMédia), sans API publique. Les prêts viennent d'un appel `accountPage?type=loans`, une session par carte. **Les emprunts affichés sont fictifs** (`FakeLibraryService`). | `lib/main.dart`, `lib/data/library_service.dart` |
| Format du code-barres | **Vérifié sur deux vraies cartes** : ITF (Interleaved 2 of 5) des 10 chiffres, sans chiffre de contrôle. C'est le format par défaut. Le Code 128 du site web (« 0000 » + 10 chiffres) est proposé en option, avec Code 39 et Codabar en secours. | `lib/models/barcode_format.dart` |
| Numéro de carte | 10 chiffres. | `validateCardNumber` dans `lib/state/accounts_controller.dart` |

Mots de passe spéciaux de la démo : `erreur` simule des identifiants refusés,
`horsligne` simule un portail injoignable.

## Architecture

```
lib/
  main.dart                 branchement (service factice pour l'instant)
  app.dart                  MaterialApp, thème, français
  models/                   LibraryAccount, Loan, CardBarcodeFormat
  data/
    library_service.dart    interface d'accès au portail
    fake_library_service.dart  implémentation factice
    account_repository.dart stockage sécurisé des cartes et mots de passe
  state/accounts_controller.dart  état (ChangeNotifier + provider)
  screens/                  accueil, ajout/modif, emprunts, code-barres
```

Pour brancher le vrai portail : écrire une classe qui implémente
`LibraryService` et la passer à `AccountsController` dans `main.dart`.

## Lancer

```sh
flutter pub get
flutter test
flutter run
```

Testé avec Flutter 3.50.1 (Dart 3.14). Android : minSdk 24.
