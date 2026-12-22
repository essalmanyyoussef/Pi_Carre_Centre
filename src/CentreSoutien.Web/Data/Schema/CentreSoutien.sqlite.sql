/* =====================================================================
   CentreSoutien - Base de données du centre de soutien scolaire
   Version SQLite (poste unique, sans serveur SQL)
   ---------------------------------------------------------------------
   Script unique et ré-exécutable : on peut le lancer plusieurs fois de
   suite, sans erreur et sans créer de doublons.

   Exécution
     - en ligne de commande :  sqlite3 CentreSoutien.db < CentreSoutien.sql
     - ou depuis l'application au premier lancement : exécuter tout le
       texte du script sur une connexion neuve.

   Trois règles à connaître avant de lire ce fichier
     1. ARGENT : tous les montants sont des ENTIERS EN CENTIMES.
        300,00 DH est stocké 30000. L'application divise par 100 pour
        afficher et multiplie par 100 à la saisie. SQLite n'a pas de type
        décimal exact : des centimes entiers sont la seule façon de
        garantir que les soldes tombent juste au centime.
     2. DATES : texte ISO-8601. Date = 'AAAA-MM-JJ', date-heure =
        'AAAA-MM-JJ HH:MM:SS', heure = 'HH:MM'. Les contraintes CHECK
        refusent tout autre format.
     3. UTILISATEUR : il n'existe pas de SESSION_CONTEXT en SQLite. La
        table Session contient une seule ligne (Id = 1) avec le nom de
        la personne connectée ; l'application la met à jour à la
        connexion. Les déclencheurs du journal la lisent.

   Règle générale de l'argent (identique à la version SQL Server)
     Le chiffre d'affaires et les soldes se calculent TOUJOURS sur la
     table Paiement, en ne gardant que Statut = 'Valide'. La table Recu
     ne sert qu'à la numérotation et à l'impression.

   À faire à CHAQUE connexion depuis l'application
     PRAGMA foreign_keys = ON;
     PRAGMA busy_timeout = 5000;
   Sans le premier, SQLite n'applique aucune clé étrangère.
   ===================================================================== */

PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;
PRAGMA busy_timeout = 5000;

/* =====================================================================
   0. SESSION : qui agit (remplace SESSION_CONTEXT de SQL Server)
   ===================================================================== */

CREATE TABLE IF NOT EXISTS Session
(
    Id         INTEGER NOT NULL PRIMARY KEY CHECK (Id = 1),
    Utilisateur TEXT   NOT NULL,
    ModifieLe  TEXT   NOT NULL DEFAULT (datetime('now', 'localtime'))
);

INSERT OR IGNORE INTO Session (Id, Utilisateur) VALUES (1, 'systeme');
/* =====================================================================
   2. PARAMÉTRAGE GÉNÉRAL
   ===================================================================== */

CREATE TABLE IF NOT EXISTS AnneeScolaire
(
    AnneeScolaireId INTEGER PRIMARY KEY AUTOINCREMENT,
    Libelle         TEXT    NOT NULL UNIQUE,
    DateDebut       TEXT    NOT NULL CHECK (DateDebut LIKE '____-__-__'),
    DateFin         TEXT    NOT NULL CHECK (DateFin   LIKE '____-__-__'),
    EstActive       INTEGER NOT NULL DEFAULT 0 CHECK (EstActive IN (0, 1)),
    Notes           TEXT,
    DateCreation    TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    CHECK (DateFin > DateDebut)
);

/* Une seule année active à la fois (index partiel : équivalent SQLite
   de l'index filtré de SQL Server). */
CREATE UNIQUE INDEX IF NOT EXISTS UX_AnneeScolaire_UneActive
    ON AnneeScolaire (EstActive) WHERE EstActive = 1;

CREATE TABLE IF NOT EXISTS Parametre
(
    Cle         TEXT NOT NULL PRIMARY KEY,
    Valeur      TEXT,
    Description TEXT,
    ModifieLe   TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
    ModifiePar  TEXT
);

/* =====================================================================
   3. RÉFÉRENTIEL PÉDAGOGIQUE
   ===================================================================== */

CREATE TABLE IF NOT EXISTS Niveau
(
    NiveauId INTEGER PRIMARY KEY AUTOINCREMENT,
    Code     TEXT    NOT NULL UNIQUE,
    Libelle  TEXT    NOT NULL,
    Ordre    INTEGER NOT NULL,
    Actif    INTEGER NOT NULL DEFAULT 1 CHECK (Actif IN (0, 1))
);

CREATE TABLE IF NOT EXISTS Filiere
(
    FiliereId INTEGER PRIMARY KEY AUTOINCREMENT,
    Code      TEXT    NOT NULL UNIQUE,
    Libelle   TEXT    NOT NULL,
    Ordre     INTEGER NOT NULL DEFAULT 0,
    Actif     INTEGER NOT NULL DEFAULT 1 CHECK (Actif IN (0, 1))
);

CREATE TABLE IF NOT EXISTS NiveauFiliere
(
    NiveauFiliereId INTEGER PRIMARY KEY AUTOINCREMENT,
    NiveauId        INTEGER NOT NULL REFERENCES Niveau (NiveauId),
    FiliereId       INTEGER NOT NULL REFERENCES Filiere (FiliereId),
    UNIQUE (NiveauId, FiliereId)
);

CREATE TABLE IF NOT EXISTS Matiere
(
    MatiereId INTEGER PRIMARY KEY AUTOINCREMENT,
    Code      TEXT    NOT NULL UNIQUE,
    Libelle   TEXT    NOT NULL,
    Couleur   TEXT,
    Actif     INTEGER NOT NULL DEFAULT 1 CHECK (Actif IN (0, 1)),
    CHECK (Couleur IS NULL OR Couleur GLOB '#[0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]')
);

/* FiliereId NULL = la matière concerne tout le niveau.
   SQLite considère deux NULL comme différents dans une contrainte
   UNIQUE : l'index partiel qui suit ferme cette faille. */
CREATE TABLE IF NOT EXISTS NiveauMatiere
(
    NiveauMatiereId INTEGER PRIMARY KEY AUTOINCREMENT,
    NiveauId        INTEGER NOT NULL REFERENCES Niveau (NiveauId),
    FiliereId       INTEGER          REFERENCES Filiere (FiliereId),
    MatiereId       INTEGER NOT NULL REFERENCES Matiere (MatiereId),
    Ordre           INTEGER NOT NULL DEFAULT 0,
    Actif           INTEGER NOT NULL DEFAULT 1 CHECK (Actif IN (0, 1)),
    UNIQUE (NiveauId, FiliereId, MatiereId)
);

CREATE UNIQUE INDEX IF NOT EXISTS UX_NiveauMatiere_SansFiliere
    ON NiveauMatiere (NiveauId, MatiereId) WHERE FiliereId IS NULL;

/* =====================================================================
   4. PRIX ET RÉMUNÉRATION
   ===================================================================== */

CREATE TABLE IF NOT EXISTS Professeur
(
    ProfesseurId INTEGER PRIMARY KEY AUTOINCREMENT,
    Nom          TEXT    NOT NULL,
    Prenom       TEXT    NOT NULL,
    Telephone    TEXT,
    Email        TEXT,
    Matricule    TEXT,
    DateEmbauche TEXT,
    Notes        TEXT,
    Actif        INTEGER NOT NULL DEFAULT 1 CHECK (Actif IN (0, 1)),
    DateCreation TEXT    NOT NULL DEFAULT (datetime('now', 'localtime'))
);

CREATE TABLE IF NOT EXISTS Salle
(
    SalleId  INTEGER PRIMARY KEY AUTOINCREMENT,
    Nom      TEXT    NOT NULL UNIQUE,
    Capacite INTEGER NOT NULL CHECK (Capacite > 0),
    Etage    TEXT,
    Notes    TEXT,
    Actif    INTEGER NOT NULL DEFAULT 1 CHECK (Actif IN (0, 1))
);

/* Tarif mensuel en centimes : 30000 = 300,00 DH. */
CREATE TABLE IF NOT EXISTS Tarif
(
    TarifId         INTEGER PRIMARY KEY AUTOINCREMENT,
    AnneeScolaireId INTEGER NOT NULL REFERENCES AnneeScolaire (AnneeScolaireId),
    NiveauId        INTEGER NOT NULL REFERENCES Niveau (NiveauId),
    MatiereId       INTEGER NOT NULL REFERENCES Matiere (MatiereId),
    MontantMensuel  INTEGER NOT NULL CHECK (MontantMensuel >= 0),
    DateDebut       TEXT    NOT NULL DEFAULT (date('now', 'localtime')),
    Actif           INTEGER NOT NULL DEFAULT 1 CHECK (Actif IN (0, 1))
);

CREATE UNIQUE INDEX IF NOT EXISTS UX_Tarif_Actif
    ON Tarif (AnneeScolaireId, NiveauId, MatiereId) WHERE Actif = 1;

CREATE TABLE IF NOT EXISTS Pack
(
    PackId          INTEGER PRIMARY KEY AUTOINCREMENT,
    AnneeScolaireId INTEGER NOT NULL REFERENCES AnneeScolaire (AnneeScolaireId),
    NiveauId        INTEGER NOT NULL REFERENCES Niveau (NiveauId),
    Code            TEXT    NOT NULL,
    Libelle         TEXT    NOT NULL,
    MontantMensuel  INTEGER NOT NULL CHECK (MontantMensuel >= 0),
    Actif           INTEGER NOT NULL DEFAULT 1 CHECK (Actif IN (0, 1)),
    UNIQUE (AnneeScolaireId, Code),
    UNIQUE (PackId, AnneeScolaireId)
);

CREATE TABLE IF NOT EXISTS PackMatiere
(
    PackMatiereId INTEGER PRIMARY KEY AUTOINCREMENT,
    PackId        INTEGER NOT NULL REFERENCES Pack (PackId),
    MatiereId     INTEGER NOT NULL REFERENCES Matiere (MatiereId),
    UNIQUE (PackId, MatiereId)
);

CREATE TABLE IF NOT EXISTS BaremeProfesseur
(
    BaremeProfesseurId INTEGER PRIMARY KEY AUTOINCREMENT,
    AnneeScolaireId    INTEGER NOT NULL REFERENCES AnneeScolaire (AnneeScolaireId),
    NiveauId           INTEGER NOT NULL REFERENCES Niveau (NiveauId),
    MatiereId          INTEGER NOT NULL REFERENCES Matiere (MatiereId),
    MontantParEleve    INTEGER NOT NULL CHECK (MontantParEleve >= 0),
    DateDebut          TEXT    NOT NULL DEFAULT (date('now', 'localtime')),
    Actif              INTEGER NOT NULL DEFAULT 1 CHECK (Actif IN (0, 1))
);

CREATE UNIQUE INDEX IF NOT EXISTS UX_BaremeProfesseur_Actif
    ON BaremeProfesseur (AnneeScolaireId, NiveauId, MatiereId) WHERE Actif = 1;
/* =====================================================================
   5. ORGANISATION : GROUPES, CRÉNEAUX, ÉLÈVES, INSCRIPTIONS
   ===================================================================== */

CREATE TABLE IF NOT EXISTS Groupe
(
    GroupeId        INTEGER PRIMARY KEY AUTOINCREMENT,
    AnneeScolaireId INTEGER NOT NULL REFERENCES AnneeScolaire (AnneeScolaireId),
    Code            TEXT    NOT NULL,
    Libelle         TEXT,
    NiveauId        INTEGER NOT NULL REFERENCES Niveau (NiveauId),
    FiliereId       INTEGER          REFERENCES Filiere (FiliereId),
    MatiereId       INTEGER NOT NULL REFERENCES Matiere (MatiereId),
    ProfesseurId    INTEGER NOT NULL REFERENCES Professeur (ProfesseurId),
    SalleId         INTEGER NOT NULL REFERENCES Salle (SalleId),
    CapaciteMax     INTEGER NOT NULL CHECK (CapaciteMax > 0),
    DateOuverture   TEXT    NOT NULL DEFAULT (date('now', 'localtime')),
    DateFermeture   TEXT,
    Actif           INTEGER NOT NULL DEFAULT 1 CHECK (Actif IN (0, 1)),
    Notes           TEXT,
    UNIQUE (AnneeScolaireId, Code),
    UNIQUE (GroupeId, AnneeScolaireId),
    CHECK (DateFermeture IS NULL OR DateFermeture >= DateOuverture)
);

