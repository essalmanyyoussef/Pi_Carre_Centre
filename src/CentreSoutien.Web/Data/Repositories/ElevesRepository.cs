using Dapper;

namespace CentreSoutien.Web.Data.Repositories;

/// <summary>
/// Toutes les requêtes de l'écran Élèves. Aucune page ne contient de SQL.
/// </summary>
public sealed class ElevesRepository
{
    private readonly IDbConnectionFactory _db;

    public ElevesRepository(IDbConnectionFactory db) => _db = db;

    private const string SqlListe = @"
SELECT e.EleveId, e.Matricule, e.Nom, e.Prenom, e.Sexe, e.DateNaissance,
       e.NomParent, e.TelephoneParent, e.Actif,
       (SELECT COUNT(*) FROM Inscription i
         WHERE i.EleveId = e.EleveId AND i.Statut = 'Active') AS NbGroupes,
       (SELECT COALESCE(SUM(p.Montant), 0) FROM Paiement p
         WHERE p.EleveId = e.EleveId AND p.Statut = 'Valide') AS TotalPaye,
       (SELECT GROUP_CONCAT(DISTINCT n.Libelle) FROM Inscription i
          JOIN Groupe g ON g.GroupeId = i.GroupeId
          JOIN Niveau n ON n.NiveauId = g.NiveauId
         WHERE i.EleveId = e.EleveId AND i.Statut = 'Active') AS Niveaux
FROM Eleve e
WHERE @filtre = 0
   OR e.Nom LIKE @recherche
   OR e.Prenom LIKE @recherche
   OR e.Matricule LIKE @recherche
   OR e.TelephoneParent LIKE @recherche
   OR e.TelephoneEleve LIKE @recherche
   OR (e.Nom || ' ' || e.Prenom) LIKE @recherche
   OR (e.Prenom || ' ' || e.Nom) LIKE @recherche
ORDER BY e.Nom COLLATE NOCASE, e.Prenom COLLATE NOCASE";

    public IReadOnlyList<EleveListeItem> Rechercher(string? recherche)
    {
        var terme = (recherche ?? "").Trim();
        using var connexion = _db.Ouvrir();
        return connexion.Query<EleveListeItem>(SqlListe, new
        {
            filtre = terme.Length == 0 ? 0 : 1,
            recherche = "%" + terme + "%"
        }).ToList();
    }

