using Dapper;
using CentreSoutien.Web.Data.Repositories;

namespace CentreSoutien.Web.Data;

/// <summary>
/// Jeu de données de démonstration : quelques professeurs, salles, groupes,
/// élèves, séances, présences et paiements réalistes. Injecté uniquement au
/// premier lancement et uniquement sur demande (option --demo).
/// </summary>
public sealed class InscriptionGroupe
{
    public long GroupeId { get; set; }
    public long EleveId { get; set; }
}

public sealed class DonneesDemo
{
    private readonly IDbConnectionFactory _db;
    private readonly PaiementsRepository _paiements;
    private readonly ILogger<DonneesDemo> _journal;

    public DonneesDemo(IDbConnectionFactory db, PaiementsRepository paiements, ILogger<DonneesDemo> journal)
    {
        _db = db;
        _paiements = paiements;
        _journal = journal;
    }

    public void Injecter()
    {
        using var connexion = _db.Ouvrir();

        if (connexion.ExecuteScalar<long>("SELECT COUNT(*) FROM Eleve") > 0)
        {
            _journal.LogInformation("Données de démonstration déjà présentes : rien à injecter.");
            return;
        }

        // Le journal automatique lit la table Session : on y met l'utilisateur
        // qui injecte les données, sinon tout serait signé « systeme ».
        _db.DefinirUtilisateurSession("Administrateur");

        var anneeId = connexion.ExecuteScalar<long>(
            "SELECT AnneeScolaireId FROM AnneeScolaire WHERE EstActive = 1 LIMIT 1");

        // --- Professeurs -------------------------------------------------
        var professeurs = new[]
        {
            new { Nom = "Benali", Prenom = "Ahmed", Telephone = "0661-112233", Matricule = "PROF-001" },
            new { Nom = "El Idrissi", Prenom = "Salma", Telephone = "0662-223344", Matricule = "PROF-002" },
            new { Nom = "Tazi", Prenom = "Karim", Telephone = "0663-334455", Matricule = "PROF-003" }
        };

        var profIds = new Dictionary<string, long>();
        foreach (var professeur in professeurs)
        {
            profIds[professeur.Matricule] = connexion.ExecuteScalar<long>(
                @"INSERT INTO Professeur (Nom, Prenom, Telephone, Matricule, DateEmbauche, Actif)
                  VALUES (@Nom, @Prenom, @Telephone, @Matricule, '2023-09-01', 1)
                  RETURNING ProfesseurId", professeur);
        }

        // --- Salles ------------------------------------------------------
        var salles = new[]
        {
            new { Nom = "Salle 1", Capacite = 20, Etage = "Rez-de-chaussée" },
            new { Nom = "Salle 2", Capacite = 20, Etage = "1er étage" },
            new { Nom = "Salle 3", Capacite = 15, Etage = "1er étage" }
        };

        var salleIds = new Dictionary<string, long>();
        foreach (var salle in salles)
        {
            salleIds[salle.Nom] = connexion.ExecuteScalar<long>(
                @"INSERT INTO Salle (Nom, Capacite, Etage, Actif)
                  VALUES (@Nom, @Capacite, @Etage, 1)
                  RETURNING SalleId", salle);
        }

        // --- Groupes -----------------------------------------------------
        var groupeIds = new Dictionary<string, long>();

        long CreerGroupe(string code, string libelle, long niveauId, long? filiereId, long matiereId,
                         long professeurId, string salle, int capacite)
            => connexion.ExecuteScalar<long>(
                @"INSERT INTO Groupe (AnneeScolaireId, Code, Libelle, NiveauId, FiliereId, MatiereId,
                                      ProfesseurId, SalleId, CapaciteMax, DateOuverture, Actif)
                  VALUES (@anneeId, @code, @libelle, @niveauId, @filiereId, @matiereId,
                          @professeurId, @salleId, @capacite, '2026-09-15', 1)
                  RETURNING GroupeId",
                new
                {
                    anneeId, code, libelle, niveauId, filiereId, matiereId,
                    professeurId, salleId = salleIds[salle], capacite
                });

        groupeIds["2BAC-SM-MATH"] = CreerGroupe("2BAC-SM-MATH", "2ème bac SM – Mathématiques", 5, 6, 1, profIds["PROF-001"], "Salle 1", 20);
        groupeIds["2BAC-SM-PC"] = CreerGroupe("2BAC-SM-PC", "2ème bac SM – Physique-Chimie", 5, 6, 2, profIds["PROF-002"], "Salle 2", 20);
        groupeIds["1BAC-SE-MATH"] = CreerGroupe("1BAC-SE-MATH", "1ère bac SE – Mathématiques", 4, 4, 1, profIds["PROF-001"], "Salle 3", 18);
        groupeIds["TC-MATH"] = CreerGroupe("TC-MATH", "Tronc commun – Mathématiques", 3, 1, 1, profIds["PROF-003"], "Salle 1", 25);

        // --- Créneaux hebdomadaires (1 = lundi ... 7 = dimanche) ---------
        var creneaux = new[]
        {
            new { Code = "2BAC-SM-MATH", Jour = 1, Debut = "18:00", Fin = "20:00", Salle = "Salle 1", Prof = "PROF-001" },
            new { Code = "2BAC-SM-MATH", Jour = 3, Debut = "18:00", Fin = "20:00", Salle = "Salle 1", Prof = "PROF-001" },
            new { Code = "2BAC-SM-PC",   Jour = 2, Debut = "18:00", Fin = "20:00", Salle = "Salle 2", Prof = "PROF-002" },
            new { Code = "2BAC-SM-PC",   Jour = 6, Debut = "09:00", Fin = "11:00", Salle = "Salle 2", Prof = "PROF-002" },
            new { Code = "1BAC-SE-MATH", Jour = 1, Debut = "16:00", Fin = "18:00", Salle = "Salle 3", Prof = "PROF-001" },
            new { Code = "1BAC-SE-MATH", Jour = 4, Debut = "18:00", Fin = "20:00", Salle = "Salle 3", Prof = "PROF-001" },
            new { Code = "TC-MATH",      Jour = 3, Debut = "16:00", Fin = "18:00", Salle = "Salle 1", Prof = "PROF-003" },
            new { Code = "TC-MATH",      Jour = 6, Debut = "11:00", Fin = "13:00", Salle = "Salle 1", Prof = "PROF-003" }
        };

        foreach (var creneau in creneaux)
        {
            connexion.Execute(
                @"INSERT INTO GroupeCreneau (GroupeId, JourSemaine, HeureDebut, HeureFin)
                  VALUES (@groupeId, @jour, @debut, @fin)",
                new
                {
                    groupeId = groupeIds[creneau.Code],
                    jour = creneau.Jour,
                    debut = creneau.Debut,
                    fin = creneau.Fin
                });
        }

        // --- Élèves ------------------------------------------------------
        var eleves = new[]
        {
            new { Matricule = "CS-2026-0001", Nom = "El Amrani", Prenom = "Yassine", Sexe = "M", Naissance = "2008-03-14", Ecole = "Lycée Ibn Battouta", Niveau = "2ème bac", Parent = "Rachid El Amrani", Tel = "0661-234567" },
            new { Matricule = "CS-2026-0002", Nom = "Bennani", Prenom = "Salma", Sexe = "F", Naissance = "2008-07-02", Ecole = "Lycée Ibn Battouta", Niveau = "2ème bac", Parent = "Nadia Bennani", Tel = "0662-345678" },
            new { Matricule = "CS-2026-0003", Nom = "Chraibi", Prenom = "Omar", Sexe = "M", Naissance = "2009-01-21", Ecole = "Lycée Moulay Youssef", Niveau = "1ère bac", Parent = "Mustapha Chraibi", Tel = "0663-456789" },
            new { Matricule = "CS-2026-0004", Nom = "Fassi", Prenom = "Imane", Sexe = "F", Naissance = "2010-11-05", Ecole = "Collège Al Khawarizmi", Niveau = "Tronc commun", Parent = "Latifa Fassi", Tel = "0664-567890" },
            new { Matricule = "CS-2026-0005", Nom = "Ouazzani", Prenom = "Mehdi", Sexe = "M", Naissance = "2010-05-19", Ecole = "Collège Al Khawarizmi", Niveau = "Tronc commun", Parent = "Khalid Ouazzani", Tel = "0665-678901" },
            new { Matricule = "CS-2026-0006", Nom = "Zeroual", Prenom = "Nour El Houda", Sexe = "F", Naissance = "2009-09-30", Ecole = "Lycée Moulay Youssef", Niveau = "1ère bac", Parent = "Samira Zeroual", Tel = "0666-789012" }
        };

        var eleveIds = new Dictionary<string, long>();
        foreach (var eleve in eleves)
        {
            eleveIds[eleve.Matricule] = connexion.ExecuteScalar<long>(
                @"INSERT INTO Eleve (Matricule, Nom, Prenom, Sexe, DateNaissance, Ecole, NiveauScolaire,
                                     NomParent, TelephoneParent, Actif, DateCreation)
                  VALUES (@Matricule, @Nom, @Prenom, @Sexe, @Naissance, @Ecole, @Niveau,
                          @Parent, @Tel, 1, '2026-09-05 10:00:00')
                  RETURNING EleveId", eleve);
        }

        // --- Inscriptions ------------------------------------------------
        var inscriptions = new[]
        {
            new { Matricule = "CS-2026-0001", Code = "2BAC-SM-MATH", Frais = 20000L, Date = "2026-09-10" },
            new { Matricule = "CS-2026-0001", Code = "2BAC-SM-PC",   Frais = 0L,     Date = "2026-09-10" },
            new { Matricule = "CS-2026-0002", Code = "2BAC-SM-MATH", Frais = 20000L, Date = "2026-09-12" },
            new { Matricule = "CS-2026-0002", Code = "2BAC-SM-PC",   Frais = 0L,     Date = "2026-09-12" },
            new { Matricule = "CS-2026-0003", Code = "1BAC-SE-MATH", Frais = 20000L, Date = "2026-09-14" },
            new { Matricule = "CS-2026-0004", Code = "TC-MATH",      Frais = 20000L, Date = "2026-09-15" },
            new { Matricule = "CS-2026-0005", Code = "TC-MATH",      Frais = 0L,     Date = "2026-09-18" },
            new { Matricule = "CS-2026-0006", Code = "1BAC-SE-MATH", Frais = 20000L, Date = "2026-09-20" }
        };

        foreach (var inscription in inscriptions)
        {
            connexion.Execute(
                @"INSERT INTO Inscription (AnneeScolaireId, EleveId, GroupeId, DateInscription, DateDebut,
                                           FraisInscription, Statut, CreeLe, CreePar)
                  VALUES (@anneeId, @eleveId, @groupeId, @date, @date, @frais, 'Active',
                          @date || ' 10:00:00', 'Secrétaire')",
                new
                {
                    anneeId,
                    eleveId = eleveIds[inscription.Matricule],
                    groupeId = groupeIds[inscription.Code],
                    date = inscription.Date,
                    frais = inscription.Frais
                });
        }

        // --- Séances des trois dernières semaines -------------------------
        var seances = new List<(long SeanceId, long GroupeId)>();

        foreach (var creneau in creneaux)
        {
            var groupeId = groupeIds[creneau.Code];

            for (var semaine = 1; semaine <= 3; semaine++)
            {
                var date = DerniereOccurrence(creneau.Jour, semaine);
                if (date is null)
                {
                    continue;
                }

                var seanceId = connexion.ExecuteScalar<long>(
                    @"INSERT INTO Seance (GroupeId, DateSeance, HeureDebut, HeureFin, SalleId, ProfesseurId,
                                          Statut, CreeLe, CreePar)
                      VALUES (@groupeId, @date, @debut, @fin, @salleId, @professeurId, 'Tenue',
                              @date || ' 08:00:00', 'Secrétaire')
                      RETURNING SeanceId",
                    new
                    {
                        groupeId,
                        date = date.Value.ToString("yyyy-MM-dd"),
                        debut = creneau.Debut,
                        fin = creneau.Fin,
                        salleId = salleIds[creneau.Salle],
                        professeurId = profIds[creneau.Prof]
                    });

                seances.Add((seanceId, groupeId));
            }
        }