/* 1 = lundi ... 7 = dimanche. Heures au format 'HH:MM'. */
CREATE TABLE IF NOT EXISTS GroupeCreneau
(
    GroupeCreneauId INTEGER PRIMARY KEY AUTOINCREMENT,
    GroupeId        INTEGER NOT NULL REFERENCES Groupe (GroupeId),
    JourSemaine     INTEGER NOT NULL CHECK (JourSemaine BETWEEN 1 AND 7),
    HeureDebut      TEXT    NOT NULL CHECK (HeureDebut GLOB '[0-2][0-9]:[0-5][0-9]'),
    HeureFin        TEXT    NOT NULL CHECK (HeureFin   GLOB '[0-2][0-9]:[0-5][0-9]'),
    UNIQUE (GroupeId, JourSemaine, HeureDebut),
    CHECK (HeureFin > HeureDebut)
);

CREATE TABLE IF NOT EXISTS Eleve
(
    EleveId         INTEGER PRIMARY KEY AUTOINCREMENT,
    Matricule       TEXT    NOT NULL UNIQUE,
    Nom             TEXT    NOT NULL,
    Prenom          TEXT    NOT NULL,
    Sexe            TEXT,
    DateNaissance   TEXT,
    Ecole           TEXT,
    NiveauScolaire  TEXT,
    TelephoneEleve  TEXT,
    NomParent       TEXT,
    TelephoneParent TEXT,
    EmailParent     TEXT,
    Adresse         TEXT,
    Notes           TEXT,
    Actif           INTEGER NOT NULL DEFAULT 1 CHECK (Actif IN (0, 1)),
    DateCreation    TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    CHECK (Sexe IS NULL OR Sexe IN ('M', 'F')),
    CHECK (DateNaissance IS NULL OR DateNaissance LIKE '____-__-__')
);

CREATE TABLE IF NOT EXISTS Inscription
(
    InscriptionId    INTEGER PRIMARY KEY AUTOINCREMENT,
    AnneeScolaireId  INTEGER NOT NULL REFERENCES AnneeScolaire (AnneeScolaireId),
    EleveId          INTEGER NOT NULL REFERENCES Eleve (EleveId),
    GroupeId         INTEGER NOT NULL,
    DateInscription  TEXT    NOT NULL DEFAULT (date('now', 'localtime')),
    DateDebut        TEXT    NOT NULL DEFAULT (date('now', 'localtime')),
    DateFin          TEXT,
    FraisInscription INTEGER NOT NULL DEFAULT 0 CHECK (FraisInscription >= 0),
    Statut           TEXT    NOT NULL DEFAULT 'Active',
    MotifArret       TEXT,
    Notes            TEXT,
    CreeLe           TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    CreePar          TEXT,
    UNIQUE (AnneeScolaireId, EleveId, GroupeId),
    UNIQUE (InscriptionId, AnneeScolaireId),
    /* Empêche une inscription dans un groupe d'une autre année. */
    FOREIGN KEY (GroupeId, AnneeScolaireId) REFERENCES Groupe (GroupeId, AnneeScolaireId),
    CHECK (Statut IN ('Active', 'Arretee')),
    CHECK (DateFin IS NULL OR DateFin >= DateDebut),
    CHECK ((Statut = 'Arretee' AND DateFin IS NOT NULL)
        OR (Statut = 'Active'  AND DateFin IS NULL))
);

CREATE TABLE IF NOT EXISTS PackEleve
(
    PackEleveId     INTEGER PRIMARY KEY AUTOINCREMENT,
    AnneeScolaireId INTEGER NOT NULL REFERENCES AnneeScolaire (AnneeScolaireId),
    EleveId         INTEGER NOT NULL REFERENCES Eleve (EleveId),
    PackId          INTEGER NOT NULL,
    DateDebut       TEXT    NOT NULL DEFAULT (date('now', 'localtime')),
    DateFin         TEXT,
    Actif           INTEGER NOT NULL DEFAULT 1 CHECK (Actif IN (0, 1)),
    Notes           TEXT,
    CreeLe          TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    CreePar         TEXT,
    FOREIGN KEY (PackId, AnneeScolaireId) REFERENCES Pack (PackId, AnneeScolaireId),
    CHECK (DateFin IS NULL OR DateFin >= DateDebut)
);

CREATE UNIQUE INDEX IF NOT EXISTS UX_PackEleve_Actif
    ON PackEleve (AnneeScolaireId, EleveId) WHERE Actif = 1;

CREATE TABLE IF NOT EXISTS ListeAttente
(
    ListeAttenteId INTEGER PRIMARY KEY AUTOINCREMENT,
    GroupeId       INTEGER NOT NULL REFERENCES Groupe (GroupeId),
    EleveId        INTEGER NOT NULL REFERENCES Eleve (EleveId),
    DateDemande    TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    Ordre          INTEGER NOT NULL DEFAULT 0,
    Statut         TEXT    NOT NULL DEFAULT 'EnAttente',
    Notes          TEXT,
    UNIQUE (GroupeId, EleveId),
    CHECK (Statut IN ('EnAttente', 'Inscrit', 'Annule'))
);

/* =====================================================================
   6. SÉANCES ET PRÉSENCES
   ===================================================================== */

CREATE TABLE IF NOT EXISTS Seance
(
    SeanceId        INTEGER PRIMARY KEY AUTOINCREMENT,
    GroupeId        INTEGER NOT NULL REFERENCES Groupe (GroupeId),
    DateSeance      TEXT    NOT NULL CHECK (DateSeance LIKE '____-__-__'),
    HeureDebut      TEXT    NOT NULL CHECK (HeureDebut GLOB '[0-2][0-9]:[0-5][0-9]'),
    HeureFin        TEXT    NOT NULL CHECK (HeureFin   GLOB '[0-2][0-9]:[0-5][0-9]'),
    SalleId         INTEGER NOT NULL REFERENCES Salle (SalleId),
    ProfesseurId    INTEGER NOT NULL REFERENCES Professeur (ProfesseurId),
    Statut          TEXT    NOT NULL DEFAULT 'Planifiee',
    MotifAnnulation TEXT,
    Notes           TEXT,
    CreeLe          TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    CreePar         TEXT,
    UNIQUE (GroupeId, DateSeance, HeureDebut),
    CHECK (HeureFin > HeureDebut),
    CHECK (Statut IN ('Planifiee', 'Tenue', 'Annulee')),
    CHECK (Statut <> 'Annulee' OR MotifAnnulation IS NOT NULL)
);

CREATE TABLE IF NOT EXISTS Presence
(
    PresenceId   INTEGER PRIMARY KEY AUTOINCREMENT,
    SeanceId     INTEGER NOT NULL REFERENCES Seance (SeanceId),
    EleveId      INTEGER NOT NULL REFERENCES Eleve (EleveId),
    Etat         TEXT    NOT NULL,
    HeureArrivee TEXT,
    Motif        TEXT,
    DateSaisie   TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    SaisiPar     TEXT,
    UNIQUE (SeanceId, EleveId),
    CHECK (Etat IN ('Present', 'Absent', 'Retard', 'Justifie')),
    CHECK (HeureArrivee IS NULL OR HeureArrivee GLOB '[0-2][0-9]:[0-5][0-9]')
);
/* =====================================================================
   7. ARGENT : PAIEMENTS, REÇUS, PAIE DES PROFESSEURS
   ---------------------------------------------------------------------
   Tous les montants sont en centimes (30000 = 300,00 DH).
   Un paiement ne se supprime ni ne se modifie : une erreur se corrige
   par une annulation (avoir) puis une nouvelle saisie.
   ===================================================================== */

CREATE TABLE IF NOT EXISTS Paiement
(
    PaiementId      INTEGER PRIMARY KEY AUTOINCREMENT,
    AnneeScolaireId INTEGER NOT NULL REFERENCES AnneeScolaire (AnneeScolaireId),
    EleveId         INTEGER NOT NULL REFERENCES Eleve (EleveId),
    TypePaiement    TEXT    NOT NULL DEFAULT 'Mensualite',
    MoisConcerne    TEXT,
    DatePaiement    TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    Montant         INTEGER NOT NULL CHECK (Montant > 0),
    ModePaiement    TEXT    NOT NULL,
    Reference       TEXT,
    PayeurNom       TEXT,
    Observation     TEXT,
    Statut          TEXT    NOT NULL DEFAULT 'Valide',
    DateAnnulation  TEXT,
    AnnulePar       TEXT,
    MotifAnnulation TEXT,
    CreeLe          TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    CreePar         TEXT,
    UNIQUE (PaiementId, AnneeScolaireId, EleveId),
    CHECK (TypePaiement IN ('Mensualite', 'FraisInscription', 'Autre')),
    CHECK (MoisConcerne IS NULL OR MoisConcerne LIKE '____-__-01'),
    CHECK ((TypePaiement =  'Mensualite' AND MoisConcerne IS NOT NULL)
        OR (TypePaiement <> 'Mensualite' AND MoisConcerne IS NULL)),
    CHECK (ModePaiement IN ('Espece', 'Virement', 'Cheque', 'Autre')),
    CHECK (Statut IN ('Valide', 'Annule')),
    CHECK (ModePaiement <> 'Cheque' OR Reference IS NOT NULL),
    CHECK ((Statut = 'Valide' AND DateAnnulation IS NULL AND MotifAnnulation IS NULL)
        OR (Statut = 'Annule' AND DateAnnulation IS NOT NULL AND MotifAnnulation IS NOT NULL))
);

CREATE TABLE IF NOT EXISTS CompteurRecu
(
    AnneeScolaireId INTEGER PRIMARY KEY REFERENCES AnneeScolaire (AnneeScolaireId),
    DernierNumero   INTEGER NOT NULL DEFAULT 0 CHECK (DernierNumero >= 0),
    MisAJourLe      TEXT    NOT NULL DEFAULT (datetime('now', 'localtime'))
);

CREATE TABLE IF NOT EXISTS Recu
(
    RecuId          INTEGER PRIMARY KEY AUTOINCREMENT,
    AnneeScolaireId INTEGER NOT NULL REFERENCES AnneeScolaire (AnneeScolaireId),
    Numero          INTEGER NOT NULL,
    TypeRecu        TEXT    NOT NULL DEFAULT 'Recu',
    DateRecu        TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    PaiementId      INTEGER,
    EleveId         INTEGER NOT NULL REFERENCES Eleve (EleveId),
    Montant         INTEGER NOT NULL CHECK (Montant > 0),
    ModePaiement    TEXT    NOT NULL,
    PayeurNom       TEXT,
    RecuAnnuleId    INTEGER REFERENCES Recu (RecuId),
    Statut          TEXT    NOT NULL DEFAULT 'Valide',
    ImprimeLe       TEXT,
    CreeLe          TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    CreePar         TEXT,
    UNIQUE (AnneeScolaireId, Numero),
    /* Le reçu reprend l'année et l'élève du paiement. */
    FOREIGN KEY (PaiementId, AnneeScolaireId, EleveId)
        REFERENCES Paiement (PaiementId, AnneeScolaireId, EleveId),
    CHECK (TypeRecu IN ('Recu', 'Avoir')),
    CHECK (Statut IN ('Valide', 'Annule')),
    CHECK (ModePaiement IN ('Espece', 'Virement', 'Cheque', 'Autre')),
    CHECK ((TypeRecu = 'Avoir' AND PaiementId IS NULL     AND RecuAnnuleId IS NOT NULL)
        OR (TypeRecu = 'Recu'  AND PaiementId IS NOT NULL AND RecuAnnuleId IS NULL))
);

