namespace CentreSoutien.Web.Data;

public sealed class Utilisateur
{
    public long UtilisateurId { get; set; }
    public string NomUtilisateur { get; set; } = "";
    public string NomComplet { get; set; } = "";
    public string? MotDePasseHash { get; set; }
    public string? MotDePasseSel { get; set; }
    public string RoleUtilisateur { get; set; } = "";
    public long? ProfesseurId { get; set; }
    public int Actif { get; set; }
    public int DoitChangerMotDePasse { get; set; }
    public string? DerniereConnexion { get; set; }
}

public sealed class AnneeScolaire
{
    public long AnneeScolaireId { get; set; }
    public string Libelle { get; set; } = "";
    public string DateDebut { get; set; } = "";
    public string DateFin { get; set; } = "";
    public int EstActive { get; set; }
}

public sealed class Eleve
{
    public long EleveId { get; set; }
    public string Matricule { get; set; } = "";
    public string Nom { get; set; } = "";
    public string Prenom { get; set; } = "";
    public string? Sexe { get; set; }
    public string? DateNaissance { get; set; }
    public string? Ecole { get; set; }
    public string? NiveauScolaire { get; set; }
    public string? TelephoneEleve { get; set; }
    public string? NomParent { get; set; }
    public string? TelephoneParent { get; set; }
    public string? EmailParent { get; set; }
    public string? Adresse { get; set; }
    public string? Notes { get; set; }
    public int Actif { get; set; }
    public string? DateCreation { get; set; }

    public string NomComplet => $"{Nom} {Prenom}".Trim();
    public bool EstActif => Actif == 1;
}

public sealed class EleveListeItem
{
    public long EleveId { get; set; }
    public string Matricule { get; set; } = "";
    public string Nom { get; set; } = "";
    public string Prenom { get; set; } = "";
    public string? Sexe { get; set; }
    public string? DateNaissance { get; set; }
    public string? NomParent { get; set; }
    public string? TelephoneParent { get; set; }
    public int Actif { get; set; }
    public int NbGroupes { get; set; }
    public long TotalPaye { get; set; }
    public string? Niveaux { get; set; }

    public string NomComplet => $"{Nom} {Prenom}".Trim();
    public bool EstActif => Actif == 1;
}

public sealed class InscriptionDetail
{
    public long InscriptionId { get; set; }
    public long AnneeScolaireId { get; set; }
    public string Annee { get; set; } = "";
    public string? DateInscription { get; set; }
    public string? DateDebut { get; set; }
    public string? DateFin { get; set; }
    public string Statut { get; set; } = "";
    public long FraisInscription { get; set; }
    public long GroupeId { get; set; }
    public string GroupeCode { get; set; } = "";
    public string? GroupeLibelle { get; set; }
    public string Niveau { get; set; } = "";
    public int NiveauOrdre { get; set; }
    public string? Filiere { get; set; }
    public string Matiere { get; set; } = "";
    public string? Couleur { get; set; }
    public string Professeur { get; set; } = "";
    public string Salle { get; set; } = "";
    public long? TarifMensuel { get; set; }
}

public sealed class CreneauDetail
{
    public int JourSemaine { get; set; }
    public string HeureDebut { get; set; } = "";
    public string HeureFin { get; set; } = "";
    public string Matiere { get; set; } = "";
    public string GroupeCode { get; set; } = "";
    public string Salle { get; set; } = "";
    public string Professeur { get; set; } = "";
}

public sealed class PresenceStat
{
    public int Total { get; set; }
    public int Presents { get; set; }
    public int Retards { get; set; }
    public int Absents { get; set; }
    public int Justifies { get; set; }

    public int TauxPresence => Total == 0 ? 0 : (int)Math.Round((Presents + Retards) * 100.0 / Total);
}

public sealed class PaiementLigne
{
    public long PaiementId { get; set; }
    public string TypePaiement { get; set; } = "";
    public string? MoisConcerne { get; set; }
    public string DatePaiement { get; set; } = "";
    public long Montant { get; set; }
    public string ModePaiement { get; set; } = "";
    public string Statut { get; set; } = "";
    public string? Reference { get; set; }
    public string? Observation { get; set; }
    public long? NumeroRecu { get; set; }
    public string? StatutRecu { get; set; }
    public string? CreePar { get; set; }
}

public sealed class Solde
{
    public long TotalDu { get; set; }
    public long TotalPaye { get; set; }
    public long Reste { get; set; }
    public long FraisInscription { get; set; }
    public long MensualiteMensuelle { get; set; }
    public int MoisDus { get; set; }
    public string Detail { get; set; } = "";
    public bool EstAJour => Reste <= 0;
}

