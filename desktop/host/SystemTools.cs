using System.ComponentModel;
using System.Diagnostics;
using System.Security.Cryptography;
using System.Text;

namespace Barq;

internal static class SystemTools
{
    private static readonly string SystemDir = Environment.SystemDirectory;
    private static readonly Dictionary<string,string> Features = new()
    {
        ["Net35"]="NetFx3", ["Net4"]="NetFx4-AdvSrvs", ["HyperV"]="Microsoft-Hyper-V-All",
        ["Media"]="WindowsMediaPlayer", ["Play"]="DirectPlay", ["Nfs"]="ServicesForNFS-ClientOnly",
        ["Sandbox"]="Containers-DisposableClientVM", ["Wsl"]="Microsoft-Windows-Subsystem-Linux",
        ["VmPlatform"]="VirtualMachinePlatform"
    };
    private static readonly string[] Operations = ["F8On","F8Off","F8Restore","Daily","DailyRestore","Ssh","SshRestore",
        "Ntp","NtpRestore","UpdateRepair","Cache","Defer","Default","Disable","FeatureRestore",
        "ProfileAdd","ProfileRemove"];
    private static (string token,string[] ids,DateTime expires)? pending;

    internal static string[] Records()
    {
        using var key=Microsoft.Win32.Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Barq\SystemRecovery");
        string[] names=key?.GetValueNames() ?? [];
        return new Dictionary<string,string>
        {
            ["Features"]="FeatureRestore", ["Boot"]="F8Restore", ["Daily"]="DailyRestore",
            ["Ssh"]="SshRestore", ["Ntp"]="NtpRestore", ["Updates"]="Default"
        }.Where(pair=>names.Contains(pair.Key)).Select(pair=>pair.Value).ToArray();
    }

    internal static void Open(string? id)
    {
        (string file,string args) = id switch
        {
            "Computer" => ("mmc.exe","compmgmt.msc"),
            "Control" => ("control.exe",""),
            "Mouse" => ("control.exe","main.cpl"),
            "Connections" => ("control.exe","ncpa.cpl"),
            "PowerPanel" => ("control.exe","powercfg.cpl"),
            "Printers" => ("control.exe","printers"),
            "Programs" => ("control.exe","appwiz.cpl"),
            "Region" => ("control.exe","intl.cpl"),
            "Security" => ("control.exe","/name Microsoft.ActionCenter"),
            "Sound" => ("control.exe","mmsys.cpl"),
            "Properties" => ("SystemPropertiesAdvanced.exe",""),
            "Time" => ("control.exe","timedate.cpl"),
            "Firewall" => ("control.exe","firewall.cpl"),
            "Restore" => ("rstrui.exe",""),
            "AutoLogon" => ("https://learn.microsoft.com/sysinternals/downloads/autologon",""),
            "Network" => ("ms-settings:network-advancedsettings",""),
            "WinGet" => ("ms-windows-store://pdp/?ProductId=9NBLGGH4NNS1",""),
            "Updates" => ("ms-settings:windowsupdate",""),
            "History" => ("ms-settings:windowsupdate-history",""),
            "Advanced" => ("ms-settings:windowsupdate-options",""),
            "Optional" => ("OptionalFeatures.exe",""),
            _ => throw new ArgumentException()
        };
        var target = file.Contains(':') ? file : Path.Combine(SystemDir,file);
        using var process = Process.Start(new ProcessStartInfo(target,args) { UseShellExecute=true,WorkingDirectory=SystemDir });
    }

    internal static Task<object> Inspect(string[]? ids)
    {
        pending = null;
        if (ids == null || ids.Length is < 1 or > 9 || ids.Distinct().Count()!=ids.Length ||
            !(ids.All(Features.ContainsKey) || (ids.Length==1 && Operations.Contains(ids[0])))) throw new ArgumentException();
        var token = Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
        pending = (token,ids.ToArray(),DateTime.UtcNow.AddMinutes(4));
        return Task.FromResult<object>(new { token });
    }