    public Eleve? ParId(long eleveId)
    {
        using var connexion = _db.Ouvrir();
        return connexion.QuerySingleOrDefault<Eleve>(
            @"SELECT EleveId, Matricule, Nom, Prenom, Sexe, DateNaissance, Ecole, NiveauScolaire,
                     TelephoneEleve, NomParent, TelephoneParent, EmailParent, Adresse, Notes, Actif, DateCreation
              FROM Eleve WHERE EleveId = @eleveId", new { eleveId });
    }

    public FicheEleve? ChargerFiche(long eleveId)
    {
        using var connexion = _db.Ouvrir();

        var eleve = connexion.QuerySingleOrDefault<Eleve>(
            @"SELECT EleveId, Matricule, Nom, Prenom, Sexe, DateNaissance, Ecole, NiveauScolaire,
                     TelephoneEleve, NomParent, TelephoneParent, EmailParent, Adresse, Notes, Actif, DateCreation
              FROM Eleve WHERE EleveId = @eleveId", new { eleveId });

        if (eleve is null)
        {
            return null;
        }

        var inscriptions = connexion.Query<InscriptionDetail>(@"
SELECT i.InscriptionId, i.AnneeScolaireId, a.Libelle AS Annee, i.DateInscription, i.DateDebut, i.DateFin,
       i.Statut, i.FraisInscription,
       g.GroupeId, g.Code AS GroupeCode, g.Libelle AS GroupeLibelle,
       n.Libelle AS Niveau, n.Ordre AS NiveauOrdre,
       f.Libelle AS Filiere, m.Libelle AS Matiere, m.Couleur,
       (pr.Prenom || ' ' || pr.Nom) AS Professeur,
       s.Nom AS Salle,
       (SELECT t.MontantMensuel FROM Tarif t
         WHERE t.NiveauId = g.NiveauId AND t.MatiereId = g.MatiereId AND t.Actif = 1
         ORDER BY t.DateDebut DESC LIMIT 1) AS TarifMensuel
FROM Inscription i
JOIN AnneeScolaire a ON a.AnneeScolaireId = i.AnneeScolaireId
JOIN Groupe g       ON g.GroupeId = i.GroupeId
JOIN Niveau n       ON n.NiveauId = g.NiveauId
LEFT JOIN Filiere f ON f.FiliereId = g.FiliereId
JOIN Matiere m      ON m.MatiereId = g.MatiereId
JOIN Professeur pr  ON pr.ProfesseurId = g.ProfesseurId
JOIN Salle s        ON s.SalleId = g.SalleId
WHERE i.EleveId = @eleveId
ORDER BY CASE i.Statut WHEN 'Active' THEN 0 ELSE 1 END, n.Ordre, m.Libelle", new { eleveId }).ToList();

        var creneaux = connexion.Query<CreneauDetail>(@"
SELECT gc.JourSemaine, gc.HeureDebut, gc.HeureFin,
       m.Libelle AS Matiere, g.Code AS GroupeCode, s.Nom AS Salle,
       (pr.Prenom || ' ' || pr.Nom) AS Professeur
FROM Inscription i
JOIN Groupe g         ON g.GroupeId = i.GroupeId
JOIN GroupeCreneau gc ON gc.GroupeId = g.GroupeId
JOIN Matiere m        ON m.MatiereId = g.MatiereId
JOIN Salle s          ON s.SalleId = g.SalleId
JOIN Professeur pr    ON pr.ProfesseurId = g.ProfesseurId
WHERE i.EleveId = @eleveId AND i.Statut = 'Active'
ORDER BY gc.JourSemaine, gc.HeureDebut", new { eleveId }).ToList();

        var presences = connexion.QuerySingle<PresenceStat>(@"
SELECT COUNT(*) AS Total,
       COALESCE(SUM(CASE WHEN Etat = 'Present'  THEN 1 ELSE 0 END), 0) AS Presents,
       COALESCE(SUM(CASE WHEN Etat = 'Retard'   THEN 1 ELSE 0 END), 0) AS Retards,
       COALESCE(SUM(CASE WHEN Etat = 'Absent'   THEN 1 ELSE 0 END), 0) AS Absents,
       COALESCE(SUM(CASE WHEN Etat = 'Justifie' THEN 1 ELSE 0 END), 0) AS Justifies
FROM Presence WHERE EleveId = @eleveId", new { eleveId });

        var seancesPrevues = connexion.ExecuteScalar<int>(@"
SELECT COUNT(DISTINCT s.SeanceId)
FROM Seance s
JOIN Inscription i ON i.GroupeId = s.GroupeId AND i.EleveId = @eleveId AND i.Statut = 'Active'
WHERE s.DateSeance <= @aujourdhui AND s.Statut <> 'Annulee'",
            new { eleveId, aujourdhui = Services.Dates.AujourdhuiIso() });

        var paiements = connexion.Query<PaiementLigne>(@"
SELECT p.PaiementId, p.TypePaiement, p.MoisConcerne, p.DatePaiement, p.Montant, p.ModePaiement,
       p.Statut, p.Reference, p.Observation, p.CreePar,
       r.Numero AS NumeroRecu, r.Statut AS StatutRecu
FROM Paiement p
LEFT JOIN Recu r ON r.PaiementId = p.PaiementId
WHERE p.EleveId = @eleveId
ORDER BY p.DatePaiement DESC, p.PaiementId DESC", new { eleveId }).ToList();

        var packMensuel = connexion.ExecuteScalar<long?>(@"
SELECT pk.MontantMensuel
FROM PackEleve pe
JOIN Pack pk ON pk.PackId = pe.PackId
WHERE pe.EleveId = @eleveId AND pe.Actif = 1
ORDER BY pe.DateDebut DESC LIMIT 1", new { eleveId });

        var fiche = new FicheEleve
        {
            Eleve = eleve,
            Inscriptions = inscriptions,
            Creneaux = creneaux,
            Presences = presences,
            Paiements = paiements,
            PackMensuel = packMensuel,
            SeancesPrevues = seancesPrevues
        };

        fiche.Solde = Services.SoldeCalculator.Calculer(inscriptions, paiements, packMensuel, DateTime.Today);
        return fiche;
    }
}
