using System.Globalization;

namespace CentreSoutien.Web.Services;

/// <summary>
/// Les montants sont stockés en centimes (entier). Toute conversion et tout
/// affichage passent par ici : c'est le seul endroit qui connaît la règle.
/// </summary>
public static class Argent
{
    private static readonly CultureInfo Fr = CultureInfo.GetCultureInfo("fr-FR");

    public static decimal EnDhs(long centimes) => centimes / 100m;

    public static long EnCentimes(decimal dirhams) => (long)Math.Round(dirhams * 100m, MidpointRounding.AwayFromZero);

    /// <summary>30000 -> "300,00 DH".</summary>
    public static string Afficher(long centimes) => EnDhs(centimes).ToString("N2", Fr) + " DH";

    /// <summary>30000 -> "300,00" (sans devise), pour les champs de saisie.</summary>
    public static string AfficherSansDevise(long centimes) => EnDhs(centimes).ToString("N2", Fr);

    /// <summary>Accepte "300", "300,50", "300.50", "1 200,00". Retourne null si la saisie n'est pas un montant.</summary>
    public static long? Analyser(string? saisie)
    {
        if (string.IsNullOrWhiteSpace(saisie))
        {
            return null;
        }

        var nettoye = saisie.Replace(" ", "").Replace("\u00A0", "").Replace("DH", "", StringComparison.OrdinalIgnoreCase).Replace(',', '.');
        if (!decimal.TryParse(nettoye, NumberStyles.Number, CultureInfo.InvariantCulture, out var valeur))
        {
            return null;
        }

        return EnCentimes(valeur);
    }
}

public static class Dates
{
    private static readonly CultureInfo Fr = CultureInfo.GetCultureInfo("fr-FR");

    /// <summary>'2026-09-01' -> '01/09/2026'. Retourne la valeur d'origine si elle n'est pas reconnue.</summary>
    public static string Afficher(string? iso)
    {
        if (string.IsNullOrWhiteSpace(iso))
        {
            return "—";
        }

        return DateTime.TryParse(iso, CultureInfo.InvariantCulture, DateTimeStyles.None, out var date)
            ? date.ToString("dd/MM/yyyy", Fr)
            : iso;
    }

    /// <summary>'2026-10-01' -> 'octobre 2026'.</summary>
    public static string Mois(string? iso)
    {
        if (string.IsNullOrWhiteSpace(iso))
        {
            return "—";
        }

        return DateTime.TryParse(iso, CultureInfo.InvariantCulture, DateTimeStyles.None, out var date)
            ? date.ToString("MMMM yyyy", Fr)
            : iso;
    }

    /// <summary>"lundi 21 décembre 2026".</summary>
    public static string AujourdhuiEnToutesLettres() =>
        DateTime.Today.ToString("dddd d MMMM yyyy", Fr);

    public static string AujourdhuiIso() => DateTime.Today.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);

    public static string HorodatageIso() => DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture);

    public static string JourDeLaSemaine(int jour) => jour switch
    {
        1 => "Lundi",
        2 => "Mardi",
        3 => "Mercredi",
        4 => "Jeudi",
        5 => "Vendredi",
        6 => "Samedi",
        7 => "Dimanche",
        _ => "—"
    };
}
