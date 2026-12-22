using System.Data;
using Dapper;
using Microsoft.Data.Sqlite;

namespace CentreSoutien.Web.Data.Sqlite;

public sealed class SqliteDialect : ISqlDialect
{
    public static readonly SqliteDialect Instance = new();

    public string Maintenant => "datetime('now','localtime')";

    public string Aujourdhui => "date('now','localtime')";
}

public sealed class SqliteConnectionFactory : IDbConnectionFactory
{
    private readonly string _chaineDeConnexion;

    public string CheminBase { get; }

    public SqliteConnectionFactory(IConfiguration configuration, IHostEnvironment environnement)
    {
        var chemin = configuration["BaseDonnees:Chemin"];
        if (string.IsNullOrWhiteSpace(chemin))
        {
            chemin = Path.Combine("Data", "CentreSoutien.db");
        }

        CheminBase = Path.IsPathRooted(chemin)
            ? chemin
            : Path.Combine(environnement.ContentRootPath, chemin);

        var dossier = Path.GetDirectoryName(CheminBase);
        if (!string.IsNullOrEmpty(dossier))
        {
            Directory.CreateDirectory(dossier);
        }

        _chaineDeConnexion = new SqliteConnectionStringBuilder
        {
            DataSource = CheminBase,
            Mode = SqliteOpenMode.ReadWriteCreate,
            ForeignKeys = true,
            DefaultTimeout = 10
        }.ToString();
    }

    public IDbConnection Ouvrir()
    {
        var connexion = new SqliteConnection(_chaineDeConnexion);
        connexion.Open();

        using var commande = connexion.CreateCommand();
        commande.CommandText = "PRAGMA foreign_keys = ON; PRAGMA busy_timeout = 5000;";
        commande.ExecuteNonQuery();

        return connexion;
    }

    // BEGIN IMMEDIATE : le verrou d'écriture est pris dès le début de la
    // transaction, donc deux postes ne peuvent pas lire le même compteur.
    public IDbTransaction DemarrerTransactionEcriture(IDbConnection connexion)
        => ((SqliteConnection)connexion).BeginTransaction(deferred: false);

    public void DefinirUtilisateurSession(string utilisateur)
    {
        using var connexion = Ouvrir();
        connexion.Execute(
            "INSERT INTO Session (Id, Utilisateur, ModifieLe) VALUES (1, @utilisateur, " + SqliteDialect.Instance.Maintenant + ") " +
            "ON CONFLICT (Id) DO UPDATE SET Utilisateur = excluded.Utilisateur, ModifieLe = excluded.ModifieLe",
            new { utilisateur });
    }
}

public sealed class SqliteNumerotationRecus : INumerotationRecus
{
    // Un seul aller-retour atomique : pas de MAX()+1, pas de lecture puis écriture.
    private const string Sql = @"
INSERT INTO CompteurRecu (AnneeScolaireId, DernierNumero, MisAJourLe)
VALUES (@anneeScolaireId, 1, datetime('now','localtime'))
ON CONFLICT (AnneeScolaireId) DO UPDATE
    SET DernierNumero = DernierNumero + 1,
        MisAJourLe = excluded.MisAJourLe
RETURNING DernierNumero;";

    public long NumeroSuivant(IDbConnection connexion, IDbTransaction transaction, long anneeScolaireId)
        => connexion.ExecuteScalar<long>(Sql, new { anneeScolaireId }, transaction);
}
