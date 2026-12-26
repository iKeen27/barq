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
            "Protection" => ("SystemPropertiesProtection.exe",""),
            "AutoLogon" => ("https://learn.microsoft.com/sysinternals/downloads/autologon",""),
            "Network" => ("ms-settings:network-advancedsettings",""),
            "WinGet" => ("ms-windows-store://pdp/?ProductId=9NBLGGH4NNS1",""),
            "Updates" => ("ms-settings:windowsupdate",""),
            "History" => ("ms-settings:windowsupdate-history",""),
            "Advanced" => ("ms-settings:windowsupdate-options",""),
            "Defender" => ("windowsdefender://threat",""),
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

    // Runs an embedded script only. Callers pass checked identifiers, never text from the page.
    // Returns the exit code, or null when the administrator prompt was refused.
    private static async Task<int?> RunElevated(string resource, string before, string after)
    {
        using var input = typeof(SystemTools).Assembly.GetManifestResourceStream(resource) ?? throw new InvalidOperationException();
        var script = before + Compact(await new StreamReader(input).ReadToEndAsync()) + after;
        if (script.Contains('"') || script.Length > 32000) throw new InvalidOperationException();
        try
        {
            using var worker = Process.Start(new ProcessStartInfo(Path.Combine(SystemDir, @"WindowsPowerShell\v1.0\powershell.exe"))
            {
                WorkingDirectory = SystemDir, UseShellExecute = true, Verb = "runas", WindowStyle = ProcessWindowStyle.Hidden,
                Arguments = "-NoLogo -NoProfile -NonInteractive -Command \"" + script + "\""
            }) ?? throw new InvalidOperationException();
            await worker.WaitForExitAsync();
            return worker.ExitCode;
        }
        catch (Win32Exception ex) when (ex.NativeErrorCode == 1223) { return null; }
    }

    // Windows limits a command line to 32767 characters. Comments, indentation and account-only parts do not need to travel.
    // lab/Verify-RegistryTweaks.ps1 repeats this rule, so both run the same text.
    private static string Compact(string script) => string.Join("\n",
        System.Text.RegularExpressions.Regex.Replace(script, "#region account.*?#endregion account", "", System.Text.RegularExpressions.RegexOptions.Singleline)
            .Split('\n').Select(line => line.Trim()).Where(line => line.Length > 0 && line[0] != '#'));

    // The request carries tweak names and the state hashes the user reviewed.
    internal static async Task<bool> RunMachineTweaks(string mode, string items)
    {
        var sid = System.Security.Principal.WindowsIdentity.GetCurrent().User!.Value;
        return await RunElevated("Barq.RegistryTweaks.ps1", "& {\r\n",
            $"\r\n}} -Scope Machine -Action {mode} -Sid {sid} -Items '{items}'") != null;
    }

    internal static async Task<object> CleanMachine(string items)
    {
        var ticket = Convert.ToHexString(RandomNumberGenerator.GetBytes(16));
        var code = await RunElevated("Barq.CleanupEngine.ps1", "& {\r\n",
            $"\r\n}} -Scope Machine -Action Clean -Items '{items}' -Ticket {ticket}");
        if (code == null) return new { status = "Cancelled" };
        using var key = Microsoft.Win32.Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Barq");
        using var saved = System.Text.Json.JsonDocument.Parse(key?.GetValue("LastCleanup") as string ?? "{}");
        if (code != 0 || !saved.RootElement.TryGetProperty("ticket", out var owner) || owner.GetString() != ticket)
            throw new InvalidOperationException();
        return new { status = "Cleaned", items = saved.RootElement.GetProperty("items").Clone() };
    }

    // Reading the list of points needs an administrator, so this shows the last one Barq made and proved.
    internal static object RestorePointState()
    {
        var local = Microsoft.Win32.Registry.LocalMachine;
        using var clients = local.OpenSubKey(@"SOFTWARE\Microsoft\Windows NT\CurrentVersion\SPP\Clients");
        using var policy = local.OpenSubKey(@"SOFTWARE\Policies\Microsoft\Windows NT\SystemRestore");
        using var barq = local.OpenSubKey(@"SOFTWARE\Barq");
        var on = clients?.GetValue("{09F7EDC5-294E-4180-AF6A-FB0E6A0E9513}") is string[] { Length: > 0 };
        string? made = null;
        try
        {
            using var saved = System.Text.Json.JsonDocument.Parse(barq?.GetValue("LastRestorePoint") as string ?? "{}");
            if (saved.RootElement.TryGetProperty("time", out var time)) made = time.GetString();
        }
        catch (System.Text.Json.JsonException) { }
        return new { on, blocked = policy?.GetValue("DisableSR") is 1 || policy?.GetValue("DisableConfig") is 1, made };
    }

    internal static async Task<string> CreateRestorePoint()
    {
        var ticket = Convert.ToHexString(RandomNumberGenerator.GetBytes(16));
        var label = "Barq " + DateTime.Now.ToString("yyyy-MM-dd HH.mm.ss", System.Globalization.CultureInfo.InvariantCulture);
        var code = await RunElevated("Barq.RestorePoint.ps1", $"$ticket='{ticket}'; $label='{label}'\r\n", "");
        if (code != 0) return code switch { null => "Cancelled", 4 => "Policy", 5 => "NotKept", 6 => "Unsupported", 7 => "ServiceOff", _ => "Failed" };
        using var key = Microsoft.Win32.Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Barq");
        return key?.GetValue("LastRestorePoint") is string saved && saved.Contains(ticket, StringComparison.Ordinal) ? "Created" : "Failed";
    }

    internal static async Task<string> SetMachineStartup(string id, string to, string expected) =>
        await RunElevated("Barq.StartupEngine.ps1", "& {\r\n",
            $"\r\n}} -Scope Machine -Action Set -Id {id} -To {to} -Expected {expected}") switch { 0 => "Changed", null => "Cancelled", _ => "Failed" };

    internal static async Task<string> SetUpdateMode(string mode, string expected) =>
        await RunElevated("Barq.UpdateMode.ps1", "& {\r\n", $"\r\n}} -Action Set -To {mode} -Expected {expected}") switch { 0 => "Changed", null => "Cancelled", _ => "Failed" };

    internal static async Task<string> Repair(string id)
    {
        if (id is not ("NetRenew" or "NetReset" or "Sound" or "Printer" or "UpdateReset" or "Search" or "Clock")) throw new ArgumentException();
        return await RunElevated("Barq.RepairActions.ps1", $"$op='{id}'\r\n", "") switch
        {
            0 => "Fixed", 3 => "RestartNeeded", 8 => "ServiceOff", 9 => "RestartFirst", null => "Cancelled", _ => "Failed"
        };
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