public sealed class FicheEleve
{
    public Eleve Eleve { get; set; } = new();
    public List<InscriptionDetail> Inscriptions { get; set; } = new();
    public List<CreneauDetail> Creneaux { get; set; } = new();
    public PresenceStat Presences { get; set; } = new();
    public List<PaiementLigne> Paiements { get; set; } = new();
    public Solde Solde { get; set; } = new();
    public long? PackMensuel { get; set; }
    public int SeancesPrevues { get; set; }

    public IEnumerable<InscriptionDetail> InscriptionsActives =>
        Inscriptions.Where(i => i.Statut == "Active");
}

public sealed class PaiementRecent
{
    public long PaiementId { get; set; }
    public long EleveId { get; set; }
    public string EleveNom { get; set; } = "";
    public string DatePaiement { get; set; } = "";
    public long Montant { get; set; }
    public string TypePaiement { get; set; } = "";
    public string? MoisConcerne { get; set; }
    public string ModePaiement { get; set; } = "";
    public string Statut { get; set; } = "";
    public long? NumeroRecu { get; set; }
}

public sealed class StatistiquesCentre
{
    public int ElevesActifs { get; set; }
    public int ElevesTotal { get; set; }
    public int GroupesActifs { get; set; }
    public int InscriptionsActives { get; set; }
    public int ProfesseursActifs { get; set; }
    public long EncaisseMois { get; set; }
    public long EncaisseAnnee { get; set; }
    public int PaiementsMois { get; set; }
    public string? AnneeLibelle { get; set; }
    public long? AnneeScolaireId { get; set; }
}

public sealed class FiltrePaiements
{
    /// <summary>Mois d'encaissement au format AAAA-MM.</summary>
    public string? Mois { get; set; }
    public string? Type { get; set; }
    public string? Mode { get; set; }
    public string? Recherche { get; set; }
    public bool InclureAnnules { get; set; } = true;
}

public sealed class PaiementListeItem
{
    public long PaiementId { get; set; }
    public long EleveId { get; set; }
    public string EleveNom { get; set; } = "";
    public string Matricule { get; set; } = "";
    public string DatePaiement { get; set; } = "";
    public string TypePaiement { get; set; } = "";
    public string? MoisConcerne { get; set; }
    public long Montant { get; set; }
    public string ModePaiement { get; set; } = "";
    public string? Reference { get; set; }
    public string Statut { get; set; } = "";
    public string? CreePar { get; set; }
    public long? RecuId { get; set; }
    public long? NumeroRecu { get; set; }
    public string? StatutRecu { get; set; }
    public long? AvoirNumero { get; set; }

    public bool EstValide => Statut == "Valide";
}

public sealed class TotauxPaiements
{
    public long TotalValide { get; set; }
    public int NbValide { get; set; }
    public long TotalAnnule { get; set; }
    public int NbAnnule { get; set; }
}

public sealed class EleveOption
{
    public long EleveId { get; set; }
    public string NomComplet { get; set; } = "";
    public string Matricule { get; set; } = "";
    public string? NomParent { get; set; }

    public override string ToString() => $"{NomComplet} ({Matricule})";
}

public sealed class PaiementRecu
{
    public long PaiementId { get; set; }
    public long? RecuId { get; set; }
    public long? Numero { get; set; }
    public string? TypeRecu { get; set; }
    public string DatePaiement { get; set; } = "";
    public string? DateRecu { get; set; }
    public string TypePaiement { get; set; } = "";
    public string? MoisConcerne { get; set; }
    public long Montant { get; set; }
    public string ModePaiement { get; set; } = "";
    public string? Reference { get; set; }
    public string? PayeurNom { get; set; }
    public string? Observation { get; set; }
    public string Statut { get; set; } = "";
    public string? AnnulePar { get; set; }
    public string? MotifAnnulation { get; set; }
    public string? DateAnnulation { get; set; }
    public long EleveId { get; set; }
    public string EleveNom { get; set; } = "";
    public string Matricule { get; set; } = "";
    public string? TelephoneParent { get; set; }
    public string AnneeLibelle { get; set; } = "";

    public Dictionary<string, string> Centre { get; set; } = new();
    public bool EstAnnule => Statut == "Annule";
}

public sealed class ResultatPaiement
{
    public long PaiementId { get; set; }
    public long RecuId { get; set; }
    public long Numero { get; set; }
}

public sealed class ResultatAvoir
{
    public long RecuId { get; set; }
    public long Numero { get; set; }
}
