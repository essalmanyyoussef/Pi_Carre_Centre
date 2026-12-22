using Dapper;

namespace CentreSoutien.Web.Data.Repositories;

public sealed class PaiementPourAnnulation
{
    public long AnneeScolaireId { get; set; }
    public long EleveId { get; set; }
    public long Montant { get; set; }
    public string ModePaiement { get; set; } = "";
    public string? PayeurNom { get; set; }
}

public sealed class SaisiePaiement
{
    public long AnneeScolaireId { get; set; }
    public long EleveId { get; set; }
    public string TypePaiement { get; set; } = "Mensualite";
    public string? MoisConcerne { get; set; }
    public string DatePaiement { get; set; } = "";
    public long Montant { get; set; }
    public string ModePaiement { get; set; } = "Espece";
    public string? Reference { get; set; }
    public string? PayeurNom { get; set; }
    public string? Observation { get; set; }
    public string Utilisateur { get; set; } = "systeme";
}

/// <summary>
/// Écritures d'argent. Un paiement ne se modifie ni ne se supprime : on
/// l'annule par un avoir, puis on saisit à nouveau. Chaque paiement reçoit
/// son reçu numéroté dans la même transaction.
/// </summary>
public sealed class PaiementsRepository
{
    private readonly IDbConnectionFactory _db;
    private readonly INumerotationRecus _numerotation;

    public PaiementsRepository(IDbConnectionFactory db, INumerotationRecus numerotation)
    {
        _db = db;
        _numerotation = numerotation;
    }

    // --- lecture ---------------------------------------------------------

    private const string ColonnesListe = @"
SELECT p.PaiementId, p.EleveId, (e.Nom || ' ' || e.Prenom) AS EleveNom, e.Matricule,
       p.DatePaiement, p.TypePaiement, p.MoisConcerne, p.Montant, p.ModePaiement, p.Reference,
       p.Statut, p.CreePar, r.RecuId, r.Numero AS NumeroRecu, r.Statut AS StatutRecu,
       (SELECT av.Numero
          FROM Recu av
          JOIN Recu origine ON origine.RecuId = av.RecuAnnuleId
         WHERE origine.PaiementId = p.PaiementId) AS AvoirNumero
FROM Paiement p
JOIN Eleve e ON e.EleveId = p.EleveId
LEFT JOIN Recu r ON r.PaiementId = p.PaiementId";

    private const string Conditions = @"
WHERE (@mois IS NULL OR substr(p.DatePaiement, 1, 7) = @mois)
  AND (@type IS NULL OR p.TypePaiement = @type)
  AND (@mode IS NULL OR p.ModePaiement = @mode)
  AND (@recherche IS NULL
       OR e.Nom LIKE @recherche
       OR e.Prenom LIKE @recherche
       OR e.Matricule LIKE @recherche
       OR (e.Nom || ' ' || e.Prenom) LIKE @recherche
       OR (e.Prenom || ' ' || e.Nom) LIKE @recherche)
  AND (@inclureAnnules = 1 OR p.Statut = 'Valide')";

    private static object Parametres(FiltrePaiements filtre)
    {
        var recherche = string.IsNullOrWhiteSpace(filtre.Recherche) ? null : "%" + filtre.Recherche.Trim() + "%";
        return new
        {
            mois = string.IsNullOrWhiteSpace(filtre.Mois) ? null : filtre.Mois,
            type = string.IsNullOrWhiteSpace(filtre.Type) ? null : filtre.Type,
            mode = string.IsNullOrWhiteSpace(filtre.Mode) ? null : filtre.Mode,
            recherche,
            inclureAnnules = filtre.InclureAnnules ? 1 : 0
        };
    }

    public IReadOnlyList<PaiementListeItem> Rechercher(FiltrePaiements filtre)
    {
        using var connexion = _db.Ouvrir();
        return connexion.Query<PaiementListeItem>(
            ColonnesListe + Conditions + " ORDER BY p.DatePaiement DESC, p.PaiementId DESC LIMIT 500",
            Parametres(filtre)).ToList();
    }