        // --- Présences ---------------------------------------------------
        var inscriptionsParGroupe = connexion.Query<InscriptionGroupe>(
            "SELECT GroupeId, EleveId FROM Inscription WHERE Statut = 'Active'").ToList();

        foreach (var (seanceId, groupeId) in seances)
        {
            foreach (var inscription in inscriptionsParGroupe.Where(i => i.GroupeId == groupeId))
            {
                var graine = (int)((seanceId * 7 + inscription.EleveId * 13) % 10);
                var etat = graine switch
                {
                    0 or 1 => "Absent",
                    2 => "Retard",
                    3 => "Justifie",
                    _ => "Present"
                };

                connexion.Execute(
                    @"INSERT OR IGNORE INTO Presence (SeanceId, EleveId, Etat, HeureArrivee, DateSaisie, SaisiPar)
                      VALUES (@seanceId, @eleveId, @etat, @heureArrivee, @saisieLe, 'Secrétaire')",
                    new
                    {
                        seanceId,
                        eleveId = inscription.EleveId,
                        etat,
                        heureArrivee = etat == "Retard" ? "18:10" : null,
                        saisieLe = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
                    });
            }
        }

        _journal.LogInformation("Données de démonstration injectées : {Eleves} élèves, {Groupes} groupes, {Seances} séances.",
            eleves.Length, groupeIds.Count, seances.Count);

