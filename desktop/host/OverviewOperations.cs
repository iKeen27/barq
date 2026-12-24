using System.Diagnostics;
using System.Security.Cryptography;
using System.Security.Principal;
using System.Text;
using System.Text.Json;
using Microsoft.Win32;

namespace Barq;

internal sealed class OverviewOperations(AppsOperations apps)
{
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);
    private readonly Dictionary<string, Task<OverviewSection>> sections = new(StringComparer.Ordinal);
    private string ReferencePath => Path.Combine(apps.DataRoot, "DeviceOverviewReference.json");

    public Task<OverviewSection> ReadAsync(string? section)
    {
        if (section is not ("hardware" or "windows" or "registry" or "firmware")) throw new ArgumentException();
        if (!sections.TryGetValue(section, out var task)) sections[section] = task = CollectAsync(section);
        return task;
    }

    private async Task<OverviewSection> CollectAsync(string section)
    {
        var start = apps.PowerShellStart("DesktopOverview.ps1", hidden: true);
        start.ArgumentList.Add("-Section");
        start.ArgumentList.Add(section);
        try
        {
            using var worker = Process.Start(start) ?? throw new InvalidOperationException();
            var output = worker.StandardOutput.ReadToEndAsync();
            var errors = worker.StandardError.ReadToEndAsync();
            using var limit = new CancellationTokenSource(TimeSpan.FromSeconds(24));
            try { await worker.WaitForExitAsync(limit.Token); }
            catch (OperationCanceledException)
            {
                if (!worker.HasExited) worker.Kill(entireProcessTree: true);
                return new OverviewSection([], "failed");
            }
            await errors;
            if (worker.ExitCode != 0) return new OverviewSection([], "failed");
            var payload = JsonSerializer.Deserialize<Collector>(await output, Json) ?? throw new JsonException();
            return new OverviewSection(payload.Findings, "complete") { Identity = payload.Identity };
        }
        catch (Exception error) when (error is IOException or InvalidOperationException or JsonException or System.ComponentModel.Win32Exception)
        {
            return new OverviewSection([], "failed");
        }
    }

    private (string? Device, Dictionary<string, Finding> Findings, bool Complete) Current()
    {
        if (sections.Count != 4 || sections.Values.Any(task => !task.IsCompletedSuccessfully)) return (null, [], false);
        var findings = sections.Values.SelectMany(task => task.Result.Findings)
            .Where(row => row.Status is "read" or "absent")
            .ToDictionary(row => row.Id, StringComparer.Ordinal);
        var uuid = sections["hardware"].Result.Identity;
        using var user = WindowsIdentity.GetCurrent();
        var machine = Registry.GetValue(@"HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Cryptography", "MachineGuid", null) as string;
        var device = Guid.TryParse(uuid, out var bios) && Guid.TryParse(machine, out var install) && user.User is not null
            ? Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes($"{bios:N}/{install:N}/{user.User.Value}")))
            : null;
        return (device, findings, true);
    }

    public ReferenceResult Compare()
    {
        var current = Current();
        var canSave = current.Device is not null && current.Findings.Count > 0;
        if (!canSave || !File.Exists(ReferencePath)) return new ReferenceResult(canSave, null, []);
        if (new FileInfo(ReferencePath).Length > 131072) return new ReferenceResult(canSave, null, []);
        Reference? reference;
        try { reference = JsonSerializer.Deserialize<Reference>(File.ReadAllText(ReferencePath), Json); }
        catch (JsonException) { return new ReferenceResult(canSave, null, []); }
        if (reference is not { Version: 1, Findings: not null } || reference.Device != current.Device)
            return new ReferenceResult(canSave, null, []);
        var comparable = new Dictionary<string, Comparison>(StringComparer.Ordinal);
        foreach (var (id, row) in current.Findings)
        {
            if (!reference.Findings.TryGetValue(id, out var earlier) || earlier is null ||
                earlier.Status is not ("read" or "absent") || earlier.Source != row.Source || earlier.Scope != row.Scope ||
                earlier.Unit != row.Unit || earlier.Value.ValueKind == JsonValueKind.Undefined ||
                earlier.Status == row.Status && earlier.Type != row.Type) continue;
            var changed = earlier.Status != row.Status || earlier.Value.GetRawText() != row.Value.GetRawText();
            comparable[id] = new Comparison(earlier.At, earlier.Status, earlier.Value, changed);
        }
        return new ReferenceResult(canSave, reference.At, comparable);
    }

    public ReferenceResult Save()
    {
        var current = Current();
        if (current.Device is null || current.Findings.Count == 0) throw new InvalidOperationException();
        Directory.CreateDirectory(apps.DataRoot);
        var temporary = $"{ReferencePath}.{Guid.NewGuid():N}.tmp";
        try
        {
            File.WriteAllText(temporary, JsonSerializer.Serialize(new Reference(1, current.Device, DateTimeOffset.UtcNow, current.Findings), Json));
            File.Move(temporary, ReferencePath, overwrite: true);
        }
        finally { File.Delete(temporary); }
        return Compare();
    }

    private sealed record Collector(Finding[] Findings, string? Identity);
    private sealed record Reference(int Version, string Device, DateTimeOffset At, Dictionary<string, Finding> Findings);
}

internal sealed record Finding(string Id, string Status, string Source, JsonElement Value, string Type, string Scope, string Unit, DateTimeOffset At);
internal sealed record OverviewSection(Finding[] Findings, string Status)
{
    [System.Text.Json.Serialization.JsonIgnore]
    public string? Identity { get; init; }
}
internal sealed record Comparison(DateTimeOffset At, string Status, JsonElement Value, bool Changed);
internal sealed record ReferenceResult(bool CanSave, DateTimeOffset? At, Dictionary<string, Comparison> Comparisons);
