using CentreSoutien.Web.Data;

namespace CentreSoutien.Web.Services;

/// <summary>
/// Règle du « reste à payer », en un seul endroit.
///
///   dû    = frais d'inscription (une fois par inscription)
///         + mensualité × nombre de mois échus depuis le début de l'inscription
///   payé  = somme des paiements dont le statut est « Valide » (les annulés ne comptent pas)
///   reste = dû − payé   (négatif = avance)
///
/// La mensualité est celle du pack de l'élève s'il en a un, sinon la somme des
/// tarifs actifs de ses matières. Le nombre de mois est plafonné à 12.
/// </summary>
public static class SoldeCalculator
{
    public static Solde Calculer(
        IEnumerable<InscriptionDetail> inscriptions,
        IEnumerable<PaiementLigne> paiements,
        long? packMensuel,
        DateTime aujourdhui)
    {
        var actives = inscriptions.Where(i => i.Statut == "Active").ToList();

        var frais = actives.Sum(i => i.FraisInscription);

        long mensualite;
        if (packMensuel is > 0)
        {
            mensualite = packMensuel.Value;
        }
        else
        {
            mensualite = actives
                .GroupBy(i => (i.Niveau, i.Matiere))
                .Sum(g => g.First().TarifMensuel ?? 0);
        }

        var moisDus = 0;
        foreach (var inscription in actives)
        {
            var debut = DateTime.TryParse(inscription.DateDebut, out var d) ? d : aujourdhui;
            var mois = ((aujourdhui.Year - debut.Year) * 12) + aujourdhui.Month - debut.Month + 1;
            moisDus = Math.Max(moisDus, Math.Clamp(mois, 0, 12));
        }

        var totalDu = frais + (mensualite * moisDus);
        var totalPaye = paiements.Where(p => p.Statut == "Valide").Sum(p => p.Montant);

        var detail = actives.Count == 0
            ? "Aucune inscription active."
            : $"Frais d'inscription {Argent.Afficher(frais)} + {moisDus} mois × {Argent.Afficher(mensualite)}";

        return new Solde
        {
            TotalDu = totalDu,
            TotalPaye = totalPaye,
            Reste = totalDu - totalPaye,
            FraisInscription = frais,
            MensualiteMensuelle = mensualite,
            MoisDus = moisDus,
            Detail = detail
        };
    }
}