        // --- Paiements (passent par le dépôt : reçus numérotés) ----------
        ResultatPaiement Payer(string matricule, string type, string? mois, string date, long montant, string mode, string? reference = null)
            => _paiements.CreerPaiementAvecRecu(new SaisiePaiement
            {
                AnneeScolaireId = anneeId,
                EleveId = eleveIds[matricule],
                TypePaiement = type,
                MoisConcerne = mois,
                DatePaiement = date,
                Montant = montant,
                ModePaiement = mode,
                Reference = reference,
                PayeurNom = eleves.First(e => e.Matricule == matricule).Parent,
                Utilisateur = "Administrateur"
            });

        Payer("CS-2026-0001", "FraisInscription", null, "2026-09-10 10:15:00", 20000, "Espece");
        Payer("CS-2026-0001", "Mensualite", "2026-10-01", "2026-10-05 17:30:00", 60000, "Espece");
        Payer("CS-2026-0001", "Mensualite", "2026-11-01", "2026-11-06 18:05:00", 60000, "Espece");
        Payer("CS-2026-0001", "Mensualite", "2026-12-01", "2026-12-08 18:10:00", 60000, "Virement", "VIR-2026-118");

        Payer("CS-2026-0002", "Mensualite", "2026-10-01", "2026-10-07 16:40:00", 60000, "Espece");
        Payer("CS-2026-0002", "Mensualite", "2026-11-01", "2026-11-09 17:15:00", 60000, "Espece");

