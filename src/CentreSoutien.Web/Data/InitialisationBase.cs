using System.Reflection;

namespace CentreSoutien.Web.Data;

/// <summary>
/// Crée la base au premier lancement en exécutant le script de schéma embarqué.
/// Le script est ré-exécutable : le relancer ne crée aucun doublon.
/// </summary>
public static class InitialisationBase
{
    private const string Ressource = "CentreSoutien.Web.Data.Schema.CentreSoutien.sqlite.sql";

    public static void Preparer(IDbConnectionFactory fabrique, ILogger journal)
    {
        var script = LireScript();

        using var connexion = fabrique.Ouvrir();
        using var commande = connexion.CreateCommand();
        commande.CommandText = script;
        commande.CommandTimeout = 120;
        commande.ExecuteNonQuery();

        journal.LogInformation("Base de données prête : {Chemin}", fabrique.CheminBase);
    }

    public static string LireScript()
    {
        var assembly = Assembly.GetExecutingAssembly();
        using var flux = assembly.GetManifestResourceStream(Ressource)
            ?? throw new InvalidOperationException($"Script de schéma introuvable : {Ressource}");
        using var lecteur = new StreamReader(flux, System.Text.Encoding.UTF8);
        return lecteur.ReadToEnd();
    }
}
