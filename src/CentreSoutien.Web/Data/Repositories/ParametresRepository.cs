using Dapper;

namespace CentreSoutien.Web.Data.Repositories;

public sealed class LigneParametre
{
    public string Cle { get; set; } = "";
    public string? Valeur { get; set; }
}

public sealed class ParametresRepository
{
    private readonly IDbConnectionFactory _db;

    public ParametresRepository(IDbConnectionFactory db) => _db = db;

    public IReadOnlyDictionary<string, string> Tous()
    {
        using var connexion = _db.Ouvrir();
        return connexion.Query<LigneParametre>("SELECT Cle, Valeur FROM Parametre")
            .ToDictionary(l => l.Cle, l => l.Valeur ?? "");
    }

    public string NomCentre()
    {
        using var connexion = _db.Ouvrir();
        var nom = connexion.ExecuteScalar<string?>("SELECT Valeur FROM Parametre WHERE Cle = 'NomCentre'");
        return string.IsNullOrWhiteSpace(nom) ? "Centre de soutien scolaire" : nom;
    }

    public AnneeScolaire? AnneeActive()
    {
        using var connexion = _db.Ouvrir();
        return connexion.QuerySingleOrDefault<AnneeScolaire>(
            @"SELECT AnneeScolaireId, Libelle, DateDebut, DateFin, EstActive
              FROM AnneeScolaire WHERE EstActive = 1 LIMIT 1");
    }
}