        Payer("CS-2026-0003", "Mensualite", "2026-10-01", "2026-10-06 17:00:00", 30000, "Espece");
        Payer("CS-2026-0003", "Mensualite", "2026-11-01", "2026-11-10 17:20:00", 30000, "Cheque", "CHQ-445120");

        Payer("CS-2026-0004", "Mensualite", "2026-10-01", "2026-10-08 16:50:00", 30000, "Espece");
        var paiementErreur = Payer("CS-2026-0004", "Mensualite", "2026-11-01", "2026-11-11 17:05:00", 30000, "Espece");

        Payer("CS-2026-0006", "Mensualite", "2026-12-01", "2026-12-09 18:30:00", 120000, "Espece");

        // Une erreur de saisie se corrige par un avoir, jamais par une suppression.
        _paiements.AnnulerPaiement(paiementErreur.PaiementId, "Montant saisi par erreur (doublon du mois d'octobre)", "Administrateur");

        _journal.LogInformation("Paiements de démonstration créés, dont un annulé par avoir.");
    }

    /// <summary>La n-ième occurrence la plus récente d'un jour de semaine, avant aujourd'hui.</summary>
    private static DateTime? DerniereOccurrence(int jourSemaine, int n)
    {
        var cible = jourSemaine == 7 ? DayOfWeek.Sunday : (DayOfWeek)jourSemaine;
        var date = DateTime.Today.AddDays(-1);

        while (date.DayOfWeek != cible)
        {
            date = date.AddDays(-1);
        }

        var resultat = date.AddDays(-7 * (n - 1));
        return resultat <= DateTime.Today ? resultat : null;
    }
}
