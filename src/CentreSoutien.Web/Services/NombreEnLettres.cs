namespace CentreSoutien.Web.Services;

/// <summary>Montant écrit en toutes lettres, en français, pour les reçus.</summary>
public static class NombreEnLettres
{
    private static readonly string[] Petits =
    {
        "zéro", "un", "deux", "trois", "quatre", "cinq", "six", "sept", "huit", "neuf",
        "dix", "onze", "douze", "treize", "quatorze", "quinze", "seize",
        "dix-sept", "dix-huit", "dix-neuf"
    };

    private static readonly string[] Dizaines =
    {
        "", "", "vingt", "trente", "quarante", "cinquante", "soixante", "soixante", "quatre-vingt", "quatre-vingt"
    };

    public static string EnLettres(long nombre)
    {
        if (nombre < 0)
        {
            return "moins " + EnLettres(-nombre);
        }

        if (nombre < 20)
        {
            return Petits[nombre];
        }

        if (nombre < 100)
        {
            return DeuxChiffres((int)nombre);
        }

        if (nombre < 1000)
        {
            return Centaines((int)nombre);
        }

        if (nombre < 1_000_000)
        {
            return Groupe(nombre, 1000, "mille", pluriel: false);
        }

        if (nombre < 1_000_000_000)
        {
            return Groupe(nombre, 1_000_000, "million", pluriel: true);
        }

        return Groupe(nombre, 1_000_000_000, "milliard", pluriel: true);
    }

    /// <summary>« six cents dirhams », « un dirham et cinquante centimes ».</summary>
    public static string Montant(long centimes, string devise = "dirham", string sousUnite = "centime")
    {
        var entier = centimes / 100;
        var decimales = centimes % 100;

        var texte = EnLettres(entier) + " " + devise + (entier > 1 ? "s" : "");

        if (decimales == 0)
        {
            return texte;
        }

        return texte + " et " + EnLettres(decimales) + " " + sousUnite + (decimales > 1 ? "s" : "");
    }

    private static string DeuxChiffres(int nombre)
    {
        var dizaine = nombre / 10;
        var unite = nombre % 10;

        // 70-79 : soixante + 10..19 — 90-99 : quatre-vingt + 10..19
        if (dizaine is 7 or 9)
        {
            var baseTxt = dizaine == 7 ? "soixante" : "quatre-vingt";
            if (dizaine == 7 && unite == 1)
            {
                return "soixante et onze";
            }

            return baseTxt + "-" + Petits[10 + unite];
        }

        var nomDizaine = Dizaines[dizaine];

        if (unite == 0)
        {
            return dizaine == 8 ? "quatre-vingts" : nomDizaine;
        }

        if (unite == 1 && dizaine != 8)
        {
            return nomDizaine + " et un";
        }

        return nomDizaine + "-" + Petits[unite];
    }

    private static string Centaines(int nombre)
    {
        var centaines = nombre / 100;
        var reste = nombre % 100;

        string tete;
        if (centaines == 1)
        {
            tete = "cent";
        }
        else
        {
            tete = Petits[centaines] + " cent" + (reste == 0 ? "s" : "");
        }

        return reste == 0 ? tete : tete + " " + EnLettres(reste);
    }

    private static string Groupe(long nombre, long echelle, string nom, bool pluriel)
    {
        var quantite = nombre / echelle;
        var reste = nombre % echelle;

        string tete;
        if (quantite == 1 && echelle == 1000)
        {
            tete = nom;
        }
        else if (quantite == 1)
        {
            tete = "un " + nom;
        }
        else
        {
            tete = EnLettres(quantite) + " " + nom + (pluriel ? "s" : "");
        }

        return reste == 0 ? tete : tete + " " + EnLettres(reste);
    }
}
