using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace Barq;

internal static class LocalProfile
{
    private const string Source="https://raw.githubusercontent.com/ChrisTitusTech/powershell-profile/daa7ba227573de2a97739f15762f2ec231817925/Microsoft.PowerShell_profile.ps1";
    private const string Digest="E249C4F838B72FCAEA0742C1922B6542567B42AFCF11A9462D7BBC0F163E1ADE";
    private static string Hash(byte[] bytes) => Convert.ToHexString(SHA256.HashData(bytes));

    internal static string Extract(byte[] bytes)
    {
        if (Hash(bytes)!=Digest) throw new InvalidDataException();
        string source=Encoding.UTF8.GetString(bytes);
        var text = new StringBuilder("# Barq CTT local commands\n# "+Source+"\n");
        foreach (var name in new[]{"mkcd","ff","uptime","which","head","tail"})
        {
            var match=Regex.Match(source,@"^function "+name+@" \{.*?^\}",RegexOptions.Multiline | RegexOptions.Singleline);
            if (!match.Success) throw new InvalidDataException();
            text.Append(match.Value).Append('\n');
        }
        return text.ToString();
    }

    internal static async Task<string> Change(bool install)
    {
        var docs=Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);
        if (string.IsNullOrEmpty(docs)) return "Unsupported";
        var folder=Path.Combine(docs,"PowerShell");
        var profile=Path.Combine(folder,"Microsoft.PowerShell_profile.ps1");
        var stamp=Path.Combine(folder,"Barq-CTT.sha256");
        if (install)
        {
            if (!File.Exists(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),"PowerShell","7","pwsh.exe"))) return "Unsupported";
            if (File.Exists(profile) || File.Exists(stamp)) return "Conflict";
            using var client=new HttpClient(new HttpClientHandler{ AllowAutoRedirect=false });
            client.MaxResponseContentBufferSize=128*1024;
            var content=Encoding.UTF8.GetBytes(Extract(await client.GetByteArrayAsync(Source)));
            Directory.CreateDirectory(folder);
            var temp=Path.Combine(folder,Path.GetRandomFileName());
            using (var file=new FileStream(temp,FileMode.CreateNew,FileAccess.Write)) file.Write(content);
            if (Hash(File.ReadAllBytes(temp))!=Hash(content)) throw new InvalidDataException();
            using (var file=new FileStream(stamp,FileMode.CreateNew,FileAccess.Write)) file.Write(Encoding.ASCII.GetBytes(Hash(content)));
            try { File.Move(temp,profile); }
            catch { File.Move(stamp,temp+".sha256"); throw; }
            return Hash(File.ReadAllBytes(profile))==Hash(content) ? "Verified":"Failed";
        }
        if (!File.Exists(profile) || !File.Exists(stamp) || new FileInfo(profile).Length>131072 ||
            new FileInfo(stamp).Length!=64 || new FileInfo(profile).LinkTarget!=null ||
            !File.ReadAllText(profile).StartsWith("# Barq CTT local commands\n# "+Source+"\n",StringComparison.Ordinal) ||
            Hash(File.ReadAllBytes(profile))!=File.ReadAllText(stamp)) return "Conflict";
        var archive=profile+"."+Guid.NewGuid().ToString("N")+".disabled";
        File.Move(profile,archive);
        File.Move(stamp,archive+".sha256");
        return !File.Exists(profile) && File.Exists(archive) ? "Verified":"Failed";
    }
}
