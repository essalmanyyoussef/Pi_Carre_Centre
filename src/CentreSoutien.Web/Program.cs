using System.Security.Claims;
using CentreSoutien.Web.Components;
using CentreSoutien.Web.Data;
using CentreSoutien.Web.Data.Repositories;
using CentreSoutien.Web.Data.Sqlite;
using CentreSoutien.Web.Services;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using MudBlazor.Services;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddRazorComponents()
    .AddInteractiveServerComponents();

builder.Services.AddMudServices();
builder.Services.AddCascadingAuthenticationState();

builder.Services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme)
    .AddCookie(options =>
    {
        options.LoginPath = "/login";
        options.LogoutPath = "/auth/logout";
        options.AccessDeniedPath = "/acces-refuse";
        options.ExpireTimeSpan = TimeSpan.FromHours(10);
        options.SlidingExpiration = true;
        options.Cookie.Name = "CentreSoutien.Auth";
        options.Cookie.HttpOnly = true;
        options.Cookie.SameSite = SameSiteMode.Lax;
    });

builder.Services.AddAuthorization();

// --- Accès aux données : une seule implémentation, isolée dans Data/Sqlite ---
builder.Services.AddSingleton<SqliteConnectionFactory>();
builder.Services.AddSingleton<IDbConnectionFactory>(sp => sp.GetRequiredService<SqliteConnectionFactory>());
builder.Services.AddSingleton<INumerotationRecus, SqliteNumerotationRecus>();
builder.Services.AddSingleton<ISqlDialect>(_ => SqliteDialect.Instance);

builder.Services.AddScoped<UtilisateursRepository>();
builder.Services.AddScoped<ElevesRepository>();
builder.Services.AddScoped<PaiementsRepository>();
builder.Services.AddScoped<StatistiquesRepository>();
builder.Services.AddScoped<ParametresRepository>();
builder.Services.AddScoped<ComptesInitiaux>();
builder.Services.AddScoped<DonneesDemo>();

var app = builder.Build();

// --- Base de données : créée et mise à niveau au démarrage -------------------
using (var scope = app.Services.CreateScope())
{
    var services = scope.ServiceProvider;
    var journal = services.GetRequiredService<ILoggerFactory>().CreateLogger("CentreSoutien");
    var fabrique = services.GetRequiredService<IDbConnectionFactory>();

    InitialisationBase.Preparer(fabrique, journal);

    var avecDemo = args.Contains("--demo")
        || string.Equals(Environment.GetEnvironmentVariable("CENTRESOUTIEN_DEMO"), "1", StringComparison.Ordinal);

    if (avecDemo)
    {
        services.GetRequiredService<DonneesDemo>().Injecter();
    }

    services.GetRequiredService<ComptesInitiaux>().CreerSiVide();
}

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/erreur", createScopeForErrors: true);
    app.UseHsts();
}

app.UseAuthentication();
app.UseAuthorization();

// Un visiteur non connecté ne voit jamais l'application : il est renvoyé vers la connexion.
app.Use(async (contexte, suivant) =>
{
    var chemin = contexte.Request.Path.Value ?? "/";

    if (contexte.User.Identity?.IsAuthenticated != true && !EstPublic(chemin))
    {
        var retour = contexte.Request.Path + contexte.Request.QueryString;
        contexte.Response.Redirect("/login?retour=" + Uri.EscapeDataString(retour));
        return;
    }

    await suivant();
});

app.UseAntiforgery();

app.MapStaticAssets();

app.MapPost("/auth/login", async (HttpContext contexte, UtilisateursRepository utilisateurs,
    IDbConnectionFactory fabrique, ILoggerFactory journaux) =>
{
    var formulaire = contexte.Request.Form;
    var nom = (formulaire["utilisateur"].ToString() ?? "").Trim();
    var motDePasse = formulaire["motdepasse"].ToString() ?? "";
    var retour = formulaire["retour"].ToString();

    if (string.IsNullOrWhiteSpace(retour) || !retour.StartsWith('/') || retour.StartsWith("//"))
    {
        retour = "/";
    }

    var utilisateur = nom.Length == 0 ? null : utilisateurs.ParNom(nom);

    if (utilisateur is null || utilisateur.Actif != 1 ||
        !MotsDePasse.Verifier(motDePasse, utilisateur.MotDePasseHash, utilisateur.MotDePasseSel))
    {
        journaux.CreateLogger("Connexion").LogWarning("Échec de connexion pour « {Nom} ».", nom);
        return Results.Redirect("/login?erreur=1&retour=" + Uri.EscapeDataString(retour));
    }

    var claims = new List<Claim>
    {
        new(ClaimTypes.Name, utilisateur.NomUtilisateur),
        new(ClaimTypes.GivenName, utilisateur.NomComplet),
        new(ClaimTypes.Role, utilisateur.RoleUtilisateur)
    };

    if (utilisateur.ProfesseurId is not null)
    {
        claims.Add(new Claim("ProfesseurId", utilisateur.ProfesseurId.Value.ToString()));
    }

    var identite = new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme);

    await contexte.SignInAsync(CookieAuthenticationDefaults.AuthenticationScheme, new ClaimsPrincipal(identite),
        new AuthenticationProperties { IsPersistent = true, ExpiresUtc = DateTimeOffset.UtcNow.AddHours(10) });

    utilisateurs.EnregistrerConnexion(utilisateur.UtilisateurId);

    // La table Session porte le nom que le journal automatique enregistre.
    fabrique.DefinirUtilisateurSession(utilisateur.NomComplet);

    return Results.Redirect(retour);
}).DisableAntiforgery();

app.MapGet("/auth/logout", async (HttpContext contexte) =>
{
    await contexte.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
    return Results.Redirect("/login");
});

app.MapRazorComponents<App>()
    .AddInteractiveServerRenderMode();

app.Run();

static bool EstPublic(string chemin)
{
    // Fichiers statiques (css, js, polices, images) : jamais protégés par la connexion.
    var dernierSegment = chemin.Split('/', StringSplitOptions.RemoveEmptyEntries).LastOrDefault() ?? "";
    if (dernierSegment.Contains('.'))
    {
        return true;
    }

    return EstRoutePublique(chemin);
}

static bool EstRoutePublique(string chemin) =>
    chemin.StartsWith("/login", StringComparison.OrdinalIgnoreCase)
    || chemin.StartsWith("/auth", StringComparison.OrdinalIgnoreCase)
    || chemin.StartsWith("/_", StringComparison.Ordinal)
    || chemin.StartsWith("/css", StringComparison.OrdinalIgnoreCase)
    || chemin.StartsWith("/js", StringComparison.OrdinalIgnoreCase)
    || chemin.StartsWith("/fonts", StringComparison.OrdinalIgnoreCase)
    || chemin.StartsWith("/lib", StringComparison.OrdinalIgnoreCase)
    || chemin.StartsWith("/favicon", StringComparison.OrdinalIgnoreCase)
    || chemin.Equals("/acces-refuse", StringComparison.OrdinalIgnoreCase);
