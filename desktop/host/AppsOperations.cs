using System.ComponentModel;
using System.Diagnostics;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Barq;

internal sealed partial class AppsOperations
{
    private readonly string package = Path.Combine(AppContext.BaseDirectory, "windows");
    private static readonly string PowerShell = Path.Combine(Environment.SystemDirectory, "WindowsPowerShell", "v1.0", "powershell.exe");
    public string DataRoot { get; } = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Barq");
    public string Language
    {
        get
        {
            try
            {
                var file = new FileInfo(Path.Combine(DataRoot, "language.txt"));
                if (file.Exists && file.Length <= 8 && File.ReadAllText(file.FullName).Trim() == "ar") return "ar";
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
            return "en";
        }
    }

    private string ContactFile => Path.Combine(DataRoot, "contact.txt");
    // Optional single line the technician prints on the client report.
    private string Contact
    {
        get
        {
            try
            {
                var file = new FileInfo(ContactFile);
                if (file.Exists && file.Length <= 512) return ContactText(File.ReadAllText(file.FullName));
            }
            catch (Exception error) when (error is IOException or UnauthorizedAccessException or ArgumentException) { }
            return "";
        }
    }
    private static string ContactText(string? value)
    {
        var text = (value ?? "").Trim();
        return text.Length <= 80 && !text.Any(char.IsControl) ? text : throw new ArgumentException();
    }
    private static readonly string Version = typeof(AppsOperations).Assembly.GetName().Version!.ToString(3);

    public async Task<object?> DispatchAsync(BridgeRequest request, IWin32Window owner)
    {
        if (request.Action is "visitReceipt" or "reportPreview" or "reportSave" or "reportPdf")
            return await Handoff(request, owner);
        if (request.Action == "tweakCancelled")
        {
            foreach (var id in (request.Ids ?? [TweakId(request.Value)]).Select(TweakId).Distinct())
                outcomes.Add(new { id, status = "TweakCancelled" });
            return null;
        }
        object? result = null;
        try
        {
            result = await DispatchCoreAsync(request, owner);
            if (request.Action is "package" or "retry" && result is JsonElement run)
            {
                runs.Add(run);
                if (!run.GetProperty("started").GetBoolean()) throw new InvalidOperationException();
                return new { started = true };
            }
            return result;
        }
        finally { RecordOutcome(request, result); }
    }

    private async Task<object?> DispatchCoreAsync(BridgeRequest request, IWin32Window owner)
    {
        switch (request.Action)
        {
            case "ownerLink":
                OpenExternal(Links.Get(request.Value));
                return null;
            case "benchmarkSource":
                OpenExternal(request.Value switch
                {
                    "tech" => "https://www.techspot.com/article/2123-nvidia-reflex-rtx/",
                    "cb" => "https://www.computerbase.de/artikel/grafikkarten/nvidia-reflex-analyzer-test.74007/seite-2",
                    "epic" => "https://store.epicgames.com/news/fortnite-performance-mode-boosts-pc-fps?lang=bg",
                    "cs" => "https://github.com/9Erza/CS2-Optimization-Guide",
                    "gamestar" => "https://www.gamestar.de/artikel/nvidia-reflex-test%2C3369690.html",
                    "asif" => "https://mypcbottleneck.com/hardware-accelerated-gpu-scheduling/",
                    _ => throw new ArgumentException()
                });
                return null;
            case "visitOpen": case "visitCapture": case "visitCompare": case "visitFolder": case "visitInspect":
            case "visitEvidence": case "obsPreview": case "obsPrepare": case "obsFolder":
                return await VisitOperation(request, owner);
            case "systemPanel":
                SystemTools.Open(request.Value);
                return null;
            case "systemHistory": return await InvokeScriptAsync("DesktopHistory.ps1");
            case "systemFeatures": return await InvokeScriptAsync("DesktopRepair.ps1", "-Action", "Features");
            case "systemRecords": return SystemTools.Records();
            case "systemGuide":
                if (request.Value is not ("Config" or "Updates")) throw new ArgumentException();
                using (var dialog = new SaveFileDialog {
                    Filter="Text (*.txt)|*.txt", DefaultExt="txt", OverwritePrompt=false,
                    FileName=$"Barq-{request.Value}-{DateTime.Now:yyyyMMdd-HHmmss}.txt"
                })
                {
                    if (dialog.ShowDialog(owner)!=DialogResult.OK) return "Cancelled";
                    if (!string.Equals(Path.GetExtension(dialog.FileName),".txt",StringComparison.OrdinalIgnoreCase))
                        throw new ArgumentException();
                    if (File.Exists(dialog.FileName)) return "GuideExists";
                    var guide=(await InvokeScriptAsync("DesktopRecoveryGuide.ps1","-Section",request.Value)).GetString();
                    if (string.IsNullOrWhiteSpace(guide)) throw new InvalidDataException();
                    var bytes=Encoding.UTF8.GetPreamble().Concat(Encoding.UTF8.GetBytes(guide)).ToArray();
                    using var file=new FileStream(dialog.FileName,FileMode.CreateNew,FileAccess.ReadWrite,FileShare.None);
                    await file.WriteAsync(bytes);
                    file.Flush(true);
                    file.Position=0;
                    var check=new byte[bytes.Length];
                    await file.ReadExactlyAsync(check);
                    if (!bytes.SequenceEqual(check)) throw new IOException();
                    return "GuideSaved";
                }
            case "systemInspect": return await SystemTools.Inspect(request.Ids);
            case "systemRun": return await SystemTools.Run(request.Ids, request.Value);
            case "bootstrap":
                using (var stream = typeof(AppsOperations).Assembly.GetManifestResourceStream("Barq.Catalog.json"))
                {
                    // Direct developer builds without the packaging step keep the original provider.
                    if (stream == null) return new { language = Language, version = Version, contact = Contact, catalog = await InvokeAsync("Catalog") };
                    using var catalog = JsonDocument.Parse(stream);
                    return new { language = Language, version = Version, contact = Contact, catalog = catalog.RootElement.Clone() };
                }
            case "language":
                if (request.Value is not ("ar" or "en")) throw new ArgumentException();
                Directory.CreateDirectory(DataRoot);
                File.WriteAllText(Path.Combine(DataRoot, "language.txt"), request.Value);
                return request.Value;
            case "contact":
                var contact = ContactText(request.Value);
                Directory.CreateDirectory(DataRoot);
                File.WriteAllText(ContactFile, contact);
                return contact;
            case "readiness": return await InvokeAsync("Readiness");
            case "runStatus": return await InvokeAsync("RunStatus");
            case "dnsList": return await InvokeScriptAsync("DesktopDns.ps1", "-Action", "List");
            case "dnsInspect":
            case "dnsApply":
            case "dnsRestore":
                if (!Guid.TryParseExact(request.Value, "D", out var adapter) || request.Ids is not { Length: > 0 } dns ||
                    dns[0] is not ("IPv4" or "IPv6")) throw new ArgumentException();
                var arguments = new List<string> { "-Adapter", adapter.ToString("D"), "-Family", dns[0], "-Action" };
                if (request.Action == "dnsInspect") arguments.Add("Inspect");
                else
                {
                    bool apply = request.Action == "dnsApply";
                    if (dns.Length != (apply ? 3 : 2)) throw new ArgumentException();
                    arguments.AddRange([apply ? "Apply" : "Restore", "-Expected", TweakToken(dns[1])]);
                    if (apply)
                    {
                        if (dns[2] != "auto" && !Matches(dns[2], "^[0-9A-Fa-f:.,]{1,512}$")) throw new ArgumentException();
                        arguments.AddRange(["-Servers", dns[2]]);
                    }
                }
                return await InvokeScriptAsync("DesktopDns.ps1", arguments.ToArray());
            case "tweaksCatalog": return await InvokeScriptAsync("DesktopTweaks.ps1", "-Action", "Catalog");
            case "tweakRecoverySelection": return await InvokeScriptAsync("DesktopTweaks.ps1", "-Action", "RecoverySelection");
            case "tweakStates":
                return request.Ids == null ? await InvokeScriptAsync("DesktopTweaks.ps1", "-Action", "States") : await TweakStates(request.Ids);
            case "tweakGroup": return await TweakGroup(request);
            case "appsRemove":
                return await InvokeScriptAsync("DesktopAppRemoval.ps1", "-Names", PackageIds(request));
            case "healthRead": return await InvokeScriptAsync("DesktopHealth.ps1");
            case "explorerRestart":
                await SystemTools.RestartExplorer();
                return null;
            case "firmwareRestart": return await SystemTools.RestartToFirmware();
            case "tweakInspect": return await InvokeScriptAsync("DesktopTweaks.ps1", "-Action", "Inspect", "-Id", TweakId(request.Value));
            case "appReviewConfirm":
                if (request.Ids is not [var reviewToken]) throw new ArgumentException();
                return await InvokeScriptAsync("DesktopAppReview.ps1", "-Action", "Confirm",
                    "-Id", TweakId(request.Value), "-Expected", TweakToken(reviewToken));
            case "tweakOpenSettings":
                OpenTweakSettings(request.Value);
                if (request.Ids is [var target])
                    outcomes.Add(new { id = TweakId(target), status = "ReceiptHandoff" });
                return null;
            case "tweakApply":
                if (request.Ids is not [var applyToken, var choice] || !Matches(choice, "^[a-zA-Z0-9]{1,24}$")) throw new ArgumentException();
                return await InvokeScriptAsync("DesktopTweaks.ps1", "-Action", "Apply", "-Id", TweakId(request.Value), "-Expected", TweakToken(applyToken), "-Choice", choice);
            case "tweakRestore":
                if (request.Ids is not [var restoreToken]) throw new ArgumentException();
                return await InvokeScriptAsync("DesktopTweaks.ps1", "-Action", "Restore", "-Id", TweakId(request.Value), "-Expected", TweakToken(restoreToken));
            case "tweakClassic":
                var classic = PowerShellStart("Start-Barq.ps1", hidden: false);
                classic.ArgumentList.Add("-InitialTweak");
                classic.ArgumentList.Add(TweakId(request.Value));
                using (Process.Start(classic)) { }
                outcomes.Add(new { id = request.Value, status = "ReceiptHandoff" });
                return null;
            case "openList":
                return await InvokeAsync("ReadList", "-Path", PickList(owner, save: false));
            case "saveList":
                return await InvokeAsync("SaveList", "-Selection", PackageIds(request), "-Path", PickList(owner, save: true));
            case "package":
                if (request.Value is not ("Check" or "Install" or "Uninstall" or "InstallBatch")) throw new ArgumentException();
                return await InvokeAsync("StartRun", "-Operation", request.Value, "-Selection", PackageIds(request));
            case "upgradeAll": return await InvokeAsync("UpgradeAll");
            case "retry":
                if (!Guid.TryParseExact(request.Value, "N", out var runId)) throw new ArgumentException();
                return await InvokeAsync("StartRun", "-Operation", "Retry", "-RunId", runId.ToString("N"), "-Selection", PackageIds(request));
            case "tool":
                if (request.Value is not ("Verify" or "Run" or "OpenPage" or "OpenGuide")) throw new ArgumentException();
                var tool = PackageIds(request);
                if (request.Value == "Run" && tool is "Autoruns" or "ProcessExplorer")
                {
                    var fileName = tool == "Autoruns" ? "Autoruns64.exe" : "procexp64.exe";
                    using var dialog = new OpenFileDialog { Filter = $"{fileName}|{fileName}", CheckFileExists = true };
                    if (dialog.ShowDialog(owner) != DialogResult.OK) throw new OperationCanceledException();
                    return await InvokeAsync("Tool", "-Operation", request.Value, "-Selection", tool, "-Path", dialog.FileName);
                }
                return await InvokeAsync("Tool", "-Operation", request.Value, "-Selection", tool);
            case "installedApps": OpenExternal("ms-settings:appsfeatures"); return null;
            case "installerHelp": OpenExternal("https://learn.microsoft.com/windows/package-manager/winget/"); return null;
            case "cleanScan": return await InvokeScriptAsync("CleanupEngine.ps1");
            case "cleanRun":
                if (request.Ids is not [{ } cleanTarget] || !AccountCleanup.Contains(cleanTarget)) throw new ArgumentException();
                return await InvokeScriptAsync("CleanupEngine.ps1", "-Action", "Clean", "-Items", cleanTarget);
            case "cleanRunMachine":
                if (request.Ids is not { Length: > 0 } wanted || wanted.Distinct().Count() != wanted.Length || !wanted.All(MachineCleanup.Contains))
                    throw new ArgumentException();
                return await SystemTools.CleanMachine(string.Join(',', wanted));
            case "driveSpace":
                var drive = new DriveInfo(Path.GetPathRoot(Environment.SystemDirectory)!);
                return new { name = drive.Name, free = drive.AvailableFreeSpace, total = drive.TotalSize,
                    old = Directory.Exists(Path.Combine(drive.Name, "Windows.old")) };
            case "memoryRead": return await Task.Run(MemoryUse.Read);
            case "memoryClose": return await Task.Run(() => MemoryUse.Close(request.Value));
            case "startupList": return await InvokeScriptAsync("StartupEngine.ps1");
            case "startupSet":
                if (request.Ids is not [("Account" or "Machine") and var startupScope, var entry, ("On" or "Off") and var to] ||
                    !Matches(entry, "^[A-F0-9]{24}$") || !Matches(request.Value, "^(absent|[A-F0-9]{2,64}|(absent|[0-9]{1,10})(,(absent|[0-9]{1,10})){2})$"))
                    throw new ArgumentException();
                // A comma would become a list inside the elevated command. Store apps never need that scope.
                if (startupScope == "Machine")
                {
                    if (request.Value!.Contains(',')) throw new ArgumentException();
                    return new { status = await SystemTools.SetMachineStartup(entry, to, request.Value!) };
                }
                await InvokeScriptAsync("StartupEngine.ps1", "-Action", "Set", "-Id", entry, "-To", to, "-Expected", request.Value!);
                return new { status = "Changed" };
            case "restorePointState": return SystemTools.RestorePointState();
            case "restorePointRun": return await SystemTools.CreateRestorePoint();
            case "updateState": return await InvokeScriptAsync("UpdateMode.ps1");
            case "updateSet":
                if (request.Ids is not [("On" or "Safe" or "Off" or "Original") and var updateMode] || !Matches(request.Value, "^[A-F0-9]{64}$"))
                    throw new ArgumentException();
                return new { status = await SystemTools.SetUpdateMode(updateMode, request.Value!) };
            case "repairRun":
                if (request.Value == "Store") { using (Process.Start(Path.Combine(Environment.SystemDirectory, "wsreset.exe"))) { } return "Opened"; }
                if (request.Value == "Installer")
                {
                    await InvokeScriptAsync("DesktopRepair.ps1", "-Action", "Installer");
                    return "Fixed";
                }
                // The current addresses are kept in the account folder before Windows forgets them.
                if (request.Value == "NetReset") await InvokeScriptAsync("DesktopRepair.ps1", "-Action", "SaveNetwork");
                return await SystemTools.Repair(request.Value ?? "");
            case "maintRepair":
                var repairStatus = StartWindowsRepair(request.Value);
                RecordActivity([request.Value!], repairStatus);
                return new { status = repairStatus };
            case "legacy":
                using (Process.Start(PowerShellStart("Start-Barq.ps1", hidden: false))) { }
                return null;
            default: throw new ArgumentException();
        }
    }

    private static readonly string[] AccountCleanup = ["Temp", "Edge", "Chrome", "Brave", "Firefox", "Discord", "Teams", "Spotify", "Shaders", "CrashDumps", "RecycleBin"];
    private static readonly string[] MachineCleanup = ["WindowsTemp", "Delivery", "SystemDumps", "Components"];
    private static bool Matches(string? value, string pattern) => value is not null && Regex.IsMatch(value, pattern);
    private static string TweakId(string? value) => Matches(value, "^[A-Za-z][A-Za-z0-9]{0,31}$") ? value! : throw new ArgumentException();
    private static string TweakToken(string? value) => Matches(value, "^[A-F0-9]{64}$") ? value! : throw new ArgumentException();

    private static string PackageIds(BridgeRequest request)
    {
        if (request.Ids is not { Length: > 0 and <= 200 } || request.Ids.Any(id =>
            string.IsNullOrEmpty(id) || id.Length > 90 || id.Any(c => !char.IsAsciiLetterOrDigit(c) && c is not ('.' or '_' or '-' or '+'))))
            throw new ArgumentException();
        return string.Join(',', request.Ids);
    }

    private Task<JsonElement> TweakStates(IEnumerable<string> ids) =>
        InvokeScriptAsync("DesktopTweaks.ps1", "-Action", "States", "-Items", string.Join(',', ids.Select(TweakId)));

    // One administrator prompt covers every device tweak in the group. Results come from a fresh read, not the exit code.
    private async Task<object> TweakGroup(BridgeRequest request)
    {
        if (request.Value?.Split(':') is not [("Machine" or "Account") and var scope, ("Apply" or "Restore") and var mode] ||
            request.Ids is not { Length: > 0 and <= 90 } items || items.Any(item => !Matches(item, "^[A-Za-z][A-Za-z0-9]{0,31}:[A-F0-9]{64}$")))
            throw new ArgumentException();
        var joined = string.Join(',', items);
        var ids = items.Select(item => item.Split(':')[0]).ToArray();
        if (ids.Distinct().Count() != ids.Length) throw new ArgumentException();
        var cancelled = false;
        if (scope == "Machine") cancelled = !await SystemTools.RunMachineTweaks(mode, joined);
        else await InvokeScriptAsync("DesktopTweaks.ps1", "-Action", "Group", "-Mode", mode, "-Items", joined);
        var states = await TweakStates(ids);
        var results = ids.ToDictionary(id => id, id =>
        {
            var state = states.GetProperty(id);
            var saved = state.GetProperty("hasRecovery").ValueKind == JsonValueKind.True;
            var done = mode == "Apply" ? saved && state.GetProperty("current").GetString() == "TweakStateOn" : !saved;
            return done ? mode == "Apply" ? "ExplorerApplied" : "ExplorerRestored" : cancelled ? "TweakCancelled" : "TweakError";
        });
        foreach (var (id, status) in results) outcomes.Add(new { id, status });
        return new { results, states };
    }

    private string PickList(IWin32Window owner, bool save)
    {
        var filter = Language == "ar" ? "قائمة تطبيقات Barq|*.barq-apps.json" : "Barq app list|*.barq-apps.json";
        using FileDialog dialog = save
            ? new SaveFileDialog { DefaultExt = "barq-apps.json", FileName = "My Windows apps.barq-apps.json", OverwritePrompt = false }
            : new OpenFileDialog { CheckFileExists = true };
        dialog.Filter = filter;
        if (dialog.ShowDialog(owner) != DialogResult.OK) throw new OperationCanceledException();
        return dialog.FileName;
    }

    private static string StartWindowsRepair(string? operation)
    {
        var system = Environment.SystemDirectory;
        var cmd = Path.Combine(system, "cmd.exe");
        var dism = Path.Combine(system, "dism.exe");
        var sfc = Path.Combine(system, "sfc.exe");
        var arguments = operation switch
        {
            "RepairWindows" => $"/d /k \"\"{dism}\" /Online /Cleanup-Image /RestoreHealth && \"{sfc}\" /scannow\"",
            "ScanWindowsImage" => $"/d /k \"\"{dism}\" /Online /Cleanup-Image /ScanHealth\"",
            "WindowsIntegrity" => $"/d /k \"\"{sfc}\" /verifyonly\"",
            "DiskScan" => $"/d /k \"\"{Path.Combine(system, "chkdsk.exe")}\" {Path.GetPathRoot(system)![..2]} /scan\"",
            _ => throw new ArgumentException()
        };
        try
        {
            using var process = Process.Start(new ProcessStartInfo(cmd)
            {
                Arguments = arguments,
                WorkingDirectory = system,
                UseShellExecute = true,
                Verb = "runas"
            });
            return operation + "Started";
        }
        catch (Win32Exception error) when (error.NativeErrorCode == 1223)
        {
            return operation + "Cancelled";
        }
    }

    private static void OpenExternal(string target)
    {
        using var process = Process.Start(new ProcessStartInfo(target) { UseShellExecute = true });
    }

    private void OpenTweakSettings(string? page, string? ageDays = null)
    {
        if (page == "TempPreview")
        {
            var preview = PowerShellStart(@"cleanup-preview\Start-CleanupPreview.ps1", hidden: false);
            preview.ArgumentList.Add("-Language");
            preview.ArgumentList.Add(Language);
            if (ageDays != null)
            {
                preview.ArgumentList.Add("-MinimumAgeDays");
                preview.ArgumentList.Add(ageDays);
            }
            using (Process.Start(preview)) { }
            return;
        }
        if (page == "Explorer")
        {
            var explorer = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe");
            using var process = Process.Start(new ProcessStartInfo(explorer) { UseShellExecute = true });
            return;
        }

        if (page == "Services")
        {
            using var process = Process.Start(Path.Combine(Environment.SystemDirectory, "mmc.exe"),
                "\"" + Path.Combine(Environment.SystemDirectory, "services.msc") + "\"");
            return;
        }

        if (page is "IndexingOptions" or "FolderOptions")
        {
            var panel = page == "IndexingOptions" ? "Microsoft.IndexingOptions" : "Microsoft.FolderOptions";
            using var process = Process.Start(Path.Combine(Environment.SystemDirectory, "control.exe"), "/name " + panel);
            return;
        }

        var target = page switch
        {
            "ShutUpPublisher" => "https://www.oo-software.com/en/shutup10",
            "ClockSettings" => "ms-settings:dateandtime",
            "StorageOverview" => "ms-settings:storagesense",
            "NetworkOverview" => "ms-settings:network-status",
            "NotificationSettings" => "ms-settings:notifications",
            "SystemProtection" => Path.Combine(Environment.SystemDirectory, "SystemPropertiesProtection.exe"),
            "Encryption" => "ms-settings:deviceencryption",
            "DeliveryOptimization" => "ms-settings:delivery-optimization",
            "StoreHome" => "ms-windows-store://home",
            "StartupApps" => "ms-settings:startupapps",
            "RecallPrivacy" => "ms-settings:privacy",
            "InstalledApps" => "ms-settings:appsfeatures",
            "PerformanceOptions" => Path.Combine(Environment.SystemDirectory, "SystemPropertiesPerformance.exe"),
            "StorageSense" => "ms-settings:storagepolicies",
            "CleanupRecommendations" => OperatingSystem.IsWindowsVersionAtLeast(10, 0, 22000)
                ? "ms-settings:storagerecommendations" : "ms-settings:storagesense",
            "Colors" => "ms-settings:personalization-colors",
            "Taskbar" => "ms-settings:taskbar",
            "Developers" => "ms-settings:developers",
            "VisualEffects" => "ms-settings:easeofaccess-visualeffects",
            "Start" => "ms-settings:personalization-start",
            "Keyboard" => "ms-settings:easeofaccess-keyboard",
            "Power" => "ms-settings:powersleep",
            "Multitasking" => "ms-settings:multitasking",
            "ActivityHistory" => "ms-settings:privacy-activityhistory",
            "LocationPrivacy" => "ms-settings:privacy-location",
            "DiagnosticsPrivacy" => "ms-settings:privacy-feedback",
            "PrivacyGeneral" => "ms-settings:privacy",
            "Display" => "ms-settings:display-advanced",
            "WindowsUpdate" => "ms-settings:windowsupdate",
            "Activation" => "ms-settings:activation",
            "Security" => "windowsdefender:",
            "DeviceManager" => Path.Combine(Environment.SystemDirectory, "devmgmt.msc"),
            _ => throw new ArgumentException()
        };
        OpenExternal(target);
    }

    internal ProcessStartInfo PowerShellStart(string script, bool hidden)
    {
        var start = new ProcessStartInfo(PowerShell)
        {
            UseShellExecute = false,
            CreateNoWindow = hidden,
            RedirectStandardOutput = hidden,
            RedirectStandardError = hidden,
            WorkingDirectory = Environment.SystemDirectory
        };
        if (hidden) start.StandardOutputEncoding = Encoding.UTF8;
        // Native Windows PowerShell must see its inbox modules even when Barq is started from pwsh.
        var inboxModules = Path.Combine(Path.GetDirectoryName(PowerShell)!, "Modules");
        start.Environment.TryGetValue("PSModulePath", out var inheritedModules);
        start.Environment["PSModulePath"] = string.IsNullOrEmpty(inheritedModules)
            ? inboxModules : inboxModules + Path.PathSeparator + inheritedModules;
        foreach (var arg in new[] { "-NoLogo", "-NoProfile", "-STA", "-ExecutionPolicy", "Bypass", "-File", Path.Combine(package, script) })
            start.ArgumentList.Add(arg);
        return start;
    }

    private Task<JsonElement> InvokeAsync(string command, params string[] arguments) =>
        InvokeScriptAsync("DesktopApps.ps1", ["-CommandName", command, .. arguments]);

    private Task<JsonElement> InvokeScriptAsync(string script, params string[] arguments) =>
        InvokeWorkerAsync(script, null, arguments);

    private async Task<JsonElement> InvokeWorkerAsync(string script, string? input, params string[] arguments)
    {
        var start = PowerShellStart(script, hidden: true);
        if (input != null) start.RedirectStandardInput = true;
        foreach (var arg in arguments) start.ArgumentList.Add(arg);
        using var worker = Process.Start(start) ?? throw new InvalidOperationException();
        var output = worker.StandardOutput.ReadToEndAsync();
        var errors = worker.StandardError.ReadToEndAsync();
        using var limit = new CancellationTokenSource(script switch
        {
            "DesktopDns.ps1" or "DesktopAppRemoval.ps1" or "DesktopAppReview.ps1" or "DesktopVisit.ps1" => Timeout.InfiniteTimeSpan,
            "CleanupEngine.ps1" => TimeSpan.FromMinutes(20),
            "DesktopRepair.ps1" => TimeSpan.FromSeconds(90),
            _ => TimeSpan.FromSeconds(45)
        });
        try
        {
            if (input != null)
            {
                await worker.StandardInput.WriteAsync(input.AsMemory(), limit.Token);
                worker.StandardInput.Close();
            }
            await worker.WaitForExitAsync(limit.Token);
        }
        catch (OperationCanceledException)
        {
            if (!worker.HasExited) worker.Kill(entireProcessTree: true);
            throw new TimeoutException();
        }
        await errors;
        if (worker.ExitCode != 0) throw new InvalidOperationException();
        using var result = JsonDocument.Parse(await output);
        return result.RootElement.Clone();
    }
}
