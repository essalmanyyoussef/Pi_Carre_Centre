using Dapper;

namespace CentreSoutien.Web.Data.Repositories;

public sealed class StatistiquesRepository
{
    private readonly IDbConnectionFactory _db;

    public StatistiquesRepository(IDbConnectionFactory db) => _db = db;

    public StatistiquesCentre TableauDeBord()
    {
        using var connexion = _db.Ouvrir();
        var mois = DateTime.Today.ToString("yyyy-MM");

        var stats = connexion.QuerySingle<StatistiquesCentre>(@"
SELECT (SELECT COUNT(*) FROM Eleve WHERE Actif = 1)                        AS ElevesActifs,
       (SELECT COUNT(*) FROM Eleve)                                        AS ElevesTotal,
       (SELECT COUNT(*) FROM Groupe WHERE Actif = 1)                       AS GroupesActifs,
       (SELECT COUNT(*) FROM Inscription WHERE Statut = 'Active')          AS InscriptionsActives,
       (SELECT COUNT(*) FROM Professeur WHERE Actif = 1)                   AS ProfesseursActifs,
       (SELECT COALESCE(SUM(Montant), 0) FROM Paiement
         WHERE Statut = 'Valide' AND substr(DatePaiement, 1, 7) = @mois)   AS EncaisseMois,
       (SELECT COUNT(*) FROM Paiement
         WHERE Statut = 'Valide' AND substr(DatePaiement, 1, 7) = @mois)   AS PaiementsMois,
       (SELECT COALESCE(SUM(p.Montant), 0) FROM Paiement p
          JOIN AnneeScolaire a ON a.AnneeScolaireId = p.AnneeScolaireId
         WHERE p.Statut = 'Valide' AND a.EstActive = 1)                    AS EncaisseAnnee",
            new { mois });

        var annee = connexion.QuerySingleOrDefault<AnneeScolaire>(
            "SELECT AnneeScolaireId, Libelle, DateDebut, DateFin, EstActive FROM AnneeScolaire WHERE EstActive = 1 LIMIT 1");

        stats.AnneeLibelle = annee?.Libelle;
        stats.AnneeScolaireId = annee?.AnneeScolaireId;
        return stats;
    }

    public IReadOnlyList<PaiementRecent> DerniersPaiements(int nombre)
    {
        using var connexion = _db.Ouvrir();
        return connexion.Query<PaiementRecent>(@"
SELECT p.PaiementId, p.EleveId, (e.Nom || ' ' || e.Prenom) AS EleveNom,
       p.DatePaiement, p.Montant, p.TypePaiement, p.MoisConcerne, p.ModePaiement, p.Statut,
       r.Numero AS NumeroRecu
FROM Paiement p
JOIN Eleve e ON e.EleveId = p.EleveId
LEFT JOIN Recu r ON r.PaiementId = p.PaiementId
ORDER BY p.DatePaiement DESC, p.PaiementId DESC
LIMIT @nombre", new { nombre }).ToList();
    }
}
