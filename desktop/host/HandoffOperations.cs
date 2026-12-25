using System.Text;
using System.Text.Json;

namespace Barq;

internal sealed partial class AppsOperations
{
    private readonly List<JsonElement> runs = [];
    private readonly List<object> outcomes = [];
    private readonly List<object> activity = [];

    // Only operation identifiers and result codes belong in the receipt.
    private void RecordActivity(string[] ids, string? status) =>
        activity.Add(new { ids, status = status ?? "Unknown" });

    private void RecordOutcome(BridgeRequest request, object? result)
    {
        var id = request.Value;
        string? status = null;
        switch (request.Action)
        {
            case "systemRun":
                if (request.Ids is { Length: > 0 and <= 9 } ids)
                    RecordActivity(ids, result as string);
                return;
            case "cleanRun": case "cleanRunMachine":
                // A row that was skipped because its program is open changed nothing, so it stays out of the receipt.
                if (result is null) RecordActivity(["Cleanup"], null);
                else if (JsonSerializer.SerializeToElement(result).TryGetProperty("items", out var rows) &&
                    rows.EnumerateArray().Any(row => row.GetProperty("status").GetString() == "Cleaned")) RecordActivity(["Cleanup"], "Cleaned");
                return;
            case "startupSet":
                status = result is null ? null : JsonSerializer.SerializeToElement(result).GetProperty("status").GetString();
                if (status != "Cancelled") RecordActivity(["Startup"], status);
                return;
            case "updateSet":
                status = result is null ? null : JsonSerializer.SerializeToElement(result).GetProperty("status").GetString();
                if (status != "Cancelled") RecordActivity(["Update" + request.Ids?.FirstOrDefault()], status);
                return;
            case "repairRun":
                if (result is string repaired && repaired != "Cancelled") RecordActivity(["Fix" + request.Value], repaired);
                return;
            case "dnsApply": case "dnsRestore":
                id = "AdapterDns";
                if (result is JsonElement dns && dns.TryGetProperty("verified", out var ok) && ok.ValueKind == JsonValueKind.True)
                    status = request.Action == "dnsApply" ? "ReceiptDnsApplied" : "ReceiptDnsRestored";
                break;
            case "tweakApply": case "tweakRestore": case "appReviewConfirm":
                if (result is JsonElement row && row.ValueKind == JsonValueKind.Object &&
                    row.TryGetProperty("status", out var key) && key.ValueKind == JsonValueKind.String)
                    status = key.GetString();
                break;
            default: return;
        }
        if (Matches(id, "^[A-Za-z][A-Za-z0-9]{0,31}$"))
            outcomes.Add(new { id, status = status ?? "VisitReceiptUnverified" });
    }

    private Task<JsonElement> HandoffWorker(string action, object payload) =>
        InvokeWorkerAsync("DesktopHandoff.ps1", Convert.ToBase64String(JsonSerializer.SerializeToUtf8Bytes(payload)), "-Action", action);

    private (string Token, string Html)? reportPreview;

    private async Task<object> Handoff(BridgeRequest request, IWin32Window owner)
    {
        if (request.Action == "reportPreview")
        {
            reportPreview = null;
            var include = request.Value == "frames";
            if (include && (reportVisit == null || visit == null || VisitDigest(visit.Path) != visit.Expected))
                throw new InvalidDataException();
            var content = (await HandoffWorker("visitReceipt", new {
                language = Language, contact = Contact, selected = request.Ids ?? [], runs, outcomes, activity,
                measurements = include ? reportVisit : null
            })).GetString();
            if (string.IsNullOrWhiteSpace(content)) throw new InvalidDataException();
            var token = Nonce();
            reportPreview = (token,content);
            return new { token, html = content, available = reportVisit != null };
        }
        string? html;
        var pdf = request.Action == "reportPdf";
        if (pdf || request.Action == "reportSave")
        {
            if (reportPreview is not { } preview || request.Value != preview.Token) throw new ArgumentException();
            html = preview.Html;
        }
        else html = (await HandoffWorker("visitReceipt", new {
            language = Language, contact = Contact, selected = request.Ids ?? [], runs, outcomes, activity
        })).GetString();
        if (string.IsNullOrWhiteSpace(html)) throw new InvalidDataException();
        var extension = pdf ? "pdf" : "html";
        using var dialog = new SaveFileDialog {
            Filter = pdf ? "PDF (*.pdf)|*.pdf" : "HTML (*.html)|*.html", DefaultExt = extension, OverwritePrompt = false,
            FileName = $"Barq-Visit-{DateTime.Now:yyyyMMdd-HHmmss}.{extension}"
        };
        if (dialog.ShowDialog(owner) != DialogResult.OK) return "Cancelled";
        var path = dialog.FileName;
        if (!string.Equals(Path.GetExtension(path), "." + extension, StringComparison.OrdinalIgnoreCase) || File.Exists(path))
            return "VisitReceiptError";
        var temp = Path.Combine(Path.GetDirectoryName(path)!, $"{Guid.NewGuid():N}.tmp");
        var bytes = pdf ? await ((BarqWindow)owner).RenderReceiptAsync(html) : Encoding.UTF8.GetBytes(html);
        var created = false;
        try
        {
            using (var stream = new FileStream(temp, FileMode.CreateNew, FileAccess.ReadWrite, FileShare.None))
            {
                created = true;
                await stream.WriteAsync(bytes);
                stream.Flush(true);
                stream.Position = 0;
                var check = new byte[bytes.Length];
                await stream.ReadExactlyAsync(check);
                if (!bytes.SequenceEqual(check)) throw new IOException();
            }
            File.Move(temp, path);
            created = false;
        }
        finally { if (created) File.Delete(temp); }
        return "VisitReceiptSaved";
    }
}