CREATE UNIQUE INDEX IF NOT EXISTS UX_Recu_Paiement
    ON Recu (PaiementId) WHERE PaiementId IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS UX_Recu_Avoir
    ON Recu (RecuAnnuleId) WHERE RecuAnnuleId IS NOT NULL;

CREATE TABLE IF NOT EXISTS PaiementDetail
(
    PaiementDetailId INTEGER PRIMARY KEY AUTOINCREMENT,
    PaiementId       INTEGER NOT NULL REFERENCES Paiement (PaiementId),
    InscriptionId    INTEGER NOT NULL,
    AnneeScolaireId  INTEGER NOT NULL,
    MontantAffecte   INTEGER NOT NULL CHECK (MontantAffecte > 0),
    UNIQUE (PaiementId, InscriptionId),
    FOREIGN KEY (InscriptionId, AnneeScolaireId)
        REFERENCES Inscription (InscriptionId, AnneeScolaireId)
);

CREATE TABLE IF NOT EXISTS FichePaie
(
    FichePaieId     INTEGER PRIMARY KEY AUTOINCREMENT,
    AnneeScolaireId INTEGER NOT NULL REFERENCES AnneeScolaire (AnneeScolaireId),
    ProfesseurId    INTEGER NOT NULL REFERENCES Professeur (ProfesseurId),
    Mois            TEXT    NOT NULL CHECK (Mois LIKE '____-__-01'),
    NbElevesTotal   INTEGER NOT NULL DEFAULT 0 CHECK (NbElevesTotal >= 0),
    MontantTotal    INTEGER NOT NULL DEFAULT 0 CHECK (MontantTotal >= 0),
    Statut          TEXT    NOT NULL DEFAULT 'Brouillon',
    DatePaiement    TEXT,
    ModePaiement    TEXT,
    Reference       TEXT,
    Observation     TEXT,
    CreeLe          TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    CreePar         TEXT,
    ValideeLe       TEXT,
    ValideePar      TEXT,
    UNIQUE (AnneeScolaireId, ProfesseurId, Mois),
    CHECK (Statut IN ('Brouillon', 'Validee', 'Payee')),
    CHECK (ModePaiement IS NULL OR ModePaiement IN ('Espece', 'Virement', 'Cheque', 'Autre')),
    CHECK (Statut <> 'Payee' OR DatePaiement IS NOT NULL)
);

CREATE TABLE IF NOT EXISTS FichePaieLigne
(
    FichePaieLigneId INTEGER PRIMARY KEY AUTOINCREMENT,
    FichePaieId      INTEGER NOT NULL REFERENCES FichePaie (FichePaieId),
    GroupeId         INTEGER NOT NULL REFERENCES Groupe (GroupeId),
    NiveauId         INTEGER NOT NULL REFERENCES Niveau (NiveauId),
    MatiereId        INTEGER NOT NULL REFERENCES Matiere (MatiereId),
    NombreEleves     INTEGER NOT NULL CHECK (NombreEleves >= 0),
    MontantParEleve  INTEGER NOT NULL CHECK (MontantParEleve >= 0),
    Montant          INTEGER NOT NULL CHECK (Montant >= 0),
    UNIQUE (FichePaieId, GroupeId),
    /* Le montant de la ligne est forcément le produit : erreur impossible. */
    CHECK (Montant = NombreEleves * MontantParEleve)
);

/* =====================================================================
   8. UTILISATEURS ET JOURNAL
   ===================================================================== */

CREATE TABLE IF NOT EXISTS Utilisateur
(
    UtilisateurId         INTEGER PRIMARY KEY AUTOINCREMENT,
    NomUtilisateur        TEXT    NOT NULL UNIQUE,
    NomComplet            TEXT    NOT NULL,
    MotDePasseHash        TEXT,
    MotDePasseSel         TEXT,
    RoleUtilisateur       TEXT    NOT NULL,
    ProfesseurId          INTEGER REFERENCES Professeur (ProfesseurId),
    Actif                 INTEGER NOT NULL DEFAULT 1 CHECK (Actif IN (0, 1)),
    DoitChangerMotDePasse INTEGER NOT NULL DEFAULT 1 CHECK (DoitChangerMotDePasse IN (0, 1)),
    DerniereConnexion     TEXT,
    CreeLe                TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    CHECK (RoleUtilisateur IN ('Admin', 'Secretaire', 'Professeur', 'Lecture')),
    CHECK (RoleUtilisateur <> 'Professeur' OR ProfesseurId IS NOT NULL)
);

CREATE TABLE IF NOT EXISTS Journal
(
    JournalId   INTEGER PRIMARY KEY AUTOINCREMENT,
    DateHeure   TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    Utilisateur TEXT    NOT NULL,
    TableName   TEXT    NOT NULL,
    Cle         INTEGER,
    Action      TEXT    NOT NULL,
    ValeurAvant TEXT,
    ValeurApres TEXT,
    Contexte    TEXT,
    CHECK (Action IN ('INSERT', 'UPDATE', 'DELETE'))
);
/* =====================================================================
   9. INDEX
   SQLite n'a pas de clause INCLUDE : on indexe les colonnes de recherche,
   le moteur lit le reste dans la table.
   ===================================================================== */

CREATE INDEX IF NOT EXISTS IX_Groupe_Annee      ON Groupe (AnneeScolaireId, Actif);
CREATE INDEX IF NOT EXISTS IX_Groupe_Professeur ON Groupe (ProfesseurId);
CREATE INDEX IF NOT EXISTS IX_Groupe_Salle      ON Groupe (SalleId);
CREATE INDEX IF NOT EXISTS IX_Groupe_Matiere    ON Groupe (MatiereId);

CREATE INDEX IF NOT EXISTS IX_GroupeCreneau_Jour ON GroupeCreneau (JourSemaine, HeureDebut);

CREATE INDEX IF NOT EXISTS IX_Eleve_Nom             ON Eleve (Nom, Prenom);
CREATE INDEX IF NOT EXISTS IX_Eleve_TelephoneParent ON Eleve (TelephoneParent);
CREATE INDEX IF NOT EXISTS IX_Eleve_TelephoneEleve  ON Eleve (TelephoneEleve);

CREATE INDEX IF NOT EXISTS IX_Inscription_Groupe ON Inscription (GroupeId, Statut);
CREATE INDEX IF NOT EXISTS IX_Inscription_Eleve  ON Inscription (EleveId, AnneeScolaireId);
CREATE INDEX IF NOT EXISTS IX_Inscription_Annee  ON Inscription (AnneeScolaireId, Statut);
CREATE INDEX IF NOT EXISTS IX_PackEleve_Eleve    ON PackEleve (EleveId, AnneeScolaireId);
CREATE INDEX IF NOT EXISTS IX_ListeAttente_Groupe ON ListeAttente (GroupeId, Statut, Ordre);

CREATE INDEX IF NOT EXISTS IX_Seance_Date       ON Seance (DateSeance);
CREATE INDEX IF NOT EXISTS IX_Seance_Professeur ON Seance (ProfesseurId, DateSeance);
CREATE INDEX IF NOT EXISTS IX_Seance_Salle      ON Seance (SalleId, DateSeance);
CREATE INDEX IF NOT EXISTS IX_Presence_Eleve    ON Presence (EleveId);

CREATE INDEX IF NOT EXISTS IX_Paiement_Eleve     ON Paiement (EleveId, MoisConcerne);
CREATE INDEX IF NOT EXISTS IX_Paiement_AnneeDate ON Paiement (AnneeScolaireId, DatePaiement);
CREATE INDEX IF NOT EXISTS IX_Paiement_Mois      ON Paiement (MoisConcerne, Statut, TypePaiement);
CREATE INDEX IF NOT EXISTS IX_PaiementDetail_Inscription ON PaiementDetail (InscriptionId);

CREATE INDEX IF NOT EXISTS IX_FichePaie_Professeur ON FichePaie (ProfesseurId, Mois);
CREATE INDEX IF NOT EXISTS IX_FichePaieLigne_Fiche ON FichePaieLigne (FichePaieId);

CREATE INDEX IF NOT EXISTS IX_Journal_Date  ON Journal (DateHeure);
CREATE INDEX IF NOT EXISTS IX_Journal_Table ON Journal (TableName, Cle, DateHeure);
/* =====================================================================
   10. DONNÉES DE BASE
   Ré-exécutable : chaque ligne n'est insérée que si elle n'existe pas
   déjà (repérage par Code). Une donnée modifiée par l'administrateur
   n'est jamais écrasée.
   Montants en centimes : 30000 = 300,00 DH.
   ===================================================================== */

/* --- 10.1 Année scolaire -------------------------------------------- */
INSERT INTO AnneeScolaire (Libelle, DateDebut, DateFin, EstActive, Notes)
SELECT '2026-2027', '2026-09-01', '2027-07-31', 1, 'Année en cours'
WHERE NOT EXISTS (SELECT 1 FROM AnneeScolaire WHERE Libelle = '2026-2027');

/* --- 10.2 Paramètres du centre --------------------------------------- */
INSERT INTO Parametre (Cle, Valeur, Description)
SELECT v.Cle, v.Valeur, v.Description
FROM (
           SELECT 'NomCentre' AS Cle, 'Centre de soutien scolaire' AS Valeur, 'Nom imprimé en haut des reçus' AS Description
           UNION ALL SELECT 'Adresse', '', 'Adresse du centre'
           UNION ALL SELECT 'Ville', '', 'Ville'
           UNION ALL SELECT 'Telephone', '', 'Téléphone du centre'
           UNION ALL SELECT 'Devise', 'MAD', 'Code devise (MAD = dirham)'
           UNION ALL SELECT 'SymboleDevise', 'DH', 'Symbole affiché à côté des montants'
           UNION ALL SELECT 'FormatNumeroRecu', '{Annee}-{Numero:000000}', 'Format du numéro de reçu affiché'
           UNION ALL SELECT 'DureeSeanceMinutes', '120', 'Durée par défaut d''une séance, en minutes'
       ) v
WHERE NOT EXISTS (SELECT 1 FROM Parametre p WHERE p.Cle = v.Cle);

/* --- 10.3 Niveaux ---------------------------------------------------- */
INSERT INTO Niveau (Code, Libelle, Ordre)
SELECT v.Code, v.Libelle, v.Ordre
FROM (
           SELECT '4COL' AS Code, '4ème collège' AS Libelle, '1' AS Ordre
           UNION ALL SELECT '3COL', '3ème collège', '2'
           UNION ALL SELECT 'TC', 'Tronc commun', '3'
           UNION ALL SELECT '1BAC', '1ère bac', '4'
           UNION ALL SELECT '2BAC', '2ème bac', '5'
       ) v
WHERE NOT EXISTS (SELECT 1 FROM Niveau n WHERE n.Code = v.Code);

/* --- 10.4 Filières --------------------------------------------------- */
INSERT INTO Filiere (Code, Libelle, Ordre)
SELECT v.Code, v.Libelle, v.Ordre
FROM (
           SELECT 'TCS' AS Code, 'Tronc commun scientifique' AS Libelle, '1' AS Ordre
           UNION ALL SELECT 'TCL', 'Tronc commun littéraire', '2'
           UNION ALL SELECT '1SM', '1ère bac Sciences mathématiques', '3'
           UNION ALL SELECT '1SE', '1ère bac Sciences expérimentales', '4'
           UNION ALL SELECT '1SEG', '1ère bac Sciences économiques et gestion', '5'
           UNION ALL SELECT '2SM', '2ème bac Sciences mathématiques', '6'
           UNION ALL SELECT '2SVT', '2ème bac Sciences de la vie et de la Terre', '7'
           UNION ALL SELECT '2PC', '2ème bac Sciences physiques', '8'
           UNION ALL SELECT '2SEG', '2ème bac Sciences économiques et gestion', '9'
       ) v
