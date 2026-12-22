using CentreSoutien.Web.Data.Repositories;

namespace CentreSoutien.Web.Services;

/// <summary>
/// Au tout premier lancement, la base ne contient aucun compte : l'application
/// crée alors un administrateur et une secrétaire pour pouvoir démarrer.
/// Les mots de passe sont à changer avant une mise en service réelle.
/// </summary>
public sealed class ComptesInitiaux
{
    private readonly UtilisateursRepository _utilisateurs;
    private readonly ILogger<ComptesInitiaux> _journal;

    public ComptesInitiaux(UtilisateursRepository utilisateurs, ILogger<ComptesInitiaux> journal)
    {
        _utilisateurs = utilisateurs;
        _journal = journal;
    }

    public void CreerSiVide()
    {
        if (_utilisateurs.Compter() > 0)
        {
            return;
        }

        _utilisateurs.Creer("admin", "Administrateur", "Admin@2026", "Admin");
        _utilisateurs.Creer("secretaire", "Secrétaire", "Secretaire@2026", "Secretaire");

        var professeur = _utilisateurs.ProfesseurSansCompte();
        if (professeur is not null)
        {
            _utilisateurs.Creer("prof.benali", professeur.Value.NomComplet, "Prof@2026", "Professeur", professeur.Value.ProfesseurId);
        }

        _journal.LogInformation("Comptes initiaux créés : admin / secretaire{Prof}.", professeur is null ? "" : " / prof.benali");
    }
}
