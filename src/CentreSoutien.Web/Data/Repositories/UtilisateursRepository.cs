using Dapper;

namespace CentreSoutien.Web.Data.Repositories;

public sealed class ProfesseurCompte
{
    public long ProfesseurId { get; set; }
    public string NomComplet { get; set; } = "";
}

public sealed class UtilisateursRepository
{
    private readonly IDbConnectionFactory _db;

    public UtilisateursRepository(IDbConnectionFactory db) => _db = db;

    public Utilisateur? ParNom(string nomUtilisateur)
    {
        using var connexion = _db.Ouvrir();
        return connexion.QuerySingleOrDefault<Utilisateur>(
            @"SELECT UtilisateurId, NomUtilisateur, NomComplet, MotDePasseHash, MotDePasseSel,
                     RoleUtilisateur, ProfesseurId, Actif, DoitChangerMotDePasse, DerniereConnexion
              FROM Utilisateur
              WHERE NomUtilisateur = @nom COLLATE NOCASE",
            new { nom = nomUtilisateur.Trim() });
    }

    public void EnregistrerConnexion(long utilisateurId)
    {
        using var connexion = _db.Ouvrir();
        connexion.Execute(
            "UPDATE Utilisateur SET DerniereConnexion = datetime('now','localtime') WHERE UtilisateurId = @utilisateurId",
            new { utilisateurId });
    }

    public int Compter()
    {
        using var connexion = _db.Ouvrir();
        return connexion.ExecuteScalar<int>("SELECT COUNT(*) FROM Utilisateur");
    }

    /// <summary>Premier professeur actif qui n'a pas encore de compte.</summary>
    public (long ProfesseurId, string NomComplet)? ProfesseurSansCompte()
    {
        using var connexion = _db.Ouvrir();
        var professeur = connexion.QuerySingleOrDefault<ProfesseurCompte>(@"
SELECT p.ProfesseurId, (p.Prenom || ' ' || p.Nom) AS NomComplet
FROM Professeur p
WHERE p.Actif = 1
  AND NOT EXISTS (SELECT 1 FROM Utilisateur u WHERE u.ProfesseurId = p.ProfesseurId)
ORDER BY p.ProfesseurId
LIMIT 1");

        return professeur is null ? null : (professeur.ProfesseurId, professeur.NomComplet);
    }

    public void Creer(string nomUtilisateur, string nomComplet, string motDePasse, string role, long? professeurId = null)
    {
        var (empreinte, sel) = Services.MotsDePasse.Hacher(motDePasse);
        using var connexion = _db.Ouvrir();
        connexion.Execute(
            @"INSERT INTO Utilisateur (NomUtilisateur, NomComplet, MotDePasseHash, MotDePasseSel, RoleUtilisateur, ProfesseurId, Actif, DoitChangerMotDePasse)
              VALUES (@nomUtilisateur, @nomComplet, @empreinte, @sel, @role, @professeurId, 1, 0)",
            new { nomUtilisateur, nomComplet, empreinte, sel, role, professeurId });
    }
}