WHERE NOT EXISTS (SELECT 1 FROM Filiere f WHERE f.Code = v.Code);

/* --- 10.5 Filières par niveau ---------------------------------------- */
INSERT INTO NiveauFiliere (NiveauId, FiliereId)
SELECT n.NiveauId, f.FiliereId
FROM (
           SELECT 'TC' AS CN, 'TCS' AS CF
           UNION ALL SELECT 'TC',   'TCL'
           UNION ALL SELECT '1BAC', '1SM'
           UNION ALL SELECT '1BAC', '1SE'
           UNION ALL SELECT '1BAC', '1SEG'
           UNION ALL SELECT '2BAC', '2SM'
           UNION ALL SELECT '2BAC', '2SVT'
           UNION ALL SELECT '2BAC', '2PC'
           UNION ALL SELECT '2BAC', '2SEG'
       ) v
JOIN Niveau  n ON n.Code = v.CN
JOIN Filiere f ON f.Code = v.CF
WHERE NOT EXISTS (SELECT 1 FROM NiveauFiliere x WHERE x.NiveauId = n.NiveauId AND x.FiliereId = f.FiliereId);

/* --- 10.6 Matières --------------------------------------------------- */
INSERT INTO Matiere (Code, Libelle, Couleur)
SELECT v.Code, v.Libelle, v.Couleur
FROM (
           SELECT 'MATH' AS Code, 'Mathématiques' AS Libelle, '#2563EB' AS Couleur
           UNION ALL SELECT 'PC', 'Physique-Chimie', '#7C3AED'
           UNION ALL SELECT 'SVT', 'Sciences de la vie et de la Terre', '#059669'
           UNION ALL SELECT 'FR', 'Français', '#DC2626'
           UNION ALL SELECT 'ANG', 'Anglais', '#0891B2'
           UNION ALL SELECT 'AR', 'Arabe', '#B45309'
           UNION ALL SELECT 'HG', 'Histoire-Géographie', '#92400E'
           UNION ALL SELECT 'EI', 'Éducation islamique', '#4B5563'
           UNION ALL SELECT 'PHILO', 'Philosophie', '#DB2777'
           UNION ALL SELECT 'ECO', 'Sciences économiques', '#65A30D'
       ) v
WHERE NOT EXISTS (SELECT 1 FROM Matiere m WHERE m.Code = v.Code);

/* --- 10.7 Matières par niveau et par filière -------------------------
   CF NULL : la matière concerne tout le niveau (collège).             */
INSERT INTO NiveauMatiere (NiveauId, FiliereId, MatiereId, Ordre)
SELECT n.NiveauId, f.FiliereId, m.MatiereId, v.Ordre
FROM (
           SELECT '4COL' AS CN, NULL AS CF, 'MATH' AS CM, 1 AS Ordre
           UNION ALL SELECT '4COL', NULL, 'PC', 2
           UNION ALL SELECT '4COL', NULL, 'SVT', 3
           UNION ALL SELECT '4COL', NULL, 'FR', 4
           UNION ALL SELECT '4COL', NULL, 'ANG', 5
           UNION ALL SELECT '4COL', NULL, 'AR', 6
           UNION ALL SELECT '3COL', NULL, 'MATH', 1
           UNION ALL SELECT '3COL', NULL, 'PC', 2
           UNION ALL SELECT '3COL', NULL, 'SVT', 3
           UNION ALL SELECT '3COL', NULL, 'FR', 4
           UNION ALL SELECT '3COL', NULL, 'ANG', 5
           UNION ALL SELECT '3COL', NULL, 'AR', 6
           UNION ALL SELECT 'TC', 'TCS', 'MATH', 1
           UNION ALL SELECT 'TC', 'TCS', 'PC', 2
           UNION ALL SELECT 'TC', 'TCS', 'SVT', 3
           UNION ALL SELECT 'TC', 'TCS', 'FR', 4
           UNION ALL SELECT 'TC', 'TCS', 'ANG', 5
           UNION ALL SELECT 'TC', 'TCL', 'FR', 1
           UNION ALL SELECT 'TC', 'TCL', 'AR', 2
           UNION ALL SELECT 'TC', 'TCL', 'HG', 3
           UNION ALL SELECT 'TC', 'TCL', 'EI', 4
           UNION ALL SELECT 'TC', 'TCL', 'ANG', 5
           UNION ALL SELECT '1BAC', '1SM', 'MATH', 1
           UNION ALL SELECT '1BAC', '1SM', 'PC', 2
           UNION ALL SELECT '1BAC', '1SM', 'SVT', 3
           UNION ALL SELECT '1BAC', '1SM', 'FR', 4
           UNION ALL SELECT '1BAC', '1SM', 'ANG', 5
           UNION ALL SELECT '1BAC', '1SE', 'MATH', 1
           UNION ALL SELECT '1BAC', '1SE', 'PC', 2
           UNION ALL SELECT '1BAC', '1SE', 'SVT', 3
           UNION ALL SELECT '1BAC', '1SE', 'FR', 4
           UNION ALL SELECT '1BAC', '1SE', 'ANG', 5
           UNION ALL SELECT '1BAC', '1SEG', 'MATH', 1
           UNION ALL SELECT '1BAC', '1SEG', 'ECO', 2
           UNION ALL SELECT '1BAC', '1SEG', 'FR', 3
           UNION ALL SELECT '1BAC', '1SEG', 'ANG', 4
           UNION ALL SELECT '1BAC', '1SEG', 'HG', 5
           UNION ALL SELECT '2BAC', '2SM', 'MATH', 1
           UNION ALL SELECT '2BAC', '2SM', 'PC', 2
           UNION ALL SELECT '2BAC', '2SM', 'SVT', 3
           UNION ALL SELECT '2BAC', '2SM', 'FR', 4
           UNION ALL SELECT '2BAC', '2SM', 'ANG', 5
           UNION ALL SELECT '2BAC', '2SM', 'PHILO', 6
           UNION ALL SELECT '2BAC', '2SVT', 'MATH', 1
           UNION ALL SELECT '2BAC', '2SVT', 'PC', 2
           UNION ALL SELECT '2BAC', '2SVT', 'SVT', 3
           UNION ALL SELECT '2BAC', '2SVT', 'FR', 4
           UNION ALL SELECT '2BAC', '2SVT', 'ANG', 5
           UNION ALL SELECT '2BAC', '2SVT', 'PHILO', 6
           UNION ALL SELECT '2BAC', '2PC', 'MATH', 1
           UNION ALL SELECT '2BAC', '2PC', 'PC', 2
           UNION ALL SELECT '2BAC', '2PC', 'SVT', 3
           UNION ALL SELECT '2BAC', '2PC', 'FR', 4
           UNION ALL SELECT '2BAC', '2PC', 'ANG', 5
           UNION ALL SELECT '2BAC', '2PC', 'PHILO', 6
           UNION ALL SELECT '2BAC', '2SEG', 'MATH', 1
           UNION ALL SELECT '2BAC', '2SEG', 'ECO', 2
           UNION ALL SELECT '2BAC', '2SEG', 'FR', 3
           UNION ALL SELECT '2BAC', '2SEG', 'ANG', 4
           UNION ALL SELECT '2BAC', '2SEG', 'HG', 5
           UNION ALL SELECT '2BAC', '2SEG', 'PHILO', 6
       ) v
JOIN Niveau  n ON n.Code = v.CN
JOIN Matiere m ON m.Code = v.CM
LEFT JOIN Filiere f ON f.Code = v.CF
WHERE NOT EXISTS (
        SELECT 1 FROM NiveauMatiere x
        WHERE x.NiveauId  = n.NiveauId
          AND x.MatiereId = m.MatiereId
          AND ((x.FiliereId IS NULL AND f.FiliereId IS NULL) OR x.FiliereId = f.FiliereId));

/* --- 10.8 Tarifs par défaut : 300,00 DH par matière et par mois -----
   Une ligne par couple niveau + matière de l'année active.              */
INSERT INTO Tarif (AnneeScolaireId, NiveauId, MatiereId, MontantMensuel, DateDebut, Actif)
SELECT a.AnneeScolaireId, nm.NiveauId, nm.MatiereId, 30000, a.DateDebut, 1
FROM AnneeScolaire a
CROSS JOIN (SELECT DISTINCT NiveauId, MatiereId FROM NiveauMatiere) nm
WHERE a.EstActive = 1
  AND NOT EXISTS (SELECT 1 FROM Tarif t
                  WHERE t.AnneeScolaireId = a.AnneeScolaireId
                    AND t.NiveauId = nm.NiveauId
                    AND t.MatiereId = nm.MatiereId);

/* --- 10.9 Packs : trois matières à 500,00 DH ------------------------ */
INSERT INTO Pack (AnneeScolaireId, NiveauId, Code, Libelle, MontantMensuel, Actif)
SELECT a.AnneeScolaireId, n.NiveauId, v.Code, v.Libelle, v.Montant, 1
FROM (
           SELECT '2BAC' AS CN, '2BAC-SM' AS Code, '2ème bac SM (Math + PC + SVT)' AS Libelle, 50000 AS Montant
           UNION ALL SELECT '1BAC', '1BAC-SE', '1ère bac SE (Math + PC + SVT)', 50000
       ) v
JOIN AnneeScolaire a ON a.EstActive = 1
JOIN Niveau n ON n.Code = v.CN
WHERE NOT EXISTS (SELECT 1 FROM Pack p WHERE p.AnneeScolaireId = a.AnneeScolaireId AND p.Code = v.Code);

INSERT INTO PackMatiere (PackId, MatiereId)
SELECT p.PackId, m.MatiereId
FROM (
           SELECT '2BAC-SM' AS CP, 'MATH' AS CM
           UNION ALL SELECT '2BAC-SM', 'PC'
           UNION ALL SELECT '2BAC-SM', 'SVT'
           UNION ALL SELECT '1BAC-SE', 'MATH'
           UNION ALL SELECT '1BAC-SE', 'PC'
           UNION ALL SELECT '1BAC-SE', 'SVT'
       ) v
JOIN AnneeScolaire a ON a.EstActive = 1
JOIN Pack    p ON p.Code = v.CP AND p.AnneeScolaireId = a.AnneeScolaireId
JOIN Matiere m ON m.Code = v.CM
WHERE NOT EXISTS (SELECT 1 FROM PackMatiere x WHERE x.PackId = p.PackId AND x.MatiereId = m.MatiereId);

/* --- 10.10 Compteur de reçus ----------------------------------------
   Pas de barème professeur ici : les montants par élève sont une
   décision de la direction, à saisir dans l'écran Paramètres.          */
INSERT INTO CompteurRecu (AnneeScolaireId, DernierNumero)
SELECT a.AnneeScolaireId, 0
FROM AnneeScolaire a
WHERE NOT EXISTS (SELECT 1 FROM CompteurRecu c WHERE c.AnneeScolaireId = a.AnneeScolaireId);
/* =====================================================================
   11. GARDE-FOUS ET JOURNAL AUTOMATIQUE
   ---------------------------------------------------------------------
   SQLite n'a pas de THROW : on utilise RAISE(ABORT, message), qui annule
   l'écriture et remonte le message à l'application.

   Garde-fous
     - un paiement, un reçu ou une ligne de répartition ne se supprime pas ;
     - le montant, l'élève, le type, le mois et le mode d'un paiement ne
       changent plus une fois saisis ;
     - le numéro et le montant d'un reçu ne changent plus ;
     - le montant du reçu doit être celui du paiement.

   Journal
     Chaque écriture sur l'argent, les présences et les inscriptions est
     recopiée dans Journal avec l'utilisateur de la table Session et
     l'horodatage. Avant/après sont enregistrés sous forme de texte
     'Colonne=valeur; Colonne=valeur' (SQLite n'a pas FOR JSON).
   ===================================================================== */