    // Runs the embedded definitions only. The request carries tweak names and the state hashes the user reviewed.
    internal static async Task<bool> RunMachineTweaks(string mode, string items)
    {
        using var input = typeof(SystemTools).Assembly.GetManifestResourceStream("Barq.RegistryTweaks.ps1") ?? throw new InvalidOperationException();
        var body = await new StreamReader(input).ReadToEndAsync();
        var sid = System.Security.Principal.WindowsIdentity.GetCurrent().User!.Value;
        var script = "& {\r\n" + body + $"\r\n}} -Scope Machine -Action {mode} -Sid {sid} -Items '{items}'";
        if (script.Contains('"') || script.Length > 30000) throw new InvalidOperationException();
        try
        {
            using var worker = Process.Start(new ProcessStartInfo(Path.Combine(SystemDir, @"WindowsPowerShell\v1.0\powershell.exe"))
            {
                WorkingDirectory = SystemDir, UseShellExecute = true, Verb = "runas", WindowStyle = ProcessWindowStyle.Hidden,
                Arguments = "-NoLogo -NoProfile -NonInteractive -Command \"" + script + "\""
            }) ?? throw new InvalidOperationException();
            await worker.WaitForExitAsync();
            return true;
        }
        catch (Win32Exception ex) when (ex.NativeErrorCode == 1223) { return false; }
    }

    // Windows restarts the shell by itself. Start it only when that did not happen.
    internal static async Task RestartExplorer()
    {
        using var current = Process.GetCurrentProcess();
        var session = current.SessionId;
        foreach (var shell in Process.GetProcessesByName("explorer"))
            using (shell) if (shell.SessionId == session) shell.Kill();
        for (var i = 0; i < 10; i++)
        {
            await Task.Delay(500);
            var running = Process.GetProcessesByName("explorer");
            var found = running.Any(p => p.SessionId == session);
            foreach (var p in running) p.Dispose();
            if (found) return;
        }
        using (Process.Start(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe"))) { }
    }

    internal static async Task<string> RestartToFirmware()
    {
        try
        {
            using var worker = Process.Start(new ProcessStartInfo(Path.Combine(SystemDir, "shutdown.exe"), "/r /fw /t 5")
                { UseShellExecute = true, Verb = "runas", WindowStyle = ProcessWindowStyle.Hidden, WorkingDirectory = SystemDir })
                ?? throw new InvalidOperationException();
            await worker.WaitForExitAsync();
            return worker.ExitCode == 0 ? "FirmwareRestarting" : "FirmwareUnsupported";
        }
        catch (Win32Exception ex) when (ex.NativeErrorCode == 1223) { return "Cancelled"; }
    }

    internal static async Task<string> Run(string[]? ids,string? token)
    {
        var review = pending;
        pending = null;
        if (review is not { } check || check.expires < DateTime.UtcNow || check.token != token ||
            ids == null || !ids.SequenceEqual(check.ids)) throw new ArgumentException();
        if (ids[0] is "ProfileAdd" or "ProfileRemove") return await LocalProfile.Change(ids[0]=="ProfileAdd");
        var op = Features.ContainsKey(ids[0]) ? "Features" : ids[0];
        var names = op=="Features" ? string.Join(",",ids.Select(id=>Features[id])) : "";
        // Only compiled constants and mapped identifiers reach the inbox interpreter.
        var assembly = typeof(SystemTools).Assembly;
        using var input = assembly.GetManifestResourceStream("Barq.SystemActions.ps1") ?? throw new InvalidOperationException();
        var body = await new StreamReader(input).ReadToEndAsync();
        var script = $"$op='{op}'; $selection='{names}';\r\n" + body;
        if (script.Contains('"') || script.Length>30000) throw new InvalidOperationException();
        var start = new ProcessStartInfo(Path.Combine(SystemDir,@"WindowsPowerShell\v1.0\powershell.exe"))
        {
            WorkingDirectory=SystemDir, UseShellExecute=true, Verb="runas",
            Arguments="-NoLogo -NoProfile -Command \"" + script + "\""
        };
        try
        {
            using var worker = Process.Start(start) ?? throw new InvalidOperationException();
            await worker.WaitForExitAsync();
            return worker.ExitCode switch
            {
                0=>"Verified", 2=>"Cancelled", 3=>"Restart", 4=>"Unchanged",
                5 when op=="SshRestore"=>"SshReview",
                6 when op is "Cache" or "UpdateRepair"=>"ServiceReview",
                7 when op=="Cache"=>"CachePartial",
                _=>"Failed"
            };
        }
        catch (Win32Exception ex) when (ex.NativeErrorCode==1223) { return "Cancelled"; }
    }
}
