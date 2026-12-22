using System.Security.Cryptography;

namespace CentreSoutien.Web.Services;

/// <summary>PBKDF2-SHA256, 100 000 itérations. Le sel et l'empreinte sont stockés en base64.</summary>
public static class MotsDePasse
{
    private const int Iterations = 100_000;
    private const int TailleEmpreinte = 32;
    private const int TailleSel = 16;

    public static (string Empreinte, string Sel) Hacher(string motDePasse)
    {
        var sel = RandomNumberGenerator.GetBytes(TailleSel);
        var empreinte = Rfc2898DeriveBytes.Pbkdf2(motDePasse, sel, Iterations, HashAlgorithmName.SHA256, TailleEmpreinte);
        return (Convert.ToBase64String(empreinte), Convert.ToBase64String(sel));
    }

    public static bool Verifier(string motDePasse, string? empreinteBase64, string? selBase64)
    {
        if (string.IsNullOrEmpty(empreinteBase64) || string.IsNullOrEmpty(selBase64))
        {
            return false;
        }

        byte[] sel;
        byte[] attendu;
        try
        {
            sel = Convert.FromBase64String(selBase64);
            attendu = Convert.FromBase64String(empreinteBase64);
        }
        catch (FormatException)
        {
            return false;
        }

        var calcule = Rfc2898DeriveBytes.Pbkdf2(motDePasse, sel, Iterations, HashAlgorithmName.SHA256, attendu.Length);
        return CryptographicOperations.FixedTimeEquals(attendu, calcule);
    }
}
