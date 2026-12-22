# Centre de soutien scolaire — application de gestion (version 0.1)

Première tranche fonctionnelle de l'application : connexion par rôle, navigation
complète, liste des élèves, fiche élève et tableau de bord. Les autres modules
sont en place comme pages « module à venir », pour que la navigation soit
complète et que rien ne semble cassé.

## Prérequis

- Windows 10 ou 11.
- Visual Studio 2022 (17.12 ou plus récent) avec la charge de travail
  « Développement ASP.NET et web », **ou** le SDK .NET 9.
- Aucun serveur de base de données, aucun droit administrateur : la base est un
  simple fichier.

## Ouvrir et lancer

1. Décompresser le dossier où vous voulez (un dossier personnel suffit).
2. Double-cliquer `CentreSoutien.sln` : Visual Studio s'ouvre.
3. Appuyer sur **F5**. Le navigateur s'ouvre sur la page de connexion.

En ligne de commande :

```
dotnet run --project src\CentreSoutien.Web
```

## La base de données

- Fichier : `src\CentreSoutien.Web\Data\CentreSoutien.db`, créé tout seul au
  premier lancement.
- Le schéma complet (30 tables + la table technique `Session`, 37 déclencheurs,
  les données de base : niveaux, filières, matières, tarifs, packs) est embarqué
  dans l'application (`Data\Schema\CentreSoutien.sqlite.sql`) et rejoué à chaque
  démarrage. Il est ré-exécutable : il ne crée jamais de doublon.
- Pour changer d'emplacement (par exemple un dossier sauvegardé), modifier
  `appsettings.json`, section `BaseDonnees:Chemin`.
- **Sauvegarde** : copier le fichier `.db` application fermée. Si l'application
  est ouverte, copier aussi les fichiers `-wal` et `-shm` à côté.

## Comptes créés au premier lancement

| Identifiant  | Mot de passe     | Rôle           | Accès                                             |
|--------------|------------------|----------------|---------------------------------------------------|
| `admin`      | `Admin@2026`     | Administrateur | Tout                                              |
| `secretaire` | `Secretaire@2026`| Secrétaire     | Tout sauf Paramètres et Enseignants               |
| `prof.benali`| `Prof@2026`      | Professeur     | Ses groupes uniquement (page « Mes groupes »)     |

Les mots de passe sont stockés hachés (PBKDF2-SHA256, 100 000 itérations).
**À changer avant une mise en service réelle** (l'écran de gestion des comptes
arrive avec le module Paramètres).

## Données d'exemple

Pour voir l'application remplie, la lancer **une fois** avec l'option `--demo` :

- Visual Studio : clic droit sur le projet → Propriétés → Déboguer → Arguments
  de la ligne de commande : `--demo`, puis F5.
- Ligne de commande : `dotnet run --project src\CentreSoutien.Web -- --demo`

Cela injecte 6 élèves, 4 groupes, 24 séances, 48 présences et 11 paiements
(dont un annulé par avoir). Sans cette option, la base reste vide, prête pour la
vraie saisie.

## Ce qui fonctionne dans cette version

- Connexion par identifiant et mot de passe, déconnexion, nom et rôle affichés
  en haut à droite.
- Barre latérale complète : Tableau de bord, Élèves, Inscriptions, Groupes,
  Emploi du temps, Présences, Paiements, Enseignants, Rapports, Paramètres.
  Chaque entrée n'apparaît que pour les rôles autorisés.
- Champ de recherche permanent dans la barre du haut (nom, téléphone, numéro de
  dossier) : la touche Entrée ouvre la liste des élèves filtrée.
- Liste des élèves : recherche, colonnes triables, clic sur une ligne pour
  ouvrir la fiche.
- Fiche élève : identité, contact du parent, matières et groupes, emploi du
  temps hebdomadaire, taux d'assiduité, historique des paiements avec numéro de
  reçu, et carte « Reste à payer ».
- Tableau de bord : élèves actifs, groupes ouverts, encaissé du mois, encaissé
  de l'année, derniers paiements.
- Paiements : liste filtrable (mois d'encaissement, type, mode, élève), totaux
  encaissé / annulé, numéro de reçu et statut sur chaque ligne, annulation d'un
  paiement par avoir.
- Saisie d'un paiement : élève, type (mensualité, frais d'inscription, autre),
  mois concerné, montant en dirhams, mode (espèces, chèque, virement, autre),
  référence obligatoire pour un chèque, payeur et observation. Le payeur et la
  mensualité se pré-remplissent dès que l'élève est choisi.
- Reçu imprimable : s'ouvre après l'enregistrement, avec l'en-tête du centre,
  l'élève, le montant en chiffres et en toutes lettres en français, le mois, le
  mode et le numéro de reçu. Deux formats au choix : A4 et ticket 80 mm.

## Paiements et reçus, concrètement

1. **Paiements → Nouveau paiement** : choisir l'élève, le type, le mois, le
   montant, le mode, puis « Enregistrer et imprimer le reçu ».
2. Le reçu s'ouvre : « Imprimer », ou choisir d'abord « Ticket 80 mm ».
3. Pour corriger une erreur : sur la ligne du paiement, l'icône rouge annule le
   paiement. Un motif est demandé, un avoir numéroté est émis, le paiement et son
   reçu restent visibles marqués « annulé », et le solde de l'élève est recalculé.
   Rien n'est jamais supprimé, aucun numéro n'est réutilisé.

## Règles déjà en place dans la base

- Tous les montants sont des entiers en centimes (300,00 DH = 30000).
- Un paiement ne se modifie ni ne se supprime : une erreur se corrige par une
  annulation (avoir numéroté), puis une nouvelle saisie.
- Les reçus sont numérotés séquentiellement et un numéro n'est jamais réutilisé.
- Chaque écriture sur l'argent, les présences et les inscriptions est recopiée
  dans le journal avec l'utilisateur et l'horodatage.
- Reste à payer = frais d'inscription + mensualités échues − paiements valides
  (les paiements annulés ne comptent pas). La règle est isolée dans
  `Services\SoldeCalculator.cs`, facile à ajuster.

## Organisation du code

- `Data\Sqlite\` : tout ce qui dépend du moteur (connexion, PRAGMA, verrou
  d'écriture, numérotation des reçus). Pour passer à SQL Server plus tard, seul
  ce dossier change.
- `Data\Repositories\` : toutes les requêtes SQL. Aucune page ne contient de SQL.
- `Services\` : règles métier (solde, mots de passe, formatage des montants et
  des dates).
- `Components\Pages\` : les écrans. `Components\Layout\` : la coquille (barre du
  haut, menu latéral).
- `Data\DonneesDemo.cs` : le jeu de démonstration.

## Limites connues

- SQLite convient à un poste au centre. Plusieurs postes simultanés en réseau
  demanderont SQL Server (le dossier `Data\Sqlite\` est le seul à remplacer).
- La table `Session` retient le dernier utilisateur connecté : c'est une
  application mono-poste.
- L'impression passe par la boîte de dialogue du navigateur (Ctrl+P ou le bouton
  « Imprimer ») : choisir l'imprimante, et pour un ticket sélectionner le format
  80 mm dans la page avant d'imprimer. Rien à installer.
- Le numéro de reçu suit le paramètre `FormatNumeroRecu` (`{Annee}-{Numero:000000}`),
  ce qui donne par exemple `2026-2027-000013`. Pour un numéro plus court, changer
  ce paramètre dans la table `Parametre`.