/* --- 11.1 Interdiction de supprimer ou de modifier l'argent --- */

DROP TRIGGER IF EXISTS trg_Paiement_InterditSuppression;
CREATE TRIGGER trg_Paiement_InterditSuppression BEFORE DELETE ON Paiement
BEGIN
    SELECT RAISE(ABORT, 'Un paiement ne se supprime jamais. Annulez-le (avoir) puis saisissez un nouveau paiement.');
END;

DROP TRIGGER IF EXISTS trg_Paiement_InterditModification;
CREATE TRIGGER trg_Paiement_InterditModification BEFORE UPDATE ON Paiement
WHEN NEW.Montant         IS NOT OLD.Montant
  OR NEW.EleveId         IS NOT OLD.EleveId
  OR NEW.AnneeScolaireId IS NOT OLD.AnneeScolaireId
  OR NEW.TypePaiement    IS NOT OLD.TypePaiement
  OR NEW.MoisConcerne    IS NOT OLD.MoisConcerne
  OR NEW.DatePaiement    IS NOT OLD.DatePaiement
  OR NEW.ModePaiement    IS NOT OLD.ModePaiement
  OR NEW.Reference       IS NOT OLD.Reference
BEGIN
    SELECT RAISE(ABORT, 'Le montant, l''élève, le type, le mois et le mode d''un paiement ne se modifient pas. Annulez le paiement et saisissez-le à nouveau.');
END;

DROP TRIGGER IF EXISTS trg_PaiementDetail_InterditSuppression;
CREATE TRIGGER trg_PaiementDetail_InterditSuppression BEFORE DELETE ON PaiementDetail
BEGIN
    SELECT RAISE(ABORT, 'La répartition d''un paiement ne se supprime pas. Annulez le paiement et saisissez-le à nouveau.');
END;

DROP TRIGGER IF EXISTS trg_PaiementDetail_InterditModification;
CREATE TRIGGER trg_PaiementDetail_InterditModification BEFORE UPDATE ON PaiementDetail
WHEN NEW.PaiementId      IS NOT OLD.PaiementId
  OR NEW.InscriptionId   IS NOT OLD.InscriptionId
  OR NEW.AnneeScolaireId IS NOT OLD.AnneeScolaireId
  OR NEW.MontantAffecte  IS NOT OLD.MontantAffecte
BEGIN
    SELECT RAISE(ABORT, 'La répartition d''un paiement ne se modifie pas. Annulez le paiement et saisissez-le à nouveau.');
END;

DROP TRIGGER IF EXISTS trg_Recu_InterditSuppression;
CREATE TRIGGER trg_Recu_InterditSuppression BEFORE DELETE ON Recu
BEGIN
    SELECT RAISE(ABORT, 'Un reçu ne se supprime jamais : son numéro ne doit pas être réutilisé. Émettez un avoir.');
END;

DROP TRIGGER IF EXISTS trg_Recu_InterditModification;
CREATE TRIGGER trg_Recu_InterditModification BEFORE UPDATE ON Recu
WHEN NEW.Numero          IS NOT OLD.Numero
  OR NEW.TypeRecu        IS NOT OLD.TypeRecu
  OR NEW.Montant         IS NOT OLD.Montant
  OR NEW.PaiementId      IS NOT OLD.PaiementId
  OR NEW.EleveId         IS NOT OLD.EleveId
  OR NEW.RecuAnnuleId    IS NOT OLD.RecuAnnuleId
  OR NEW.AnneeScolaireId IS NOT OLD.AnneeScolaireId
  OR NEW.DateRecu        IS NOT OLD.DateRecu
  OR NEW.ModePaiement    IS NOT OLD.ModePaiement
  OR NEW.PayeurNom       IS NOT OLD.PayeurNom
BEGIN
    SELECT RAISE(ABORT, 'Un reçu ne se modifie pas. Émettez un avoir, puis un nouveau reçu.');
END;

DROP TRIGGER IF EXISTS trg_Recu_MontantCoherent;
CREATE TRIGGER trg_Recu_MontantCoherent AFTER INSERT ON Recu
WHEN NEW.TypeRecu = 'Recu'
 AND NEW.Montant <> (SELECT Montant FROM Paiement WHERE PaiementId = NEW.PaiementId)
BEGIN
    SELECT RAISE(ABORT, 'Le montant du reçu doit être exactement le montant du paiement encaissé.');
END;

/* --- 11.2 Journal automatique --------------------------------- */


/* ---- Paiement ---- */

DROP TRIGGER IF EXISTS trg_Paiement_Journal_Insert;
CREATE TRIGGER trg_Paiement_Journal_Insert AFTER INSERT ON Paiement
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'Paiement', NEW.PaiementId, 'INSERT',
            'PaiementId=' || quote(NEW.PaiementId) || '; ' ||
                'AnneeScolaireId=' || quote(NEW.AnneeScolaireId) || '; ' ||
                'EleveId=' || quote(NEW.EleveId) || '; ' ||
                'TypePaiement=' || quote(NEW.TypePaiement) || '; ' ||
                'MoisConcerne=' || quote(NEW.MoisConcerne) || '; ' ||
                'DatePaiement=' || quote(NEW.DatePaiement) || '; ' ||
                'Montant=' || quote(NEW.Montant) || '; ' ||
                'ModePaiement=' || quote(NEW.ModePaiement) || '; ' ||
                'Reference=' || quote(NEW.Reference) || '; ' ||
                'PayeurNom=' || quote(NEW.PayeurNom) || '; ' ||
                'Observation=' || quote(NEW.Observation) || '; ' ||
                'Statut=' || quote(NEW.Statut) || '; ' ||
                'DateAnnulation=' || quote(NEW.DateAnnulation) || '; ' ||
                'AnnulePar=' || quote(NEW.AnnulePar) || '; ' ||
                'MotifAnnulation=' || quote(NEW.MotifAnnulation) || '; ' ||
                'CreeLe=' || quote(NEW.CreeLe) || '; ' ||
                'CreePar=' || quote(NEW.CreePar));
END;

DROP TRIGGER IF EXISTS trg_Paiement_Journal_Update;
CREATE TRIGGER trg_Paiement_Journal_Update AFTER UPDATE ON Paiement
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'Paiement', NEW.PaiementId, 'UPDATE',
            'PaiementId=' || quote(OLD.PaiementId) || '; ' ||
                'AnneeScolaireId=' || quote(OLD.AnneeScolaireId) || '; ' ||
                'EleveId=' || quote(OLD.EleveId) || '; ' ||
                'TypePaiement=' || quote(OLD.TypePaiement) || '; ' ||
                'MoisConcerne=' || quote(OLD.MoisConcerne) || '; ' ||
                'DatePaiement=' || quote(OLD.DatePaiement) || '; ' ||
                'Montant=' || quote(OLD.Montant) || '; ' ||
                'ModePaiement=' || quote(OLD.ModePaiement) || '; ' ||
                'Reference=' || quote(OLD.Reference) || '; ' ||
                'PayeurNom=' || quote(OLD.PayeurNom) || '; ' ||
                'Observation=' || quote(OLD.Observation) || '; ' ||
                'Statut=' || quote(OLD.Statut) || '; ' ||
                'DateAnnulation=' || quote(OLD.DateAnnulation) || '; ' ||
                'AnnulePar=' || quote(OLD.AnnulePar) || '; ' ||
                'MotifAnnulation=' || quote(OLD.MotifAnnulation) || '; ' ||
                'CreeLe=' || quote(OLD.CreeLe) || '; ' ||
                'CreePar=' || quote(OLD.CreePar),
            'PaiementId=' || quote(NEW.PaiementId) || '; ' ||
                'AnneeScolaireId=' || quote(NEW.AnneeScolaireId) || '; ' ||
                'EleveId=' || quote(NEW.EleveId) || '; ' ||
                'TypePaiement=' || quote(NEW.TypePaiement) || '; ' ||
                'MoisConcerne=' || quote(NEW.MoisConcerne) || '; ' ||
                'DatePaiement=' || quote(NEW.DatePaiement) || '; ' ||
                'Montant=' || quote(NEW.Montant) || '; ' ||
                'ModePaiement=' || quote(NEW.ModePaiement) || '; ' ||
                'Reference=' || quote(NEW.Reference) || '; ' ||
                'PayeurNom=' || quote(NEW.PayeurNom) || '; ' ||
                'Observation=' || quote(NEW.Observation) || '; ' ||
                'Statut=' || quote(NEW.Statut) || '; ' ||
                'DateAnnulation=' || quote(NEW.DateAnnulation) || '; ' ||
                'AnnulePar=' || quote(NEW.AnnulePar) || '; ' ||
                'MotifAnnulation=' || quote(NEW.MotifAnnulation) || '; ' ||
                'CreeLe=' || quote(NEW.CreeLe) || '; ' ||
                'CreePar=' || quote(NEW.CreePar));
END;

DROP TRIGGER IF EXISTS trg_Paiement_Journal_Delete;
CREATE TRIGGER trg_Paiement_Journal_Delete AFTER DELETE ON Paiement
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'Paiement', OLD.PaiementId, 'DELETE',
            'PaiementId=' || quote(OLD.PaiementId) || '; ' ||
                'AnneeScolaireId=' || quote(OLD.AnneeScolaireId) || '; ' ||
                'EleveId=' || quote(OLD.EleveId) || '; ' ||
                'TypePaiement=' || quote(OLD.TypePaiement) || '; ' ||
                'MoisConcerne=' || quote(OLD.MoisConcerne) || '; ' ||
                'DatePaiement=' || quote(OLD.DatePaiement) || '; ' ||
                'Montant=' || quote(OLD.Montant) || '; ' ||
                'ModePaiement=' || quote(OLD.ModePaiement) || '; ' ||
                'Reference=' || quote(OLD.Reference) || '; ' ||
                'PayeurNom=' || quote(OLD.PayeurNom) || '; ' ||
                'Observation=' || quote(OLD.Observation) || '; ' ||
                'Statut=' || quote(OLD.Statut) || '; ' ||
                'DateAnnulation=' || quote(OLD.DateAnnulation) || '; ' ||
                'AnnulePar=' || quote(OLD.AnnulePar) || '; ' ||
                'MotifAnnulation=' || quote(OLD.MotifAnnulation) || '; ' ||
                'CreeLe=' || quote(OLD.CreeLe) || '; ' ||
                'CreePar=' || quote(OLD.CreePar));
END;

/* ---- PaiementDetail ---- */

DROP TRIGGER IF EXISTS trg_PaiementDetail_Journal_Insert;
CREATE TRIGGER trg_PaiementDetail_Journal_Insert AFTER INSERT ON PaiementDetail
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'PaiementDetail', NEW.PaiementDetailId, 'INSERT',
            'PaiementDetailId=' || quote(NEW.PaiementDetailId) || '; ' ||
                'PaiementId=' || quote(NEW.PaiementId) || '; ' ||
                'InscriptionId=' || quote(NEW.InscriptionId) || '; ' ||
                'AnneeScolaireId=' || quote(NEW.AnneeScolaireId) || '; ' ||
                'MontantAffecte=' || quote(NEW.MontantAffecte));
END;

DROP TRIGGER IF EXISTS trg_PaiementDetail_Journal_Update;
CREATE TRIGGER trg_PaiementDetail_Journal_Update AFTER UPDATE ON PaiementDetail
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'PaiementDetail', NEW.PaiementDetailId, 'UPDATE',
            'PaiementDetailId=' || quote(OLD.PaiementDetailId) || '; ' ||
                'PaiementId=' || quote(OLD.PaiementId) || '; ' ||
                'InscriptionId=' || quote(OLD.InscriptionId) || '; ' ||
                'AnneeScolaireId=' || quote(OLD.AnneeScolaireId) || '; ' ||
                'MontantAffecte=' || quote(OLD.MontantAffecte),
            'PaiementDetailId=' || quote(NEW.PaiementDetailId) || '; ' ||
                'PaiementId=' || quote(NEW.PaiementId) || '; ' ||
                'InscriptionId=' || quote(NEW.InscriptionId) || '; ' ||
                'AnneeScolaireId=' || quote(NEW.AnneeScolaireId) || '; ' ||
                'MontantAffecte=' || quote(NEW.MontantAffecte));
