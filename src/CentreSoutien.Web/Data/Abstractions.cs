using System.Data;

namespace CentreSoutien.Web.Data;

/// <summary>
/// Point d'entrée unique vers la base. Toute la mécanique propre au moteur
/// (chaîne de connexion, PRAGMA, verrou d'écriture, session) vit dans
/// l'implémentation, jamais dans les pages ni dans les dépôts.
/// </summary>
public interface IDbConnectionFactory
{
    string CheminBase { get; }

    /// <summary>Ouvre une connexion prête à l'emploi (clés étrangères actives, délai d'attente).</summary>
    IDbConnection Ouvrir();

    /// <summary>Démarre une transaction d'écriture exclusive (verrou pris tout de suite).</summary>
    IDbTransaction DemarrerTransactionEcriture(IDbConnection connexion);

    /// <summary>Met à jour la table Session : c'est cet utilisateur que le journal enregistre.</summary>
    void DefinirUtilisateurSession(string utilisateur);
}

/// <summary>Numérotation des reçus : séquentielle, sans trou réutilisable.</summary>
public interface INumerotationRecus
{
    long NumeroSuivant(IDbConnection connexion, IDbTransaction transaction, long anneeScolaireId);
}

/// <summary>Les rares bouts de SQL qui dépendent du moteur.</summary>
public interface ISqlDialect
{
    /// <summary>Expression SQL de l'instant présent.</summary>
    string Maintenant { get; }

    /// <summary>Expression SQL de la date du jour.</summary>
    string Aujourdhui { get; }
}