    public TotauxPaiements Totaux(FiltrePaiements filtre)
    {
        using var connexion = _db.Ouvrir();
        return connexion.QuerySingle<TotauxPaiements>(@"
SELECT COALESCE(SUM(CASE WHEN p.Statut = 'Valide' THEN p.Montant ELSE 0 END), 0) AS TotalValide,
       COALESCE(SUM(CASE WHEN p.Statut = 'Valide' THEN 1 ELSE 0 END), 0)             AS NbValide,
       COALESCE(SUM(CASE WHEN p.Statut = 'Annule' THEN p.Montant ELSE 0 END), 0) AS TotalAnnule,
       COALESCE(SUM(CASE WHEN p.Statut = 'Annule' THEN 1 ELSE 0 END), 0)             AS NbAnnule
FROM Paiement p
JOIN Eleve e ON e.EleveId = p.EleveId" + Conditions, Parametres(filtre));
    }

    public IReadOnlyList<string> MoisDisponibles()
    {
        using var connexion = _db.Ouvrir();
        return connexion.Query<string>(
            @"SELECT DISTINCT substr(DatePaiement, 1, 7) AS Mois FROM Paiement
              ORDER BY Mois DESC").ToList();
    }

    public IReadOnlyList<EleveOption> ElevesPourSelection(string? recherche)
    {
        using var connexion = _db.Ouvrir();
        var terme = string.IsNullOrWhiteSpace(recherche) ? null : "%" + recherche.Trim() + "%";
        return connexion.Query<EleveOption>(@"
SELECT e.EleveId, (e.Nom || ' ' || e.Prenom) AS NomComplet, e.Matricule, e.NomParent
FROM Eleve e
WHERE e.Actif = 1
  AND (@terme IS NULL
       OR e.Nom LIKE @terme OR e.Prenom LIKE @terme OR e.Matricule LIKE @terme
       OR (e.Nom || ' ' || e.Prenom) LIKE @terme)
ORDER BY e.Nom, e.Prenom
LIMIT 40", new { terme }).ToList();
    }

    /// <summary>Mensualité attendue pour cet élève : son pack, sinon la somme des tarifs de ses matières.</summary>
    public long MensualiteSuggeree(long eleveId)
    {
        using var connexion = _db.Ouvrir();

        var pack = connexion.ExecuteScalar<long?>(@"
SELECT pk.MontantMensuel
FROM PackEleve pe
JOIN Pack pk ON pk.PackId = pe.PackId
WHERE pe.EleveId = @eleveId AND pe.Actif = 1
ORDER BY pe.DateDebut DESC LIMIT 1", new { eleveId });

        if (pack is > 0)
        {
            return pack.Value;
        }

        return connexion.ExecuteScalar<long>(@"
SELECT COALESCE(SUM(t.MontantMensuel), 0)
FROM (SELECT DISTINCT g.NiveauId, g.MatiereId
      FROM Inscription i
      JOIN Groupe g ON g.GroupeId = i.GroupeId
      WHERE i.EleveId = @eleveId AND i.Statut = 'Active') x
JOIN Tarif t ON t.NiveauId = x.NiveauId AND t.MatiereId = x.MatiereId AND t.Actif = 1", new { eleveId });
    }

    public PaiementRecu? ChargerRecu(long paiementId)
    {
        using var connexion = _db.Ouvrir();
        return connexion.QuerySingleOrDefault<PaiementRecu>(@"
SELECT p.PaiementId, r.RecuId, r.Numero, r.TypeRecu, p.DatePaiement, r.DateRecu,
       p.TypePaiement, p.MoisConcerne, p.Montant, p.ModePaiement, p.Reference, p.PayeurNom,
       p.Observation, p.Statut, p.AnnulePar, p.MotifAnnulation, p.DateAnnulation,
       p.EleveId, (e.Nom || ' ' || e.Prenom) AS EleveNom, e.Matricule, e.TelephoneParent,
       a.Libelle AS AnneeLibelle
FROM Paiement p
JOIN Eleve e ON e.EleveId = p.EleveId
JOIN AnneeScolaire a ON a.AnneeScolaireId = p.AnneeScolaireId
LEFT JOIN Recu r ON r.PaiementId = p.PaiementId
WHERE p.PaiementId = @paiementId", new { paiementId });
    }

    // --- écriture --------------------------------------------------------

    private const string SqlInsererPaiement = @"
INSERT INTO Paiement (AnneeScolaireId, EleveId, TypePaiement, MoisConcerne, DatePaiement, Montant,
                      ModePaiement, Reference, PayeurNom, Observation, Statut, CreeLe, CreePar)
VALUES (@AnneeScolaireId, @EleveId, @TypePaiement, @MoisConcerne, @DatePaiement, @Montant,
        @ModePaiement, @Reference, @PayeurNom, @Observation, 'Valide', datetime('now','localtime'), @Utilisateur)
RETURNING PaiementId;";

    private const string SqlInsererRecu = @"
INSERT INTO Recu (AnneeScolaireId, Numero, TypeRecu, DateRecu, PaiementId, EleveId, Montant,
                  ModePaiement, PayeurNom, RecuAnnuleId, Statut, CreeLe, CreePar)
VALUES (@AnneeScolaireId, @Numero, @TypeRecu, @DateRecu, @PaiementId, @EleveId, @Montant,
        @ModePaiement, @PayeurNom, @RecuAnnuleId, 'Valide', datetime('now','localtime'), @Utilisateur)
RETURNING RecuId;";

    public ResultatPaiement CreerPaiementAvecRecu(SaisiePaiement saisie)
    {
        // La session doit être à jour AVANT de prendre le verrou d'écriture.
        _db.DefinirUtilisateurSession(saisie.Utilisateur);

        using var connexion = _db.Ouvrir();
        using var transaction = _db.DemarrerTransactionEcriture(connexion);

        var paiementId = connexion.ExecuteScalar<long>(SqlInsererPaiement, saisie, transaction);

        var numero = _numerotation.NumeroSuivant(connexion, transaction, saisie.AnneeScolaireId);

        var recuId = connexion.ExecuteScalar<long>(SqlInsererRecu, new
        {
            saisie.AnneeScolaireId,
            Numero = numero,
            TypeRecu = "Recu",
            DateRecu = saisie.DatePaiement,
            PaiementId = paiementId,
            saisie.EleveId,
            saisie.Montant,
            saisie.ModePaiement,
            saisie.PayeurNom,
            RecuAnnuleId = (long?)null,
            saisie.Utilisateur
        }, transaction);

        transaction.Commit();
        return new ResultatPaiement { PaiementId = paiementId, RecuId = recuId, Numero = numero };
    }

    /// <summary>
    /// Annule un paiement : le paiement passe en « Annule », son reçu en « Annule »
    /// et un avoir numéroté est émis. Rien n'est supprimé, aucun numéro n'est réutilisé.
    /// </summary>
    public ResultatAvoir AnnulerPaiement(long paiementId, string motif, string utilisateur)
    {
        _db.DefinirUtilisateurSession(utilisateur);

        using var connexion = _db.Ouvrir();
        using var transaction = _db.DemarrerTransactionEcriture(connexion);

        var paiement = connexion.QuerySingleOrDefault<PaiementPourAnnulation>(
            @"SELECT AnneeScolaireId, EleveId, Montant, ModePaiement, PayeurNom FROM Paiement
              WHERE PaiementId = @paiementId AND Statut = 'Valide'", new { paiementId }, transaction);

        if (paiement is null)
        {
            throw new InvalidOperationException("Paiement introuvable ou déjà annulé.");
        }

        var horodatage = Services.Dates.HorodatageIso();

        connexion.Execute(
            @"UPDATE Paiement
                 SET Statut = 'Annule', DateAnnulation = @horodatage, AnnulePar = @utilisateur, MotifAnnulation = @motif
               WHERE PaiementId = @paiementId",
            new { horodatage, utilisateur, motif, paiementId }, transaction);

        var recuId = connexion.ExecuteScalar<long?>(
            "SELECT RecuId FROM Recu WHERE PaiementId = @paiementId", new { paiementId }, transaction);

        if (recuId is not null)
        {
            connexion.Execute("UPDATE Recu SET Statut = 'Annule' WHERE RecuId = @recuId", new { recuId }, transaction);
        }

        var numero = _numerotation.NumeroSuivant(connexion, transaction, paiement.AnneeScolaireId);

        var avoirId = connexion.ExecuteScalar<long>(SqlInsererRecu, new
        {
            AnneeScolaireId = paiement.AnneeScolaireId,
            Numero = numero,
            TypeRecu = "Avoir",
            DateRecu = horodatage,
            PaiementId = (long?)null,
            EleveId = paiement.EleveId,
            Montant = paiement.Montant,
            ModePaiement = paiement.ModePaiement,
            PayeurNom = paiement.PayeurNom,
            RecuAnnuleId = recuId,
            Utilisateur = utilisateur
        }, transaction);

        transaction.Commit();
        return new ResultatAvoir { RecuId = avoirId, Numero = numero };
    }

    public int Compter()
    {
        using var connexion = _db.Ouvrir();
        return connexion.ExecuteScalar<int>("SELECT COUNT(*) FROM Paiement");
    }
}