END;

DROP TRIGGER IF EXISTS trg_PaiementDetail_Journal_Delete;
CREATE TRIGGER trg_PaiementDetail_Journal_Delete AFTER DELETE ON PaiementDetail
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'PaiementDetail', OLD.PaiementDetailId, 'DELETE',
            'PaiementDetailId=' || quote(OLD.PaiementDetailId) || '; ' ||
                'PaiementId=' || quote(OLD.PaiementId) || '; ' ||
                'InscriptionId=' || quote(OLD.InscriptionId) || '; ' ||
                'AnneeScolaireId=' || quote(OLD.AnneeScolaireId) || '; ' ||
                'MontantAffecte=' || quote(OLD.MontantAffecte));
END;

/* ---- Recu ---- */

DROP TRIGGER IF EXISTS trg_Recu_Journal_Insert;
CREATE TRIGGER trg_Recu_Journal_Insert AFTER INSERT ON Recu
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'Recu', NEW.RecuId, 'INSERT',
            'RecuId=' || quote(NEW.RecuId) || '; ' ||
                'AnneeScolaireId=' || quote(NEW.AnneeScolaireId) || '; ' ||
                'Numero=' || quote(NEW.Numero) || '; ' ||
                'TypeRecu=' || quote(NEW.TypeRecu) || '; ' ||
                'DateRecu=' || quote(NEW.DateRecu) || '; ' ||
                'PaiementId=' || quote(NEW.PaiementId) || '; ' ||
                'EleveId=' || quote(NEW.EleveId) || '; ' ||
                'Montant=' || quote(NEW.Montant) || '; ' ||
                'ModePaiement=' || quote(NEW.ModePaiement) || '; ' ||
                'PayeurNom=' || quote(NEW.PayeurNom) || '; ' ||
                'RecuAnnuleId=' || quote(NEW.RecuAnnuleId) || '; ' ||
                'Statut=' || quote(NEW.Statut) || '; ' ||
                'ImprimeLe=' || quote(NEW.ImprimeLe) || '; ' ||
                'CreeLe=' || quote(NEW.CreeLe) || '; ' ||
                'CreePar=' || quote(NEW.CreePar));
END;

DROP TRIGGER IF EXISTS trg_Recu_Journal_Update;
CREATE TRIGGER trg_Recu_Journal_Update AFTER UPDATE ON Recu
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'Recu', NEW.RecuId, 'UPDATE',
            'RecuId=' || quote(OLD.RecuId) || '; ' ||
                'AnneeScolaireId=' || quote(OLD.AnneeScolaireId) || '; ' ||
                'Numero=' || quote(OLD.Numero) || '; ' ||
                'TypeRecu=' || quote(OLD.TypeRecu) || '; ' ||
                'DateRecu=' || quote(OLD.DateRecu) || '; ' ||
                'PaiementId=' || quote(OLD.PaiementId) || '; ' ||
                'EleveId=' || quote(OLD.EleveId) || '; ' ||
                'Montant=' || quote(OLD.Montant) || '; ' ||
                'ModePaiement=' || quote(OLD.ModePaiement) || '; ' ||
                'PayeurNom=' || quote(OLD.PayeurNom) || '; ' ||
                'RecuAnnuleId=' || quote(OLD.RecuAnnuleId) || '; ' ||
                'Statut=' || quote(OLD.Statut) || '; ' ||
                'ImprimeLe=' || quote(OLD.ImprimeLe) || '; ' ||
                'CreeLe=' || quote(OLD.CreeLe) || '; ' ||
                'CreePar=' || quote(OLD.CreePar),
            'RecuId=' || quote(NEW.RecuId) || '; ' ||
                'AnneeScolaireId=' || quote(NEW.AnneeScolaireId) || '; ' ||
                'Numero=' || quote(NEW.Numero) || '; ' ||
                'TypeRecu=' || quote(NEW.TypeRecu) || '; ' ||
                'DateRecu=' || quote(NEW.DateRecu) || '; ' ||
                'PaiementId=' || quote(NEW.PaiementId) || '; ' ||
                'EleveId=' || quote(NEW.EleveId) || '; ' ||
                'Montant=' || quote(NEW.Montant) || '; ' ||
                'ModePaiement=' || quote(NEW.ModePaiement) || '; ' ||
                'PayeurNom=' || quote(NEW.PayeurNom) || '; ' ||
                'RecuAnnuleId=' || quote(NEW.RecuAnnuleId) || '; ' ||
                'Statut=' || quote(NEW.Statut) || '; ' ||
                'ImprimeLe=' || quote(NEW.ImprimeLe) || '; ' ||
                'CreeLe=' || quote(NEW.CreeLe) || '; ' ||
                'CreePar=' || quote(NEW.CreePar));
END;

DROP TRIGGER IF EXISTS trg_Recu_Journal_Delete;
CREATE TRIGGER trg_Recu_Journal_Delete AFTER DELETE ON Recu
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'Recu', OLD.RecuId, 'DELETE',
            'RecuId=' || quote(OLD.RecuId) || '; ' ||
                'AnneeScolaireId=' || quote(OLD.AnneeScolaireId) || '; ' ||
                'Numero=' || quote(OLD.Numero) || '; ' ||
                'TypeRecu=' || quote(OLD.TypeRecu) || '; ' ||
                'DateRecu=' || quote(OLD.DateRecu) || '; ' ||
                'PaiementId=' || quote(OLD.PaiementId) || '; ' ||
                'EleveId=' || quote(OLD.EleveId) || '; ' ||
                'Montant=' || quote(OLD.Montant) || '; ' ||
                'ModePaiement=' || quote(OLD.ModePaiement) || '; ' ||
                'PayeurNom=' || quote(OLD.PayeurNom) || '; ' ||
                'RecuAnnuleId=' || quote(OLD.RecuAnnuleId) || '; ' ||
                'Statut=' || quote(OLD.Statut) || '; ' ||
                'ImprimeLe=' || quote(OLD.ImprimeLe) || '; ' ||
                'CreeLe=' || quote(OLD.CreeLe) || '; ' ||
                'CreePar=' || quote(OLD.CreePar));
END;

/* ---- Presence ---- */

DROP TRIGGER IF EXISTS trg_Presence_Journal_Insert;
CREATE TRIGGER trg_Presence_Journal_Insert AFTER INSERT ON Presence
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'Presence', NEW.PresenceId, 'INSERT',
            'PresenceId=' || quote(NEW.PresenceId) || '; ' ||
                'SeanceId=' || quote(NEW.SeanceId) || '; ' ||
                'EleveId=' || quote(NEW.EleveId) || '; ' ||
                'Etat=' || quote(NEW.Etat) || '; ' ||
                'HeureArrivee=' || quote(NEW.HeureArrivee) || '; ' ||
                'Motif=' || quote(NEW.Motif) || '; ' ||
                'DateSaisie=' || quote(NEW.DateSaisie) || '; ' ||
                'SaisiPar=' || quote(NEW.SaisiPar));
END;

DROP TRIGGER IF EXISTS trg_Presence_Journal_Update;
CREATE TRIGGER trg_Presence_Journal_Update AFTER UPDATE ON Presence
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'Presence', NEW.PresenceId, 'UPDATE',
            'PresenceId=' || quote(OLD.PresenceId) || '; ' ||
                'SeanceId=' || quote(OLD.SeanceId) || '; ' ||
                'EleveId=' || quote(OLD.EleveId) || '; ' ||
                'Etat=' || quote(OLD.Etat) || '; ' ||
                'HeureArrivee=' || quote(OLD.HeureArrivee) || '; ' ||
                'Motif=' || quote(OLD.Motif) || '; ' ||
                'DateSaisie=' || quote(OLD.DateSaisie) || '; ' ||
                'SaisiPar=' || quote(OLD.SaisiPar),
            'PresenceId=' || quote(NEW.PresenceId) || '; ' ||
                'SeanceId=' || quote(NEW.SeanceId) || '; ' ||
                'EleveId=' || quote(NEW.EleveId) || '; ' ||
                'Etat=' || quote(NEW.Etat) || '; ' ||
                'HeureArrivee=' || quote(NEW.HeureArrivee) || '; ' ||
                'Motif=' || quote(NEW.Motif) || '; ' ||
                'DateSaisie=' || quote(NEW.DateSaisie) || '; ' ||
                'SaisiPar=' || quote(NEW.SaisiPar));
END;

DROP TRIGGER IF EXISTS trg_Presence_Journal_Delete;
CREATE TRIGGER trg_Presence_Journal_Delete AFTER DELETE ON Presence
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'Presence', OLD.PresenceId, 'DELETE',
            'PresenceId=' || quote(OLD.PresenceId) || '; ' ||
                'SeanceId=' || quote(OLD.SeanceId) || '; ' ||
                'EleveId=' || quote(OLD.EleveId) || '; ' ||
                'Etat=' || quote(OLD.Etat) || '; ' ||
                'HeureArrivee=' || quote(OLD.HeureArrivee) || '; ' ||
                'Motif=' || quote(OLD.Motif) || '; ' ||
                'DateSaisie=' || quote(OLD.DateSaisie) || '; ' ||
                'SaisiPar=' || quote(OLD.SaisiPar));
END;

/* ---- Inscription ---- */

DROP TRIGGER IF EXISTS trg_Inscription_Journal_Insert;
CREATE TRIGGER trg_Inscription_Journal_Insert AFTER INSERT ON Inscription
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'Inscription', NEW.InscriptionId, 'INSERT',
            'InscriptionId=' || quote(NEW.InscriptionId) || '; ' ||
                'AnneeScolaireId=' || quote(NEW.AnneeScolaireId) || '; ' ||
                'EleveId=' || quote(NEW.EleveId) || '; ' ||
                'GroupeId=' || quote(NEW.GroupeId) || '; ' ||
                'DateInscription=' || quote(NEW.DateInscription) || '; ' ||
                'DateDebut=' || quote(NEW.DateDebut) || '; ' ||
                'DateFin=' || quote(NEW.DateFin) || '; ' ||
                'FraisInscription=' || quote(NEW.FraisInscription) || '; ' ||
                'Statut=' || quote(NEW.Statut) || '; ' ||
                'MotifArret=' || quote(NEW.MotifArret) || '; ' ||
                'Notes=' || quote(NEW.Notes) || '; ' ||
                'CreeLe=' || quote(NEW.CreeLe) || '; ' ||
                'CreePar=' || quote(NEW.CreePar));
END;

DROP TRIGGER IF EXISTS trg_Inscription_Journal_Update;
CREATE TRIGGER trg_Inscription_Journal_Update AFTER UPDATE ON Inscription
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'Inscription', NEW.InscriptionId, 'UPDATE',
            'InscriptionId=' || quote(OLD.InscriptionId) || '; ' ||
                'AnneeScolaireId=' || quote(OLD.AnneeScolaireId) || '; ' ||
                'EleveId=' || quote(OLD.EleveId) || '; ' ||
                'GroupeId=' || quote(OLD.GroupeId) || '; ' ||
                'DateInscription=' || quote(OLD.DateInscription) || '; ' ||
                'DateDebut=' || quote(OLD.DateDebut) || '; ' ||
                'DateFin=' || quote(OLD.DateFin) || '; ' ||
                'FraisInscription=' || quote(OLD.FraisInscription) || '; ' ||
                'Statut=' || quote(OLD.Statut) || '; ' ||
                'MotifArret=' || quote(OLD.MotifArret) || '; ' ||
                'Notes=' || quote(OLD.Notes) || '; ' ||
                'CreeLe=' || quote(OLD.CreeLe) || '; ' ||
                'CreePar=' || quote(OLD.CreePar),
            'InscriptionId=' || quote(NEW.InscriptionId) || '; ' ||
                'AnneeScolaireId=' || quote(NEW.AnneeScolaireId) || '; ' ||
                'EleveId=' || quote(NEW.EleveId) || '; ' ||
                'GroupeId=' || quote(NEW.GroupeId) || '; ' ||
                'DateInscription=' || quote(NEW.DateInscription) || '; ' ||
                'DateDebut=' || quote(NEW.DateDebut) || '; ' ||
                'DateFin=' || quote(NEW.DateFin) || '; ' ||
                'FraisInscription=' || quote(NEW.FraisInscription) || '; ' ||
                'Statut=' || quote(NEW.Statut) || '; ' ||
                'MotifArret=' || quote(NEW.MotifArret) || '; ' ||
                'Notes=' || quote(NEW.Notes) || '; ' ||
                'CreeLe=' || quote(NEW.CreeLe) || '; ' ||
                'CreePar=' || quote(NEW.CreePar));
END;

DROP TRIGGER IF EXISTS trg_Inscription_Journal_Delete;
CREATE TRIGGER trg_Inscription_Journal_Delete AFTER DELETE ON Inscription
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'Inscription', OLD.InscriptionId, 'DELETE',
            'InscriptionId=' || quote(OLD.InscriptionId) || '; ' ||
                'AnneeScolaireId=' || quote(OLD.AnneeScolaireId) || '; ' ||
                'EleveId=' || quote(OLD.EleveId) || '; ' ||
                'GroupeId=' || quote(OLD.GroupeId) || '; ' ||
                'DateInscription=' || quote(OLD.DateInscription) || '; ' ||
                'DateDebut=' || quote(OLD.DateDebut) || '; ' ||
                'DateFin=' || quote(OLD.DateFin) || '; ' ||
                'FraisInscription=' || quote(OLD.FraisInscription) || '; ' ||
                'Statut=' || quote(OLD.Statut) || '; ' ||
                'MotifArret=' || quote(OLD.MotifArret) || '; ' ||
                'Notes=' || quote(OLD.Notes) || '; ' ||
                'CreeLe=' || quote(OLD.CreeLe) || '; ' ||
                'CreePar=' || quote(OLD.CreePar));
END;

/* ---- FichePaie ---- */

DROP TRIGGER IF EXISTS trg_FichePaie_Journal_Insert;
CREATE TRIGGER trg_FichePaie_Journal_Insert AFTER INSERT ON FichePaie
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'FichePaie', NEW.FichePaieId, 'INSERT',
            'FichePaieId=' || quote(NEW.FichePaieId) || '; ' ||
                'AnneeScolaireId=' || quote(NEW.AnneeScolaireId) || '; ' ||
                'ProfesseurId=' || quote(NEW.ProfesseurId) || '; ' ||
                'Mois=' || quote(NEW.Mois) || '; ' ||
                'NbElevesTotal=' || quote(NEW.NbElevesTotal) || '; ' ||
                'MontantTotal=' || quote(NEW.MontantTotal) || '; ' ||
                'Statut=' || quote(NEW.Statut) || '; ' ||
                'DatePaiement=' || quote(NEW.DatePaiement) || '; ' ||
                'ModePaiement=' || quote(NEW.ModePaiement) || '; ' ||
                'Reference=' || quote(NEW.Reference) || '; ' ||
                'Observation=' || quote(NEW.Observation) || '; ' ||
                'CreeLe=' || quote(NEW.CreeLe) || '; ' ||
                'CreePar=' || quote(NEW.CreePar) || '; ' ||
                'ValideeLe=' || quote(NEW.ValideeLe) || '; ' ||
                'ValideePar=' || quote(NEW.ValideePar));
END;

DROP TRIGGER IF EXISTS trg_FichePaie_Journal_Update;
CREATE TRIGGER trg_FichePaie_Journal_Update AFTER UPDATE ON FichePaie
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'FichePaie', NEW.FichePaieId, 'UPDATE',
            'FichePaieId=' || quote(OLD.FichePaieId) || '; ' ||
                'AnneeScolaireId=' || quote(OLD.AnneeScolaireId) || '; ' ||
                'ProfesseurId=' || quote(OLD.ProfesseurId) || '; ' ||
                'Mois=' || quote(OLD.Mois) || '; ' ||
                'NbElevesTotal=' || quote(OLD.NbElevesTotal) || '; ' ||
                'MontantTotal=' || quote(OLD.MontantTotal) || '; ' ||
                'Statut=' || quote(OLD.Statut) || '; ' ||
                'DatePaiement=' || quote(OLD.DatePaiement) || '; ' ||
                'ModePaiement=' || quote(OLD.ModePaiement) || '; ' ||
                'Reference=' || quote(OLD.Reference) || '; ' ||
                'Observation=' || quote(OLD.Observation) || '; ' ||
                'CreeLe=' || quote(OLD.CreeLe) || '; ' ||
                'CreePar=' || quote(OLD.CreePar) || '; ' ||
                'ValideeLe=' || quote(OLD.ValideeLe) || '; ' ||
                'ValideePar=' || quote(OLD.ValideePar),
            'FichePaieId=' || quote(NEW.FichePaieId) || '; ' ||
                'AnneeScolaireId=' || quote(NEW.AnneeScolaireId) || '; ' ||
                'ProfesseurId=' || quote(NEW.ProfesseurId) || '; ' ||
                'Mois=' || quote(NEW.Mois) || '; ' ||
                'NbElevesTotal=' || quote(NEW.NbElevesTotal) || '; ' ||
                'MontantTotal=' || quote(NEW.MontantTotal) || '; ' ||
                'Statut=' || quote(NEW.Statut) || '; ' ||
                'DatePaiement=' || quote(NEW.DatePaiement) || '; ' ||
                'ModePaiement=' || quote(NEW.ModePaiement) || '; ' ||
                'Reference=' || quote(NEW.Reference) || '; ' ||
                'Observation=' || quote(NEW.Observation) || '; ' ||
                'CreeLe=' || quote(NEW.CreeLe) || '; ' ||
                'CreePar=' || quote(NEW.CreePar) || '; ' ||
                'ValideeLe=' || quote(NEW.ValideeLe) || '; ' ||
                'ValideePar=' || quote(NEW.ValideePar));
END;

DROP TRIGGER IF EXISTS trg_FichePaie_Journal_Delete;
CREATE TRIGGER trg_FichePaie_Journal_Delete AFTER DELETE ON FichePaie
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'FichePaie', OLD.FichePaieId, 'DELETE',
            'FichePaieId=' || quote(OLD.FichePaieId) || '; ' ||
                'AnneeScolaireId=' || quote(OLD.AnneeScolaireId) || '; ' ||
                'ProfesseurId=' || quote(OLD.ProfesseurId) || '; ' ||
                'Mois=' || quote(OLD.Mois) || '; ' ||
                'NbElevesTotal=' || quote(OLD.NbElevesTotal) || '; ' ||
                'MontantTotal=' || quote(OLD.MontantTotal) || '; ' ||
                'Statut=' || quote(OLD.Statut) || '; ' ||
                'DatePaiement=' || quote(OLD.DatePaiement) || '; ' ||
                'ModePaiement=' || quote(OLD.ModePaiement) || '; ' ||
                'Reference=' || quote(OLD.Reference) || '; ' ||
                'Observation=' || quote(OLD.Observation) || '; ' ||
                'CreeLe=' || quote(OLD.CreeLe) || '; ' ||
                'CreePar=' || quote(OLD.CreePar) || '; ' ||
                'ValideeLe=' || quote(OLD.ValideeLe) || '; ' ||
                'ValideePar=' || quote(OLD.ValideePar));
END;

/* ---- FichePaieLigne ---- */

DROP TRIGGER IF EXISTS trg_FichePaieLigne_Journal_Insert;
CREATE TRIGGER trg_FichePaieLigne_Journal_Insert AFTER INSERT ON FichePaieLigne
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'FichePaieLigne', NEW.FichePaieLigneId, 'INSERT',
            'FichePaieLigneId=' || quote(NEW.FichePaieLigneId) || '; ' ||
                'FichePaieId=' || quote(NEW.FichePaieId) || '; ' ||
                'GroupeId=' || quote(NEW.GroupeId) || '; ' ||
                'NiveauId=' || quote(NEW.NiveauId) || '; ' ||
                'MatiereId=' || quote(NEW.MatiereId) || '; ' ||
                'NombreEleves=' || quote(NEW.NombreEleves) || '; ' ||
                'MontantParEleve=' || quote(NEW.MontantParEleve) || '; ' ||
                'Montant=' || quote(NEW.Montant));
END;

DROP TRIGGER IF EXISTS trg_FichePaieLigne_Journal_Update;
CREATE TRIGGER trg_FichePaieLigne_Journal_Update AFTER UPDATE ON FichePaieLigne
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'FichePaieLigne', NEW.FichePaieLigneId, 'UPDATE',
            'FichePaieLigneId=' || quote(OLD.FichePaieLigneId) || '; ' ||
                'FichePaieId=' || quote(OLD.FichePaieId) || '; ' ||
                'GroupeId=' || quote(OLD.GroupeId) || '; ' ||
                'NiveauId=' || quote(OLD.NiveauId) || '; ' ||
                'MatiereId=' || quote(OLD.MatiereId) || '; ' ||
                'NombreEleves=' || quote(OLD.NombreEleves) || '; ' ||
                'MontantParEleve=' || quote(OLD.MontantParEleve) || '; ' ||
                'Montant=' || quote(OLD.Montant),
            'FichePaieLigneId=' || quote(NEW.FichePaieLigneId) || '; ' ||
                'FichePaieId=' || quote(NEW.FichePaieId) || '; ' ||
                'GroupeId=' || quote(NEW.GroupeId) || '; ' ||
                'NiveauId=' || quote(NEW.NiveauId) || '; ' ||
                'MatiereId=' || quote(NEW.MatiereId) || '; ' ||
                'NombreEleves=' || quote(NEW.NombreEleves) || '; ' ||
                'MontantParEleve=' || quote(NEW.MontantParEleve) || '; ' ||
                'Montant=' || quote(NEW.Montant));
END;

DROP TRIGGER IF EXISTS trg_FichePaieLigne_Journal_Delete;
CREATE TRIGGER trg_FichePaieLigne_Journal_Delete AFTER DELETE ON FichePaieLigne
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'FichePaieLigne', OLD.FichePaieLigneId, 'DELETE',
            'FichePaieLigneId=' || quote(OLD.FichePaieLigneId) || '; ' ||
                'FichePaieId=' || quote(OLD.FichePaieId) || '; ' ||
                'GroupeId=' || quote(OLD.GroupeId) || '; ' ||
                'NiveauId=' || quote(OLD.NiveauId) || '; ' ||
                'MatiereId=' || quote(OLD.MatiereId) || '; ' ||
                'NombreEleves=' || quote(OLD.NombreEleves) || '; ' ||
                'MontantParEleve=' || quote(OLD.MontantParEleve) || '; ' ||
                'Montant=' || quote(OLD.Montant));
END;

/* ---- Tarif ---- */

DROP TRIGGER IF EXISTS trg_Tarif_Journal_Insert;
CREATE TRIGGER trg_Tarif_Journal_Insert AFTER INSERT ON Tarif
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'Tarif', NEW.TarifId, 'INSERT',
            'TarifId=' || quote(NEW.TarifId) || '; ' ||
                'AnneeScolaireId=' || quote(NEW.AnneeScolaireId) || '; ' ||
                'NiveauId=' || quote(NEW.NiveauId) || '; ' ||
                'MatiereId=' || quote(NEW.MatiereId) || '; ' ||
                'MontantMensuel=' || quote(NEW.MontantMensuel) || '; ' ||
                'DateDebut=' || quote(NEW.DateDebut) || '; ' ||
                'Actif=' || quote(NEW.Actif));
END;

DROP TRIGGER IF EXISTS trg_Tarif_Journal_Update;
CREATE TRIGGER trg_Tarif_Journal_Update AFTER UPDATE ON Tarif
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'Tarif', NEW.TarifId, 'UPDATE',
            'TarifId=' || quote(OLD.TarifId) || '; ' ||
                'AnneeScolaireId=' || quote(OLD.AnneeScolaireId) || '; ' ||
                'NiveauId=' || quote(OLD.NiveauId) || '; ' ||
                'MatiereId=' || quote(OLD.MatiereId) || '; ' ||
                'MontantMensuel=' || quote(OLD.MontantMensuel) || '; ' ||
                'DateDebut=' || quote(OLD.DateDebut) || '; ' ||
                'Actif=' || quote(OLD.Actif),
            'TarifId=' || quote(NEW.TarifId) || '; ' ||
                'AnneeScolaireId=' || quote(NEW.AnneeScolaireId) || '; ' ||
                'NiveauId=' || quote(NEW.NiveauId) || '; ' ||
                'MatiereId=' || quote(NEW.MatiereId) || '; ' ||
                'MontantMensuel=' || quote(NEW.MontantMensuel) || '; ' ||
                'DateDebut=' || quote(NEW.DateDebut) || '; ' ||
                'Actif=' || quote(NEW.Actif));
END;

DROP TRIGGER IF EXISTS trg_Tarif_Journal_Delete;
CREATE TRIGGER trg_Tarif_Journal_Delete AFTER DELETE ON Tarif
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'Tarif', OLD.TarifId, 'DELETE',
            'TarifId=' || quote(OLD.TarifId) || '; ' ||
                'AnneeScolaireId=' || quote(OLD.AnneeScolaireId) || '; ' ||
                'NiveauId=' || quote(OLD.NiveauId) || '; ' ||
                'MatiereId=' || quote(OLD.MatiereId) || '; ' ||
                'MontantMensuel=' || quote(OLD.MontantMensuel) || '; ' ||
                'DateDebut=' || quote(OLD.DateDebut) || '; ' ||
                'Actif=' || quote(OLD.Actif));
END;

/* ---- BaremeProfesseur ---- */

DROP TRIGGER IF EXISTS trg_BaremeProfesseur_Journal_Insert;
CREATE TRIGGER trg_BaremeProfesseur_Journal_Insert AFTER INSERT ON BaremeProfesseur
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'BaremeProfesseur', NEW.BaremeProfesseurId, 'INSERT',
            'BaremeProfesseurId=' || quote(NEW.BaremeProfesseurId) || '; ' ||
                'AnneeScolaireId=' || quote(NEW.AnneeScolaireId) || '; ' ||
                'NiveauId=' || quote(NEW.NiveauId) || '; ' ||
                'MatiereId=' || quote(NEW.MatiereId) || '; ' ||
                'MontantParEleve=' || quote(NEW.MontantParEleve) || '; ' ||
                'DateDebut=' || quote(NEW.DateDebut) || '; ' ||
                'Actif=' || quote(NEW.Actif));
END;

DROP TRIGGER IF EXISTS trg_BaremeProfesseur_Journal_Update;
CREATE TRIGGER trg_BaremeProfesseur_Journal_Update AFTER UPDATE ON BaremeProfesseur
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'BaremeProfesseur', NEW.BaremeProfesseurId, 'UPDATE',
            'BaremeProfesseurId=' || quote(OLD.BaremeProfesseurId) || '; ' ||
                'AnneeScolaireId=' || quote(OLD.AnneeScolaireId) || '; ' ||
                'NiveauId=' || quote(OLD.NiveauId) || '; ' ||
                'MatiereId=' || quote(OLD.MatiereId) || '; ' ||
                'MontantParEleve=' || quote(OLD.MontantParEleve) || '; ' ||
                'DateDebut=' || quote(OLD.DateDebut) || '; ' ||
                'Actif=' || quote(OLD.Actif),
            'BaremeProfesseurId=' || quote(NEW.BaremeProfesseurId) || '; ' ||
                'AnneeScolaireId=' || quote(NEW.AnneeScolaireId) || '; ' ||
                'NiveauId=' || quote(NEW.NiveauId) || '; ' ||
                'MatiereId=' || quote(NEW.MatiereId) || '; ' ||
                'MontantParEleve=' || quote(NEW.MontantParEleve) || '; ' ||
                'DateDebut=' || quote(NEW.DateDebut) || '; ' ||
                'Actif=' || quote(NEW.Actif));
END;

DROP TRIGGER IF EXISTS trg_BaremeProfesseur_Journal_Delete;
CREATE TRIGGER trg_BaremeProfesseur_Journal_Delete AFTER DELETE ON BaremeProfesseur
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'BaremeProfesseur', OLD.BaremeProfesseurId, 'DELETE',
            'BaremeProfesseurId=' || quote(OLD.BaremeProfesseurId) || '; ' ||
                'AnneeScolaireId=' || quote(OLD.AnneeScolaireId) || '; ' ||
                'NiveauId=' || quote(OLD.NiveauId) || '; ' ||
                'MatiereId=' || quote(OLD.MatiereId) || '; ' ||
                'MontantParEleve=' || quote(OLD.MontantParEleve) || '; ' ||
                'DateDebut=' || quote(OLD.DateDebut) || '; ' ||
                'Actif=' || quote(OLD.Actif));
END;

/* ---- PackEleve ---- */

DROP TRIGGER IF EXISTS trg_PackEleve_Journal_Insert;
CREATE TRIGGER trg_PackEleve_Journal_Insert AFTER INSERT ON PackEleve
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'PackEleve', NEW.PackEleveId, 'INSERT',
            'PackEleveId=' || quote(NEW.PackEleveId) || '; ' ||
                'AnneeScolaireId=' || quote(NEW.AnneeScolaireId) || '; ' ||
                'EleveId=' || quote(NEW.EleveId) || '; ' ||
                'PackId=' || quote(NEW.PackId) || '; ' ||
                'DateDebut=' || quote(NEW.DateDebut) || '; ' ||
                'DateFin=' || quote(NEW.DateFin) || '; ' ||
                'Actif=' || quote(NEW.Actif) || '; ' ||
                'Notes=' || quote(NEW.Notes) || '; ' ||
                'CreeLe=' || quote(NEW.CreeLe) || '; ' ||
                'CreePar=' || quote(NEW.CreePar));
END;

DROP TRIGGER IF EXISTS trg_PackEleve_Journal_Update;
CREATE TRIGGER trg_PackEleve_Journal_Update AFTER UPDATE ON PackEleve
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant, ValeurApres)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'PackEleve', NEW.PackEleveId, 'UPDATE',
            'PackEleveId=' || quote(OLD.PackEleveId) || '; ' ||
                'AnneeScolaireId=' || quote(OLD.AnneeScolaireId) || '; ' ||
                'EleveId=' || quote(OLD.EleveId) || '; ' ||
                'PackId=' || quote(OLD.PackId) || '; ' ||
                'DateDebut=' || quote(OLD.DateDebut) || '; ' ||
                'DateFin=' || quote(OLD.DateFin) || '; ' ||
                'Actif=' || quote(OLD.Actif) || '; ' ||
                'Notes=' || quote(OLD.Notes) || '; ' ||
                'CreeLe=' || quote(OLD.CreeLe) || '; ' ||
                'CreePar=' || quote(OLD.CreePar),
            'PackEleveId=' || quote(NEW.PackEleveId) || '; ' ||
                'AnneeScolaireId=' || quote(NEW.AnneeScolaireId) || '; ' ||
                'EleveId=' || quote(NEW.EleveId) || '; ' ||
                'PackId=' || quote(NEW.PackId) || '; ' ||
                'DateDebut=' || quote(NEW.DateDebut) || '; ' ||
                'DateFin=' || quote(NEW.DateFin) || '; ' ||
                'Actif=' || quote(NEW.Actif) || '; ' ||
                'Notes=' || quote(NEW.Notes) || '; ' ||
                'CreeLe=' || quote(NEW.CreeLe) || '; ' ||
                'CreePar=' || quote(NEW.CreePar));
END;

DROP TRIGGER IF EXISTS trg_PackEleve_Journal_Delete;
CREATE TRIGGER trg_PackEleve_Journal_Delete AFTER DELETE ON PackEleve
BEGIN
    INSERT INTO Journal (Utilisateur, TableName, Cle, Action, ValeurAvant)
    VALUES (COALESCE((SELECT Utilisateur FROM Session WHERE Id = 1), 'inconnu'),
            'PackEleve', OLD.PackEleveId, 'DELETE',
            'PackEleveId=' || quote(OLD.PackEleveId) || '; ' ||
                'AnneeScolaireId=' || quote(OLD.AnneeScolaireId) || '; ' ||
                'EleveId=' || quote(OLD.EleveId) || '; ' ||
                'PackId=' || quote(OLD.PackId) || '; ' ||
                'DateDebut=' || quote(OLD.DateDebut) || '; ' ||
                'DateFin=' || quote(OLD.DateFin) || '; ' ||
                'Actif=' || quote(OLD.Actif) || '; ' ||
                'Notes=' || quote(OLD.Notes) || '; ' ||
                'CreeLe=' || quote(OLD.CreeLe) || '; ' ||
                'CreePar=' || quote(OLD.CreePar));
END;
/* =====================================================================
   12. VÉRIFICATION FINALE
   Affiche le nombre de lignes des tables de référence : le script est
   passé si les compteurs correspondent aux valeurs attendues.
   ===================================================================== */

SELECT 1  AS Ordre, 'Années scolaires'                     AS Objet, COUNT(*) AS Lignes FROM AnneeScolaire
UNION ALL SELECT 2,  'Niveaux',                                       COUNT(*) FROM Niveau
UNION ALL SELECT 3,  'Filières',                                      COUNT(*) FROM Filiere
UNION ALL SELECT 4,  'Filières par niveau',                           COUNT(*) FROM NiveauFiliere
UNION ALL SELECT 5,  'Matières',                                      COUNT(*) FROM Matiere
UNION ALL SELECT 6,  'Matières par niveau et filière',                COUNT(*) FROM NiveauMatiere
UNION ALL SELECT 7,  'Tarifs (300 DH par défaut)',                    COUNT(*) FROM Tarif
UNION ALL SELECT 8,  'Packs',                                         COUNT(*) FROM Pack
UNION ALL SELECT 9,  'Matières des packs',                            COUNT(*) FROM PackMatiere
UNION ALL SELECT 10, 'Paramètres',                                    COUNT(*) FROM Parametre
UNION ALL SELECT 11, 'Professeurs',                                   COUNT(*) FROM Professeur
UNION ALL SELECT 12, 'Salles',                                        COUNT(*) FROM Salle
UNION ALL SELECT 13, 'Groupes',                                       COUNT(*) FROM Groupe
UNION ALL SELECT 14, 'Élèves',                                        COUNT(*) FROM Eleve
UNION ALL SELECT 15, 'Inscriptions',                                  COUNT(*) FROM Inscription
UNION ALL SELECT 16, 'Séances',                                       COUNT(*) FROM Seance
UNION ALL SELECT 17, 'Présences',                                     COUNT(*) FROM Presence
UNION ALL SELECT 18, 'Paiements',                                     COUNT(*) FROM Paiement
UNION ALL SELECT 19, 'Reçus',                                         COUNT(*) FROM Recu
UNION ALL SELECT 20, 'Fiches de paie',                                COUNT(*) FROM FichePaie
UNION ALL SELECT 21, 'Utilisateurs',                                  COUNT(*) FROM Utilisateur
UNION ALL SELECT 22, 'Lignes de journal',                             COUNT(*) FROM Journal
ORDER BY Ordre;

/* Contrôle d'intégrité : ne renvoie aucune ligne si tout est cohérent. */
PRAGMA foreign_key_check;
