using System.Text.Json;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace Barq;

internal static class Program
{
    [STAThread]
    private static void Main()
    {
        ApplicationConfiguration.Initialize();
        Application.Run(new BarqWindow());
    }
}

internal sealed class BarqWindow : Form
{
    private const string Host = "barq.local";
    private const string Home = "https://barq.local/index.html";
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);
    private readonly WebView2 view = new() { Dock = DockStyle.Fill, DefaultBackgroundColor = Color.FromArgb(9, 9, 11) };
    private readonly AppsOperations apps = new();
    private readonly OverviewOperations overview;
    private readonly ResourceMonitor monitor = new();
    private bool operating;

    public BarqWindow()
    {
        overview = new OverviewOperations(apps);
        Text = "Barq";
        Icon = System.Drawing.Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        StartPosition = FormStartPosition.CenterScreen;
        ClientSize = new Size(1200, 820);
        MinimumSize = new Size(720, 500);
        BackColor = view.DefaultBackgroundColor;
        var splash = new Splash(BackColor);
        Controls.Add(splash);
        Controls.Add(view);
        view.NavigationCompleted += (_, _) => splash.Dispose();
        HandleCreated += (_, _) => PaintTitleBar(true);
        Shown += async (_, _) => await OpenAsync();
    }

    [System.Runtime.InteropServices.DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr window, int attribute, ref int value, int size);

    // Windows draws the title bar, so it takes the page colors. Windows 10 ignores the exact colors and keeps the dark mode part.
    private object? PaintTitleBar(bool dark)
    {
        Set(20, dark ? 1 : 0);
        Set(35, ColorTranslator.ToWin32(ColorTranslator.FromHtml(dark ? "#16140F" : "#F1F0EC")));
        Set(36, ColorTranslator.ToWin32(ColorTranslator.FromHtml(dark ? "#E4E4E8" : "#22232A")));
        Set(34, ColorTranslator.ToWin32(ColorTranslator.FromHtml(dark ? "#2C2A24" : "#D3D2CC")));
        return null;
        void Set(int attribute, int value) => DwmSetWindowAttribute(Handle, attribute, ref value, sizeof(int));
    }

    private async Task OpenAsync()
    {
        try
        {
            var runtime = Path.Combine(AppContext.BaseDirectory, "WebView2Runtime");
            var profile = Path.Combine(apps.DataRoot, "WebView2");
            var environment = await CoreWebView2Environment.CreateAsync(
                File.Exists(Path.Combine(runtime, "msedgewebview2.exe")) ? runtime : null, profile);
            await view.EnsureCoreWebView2Async(environment);
            var browser = view.CoreWebView2;
            browser.SetVirtualHostNameToFolderMapping(Host, Path.Combine(AppContext.BaseDirectory, "frontend"), CoreWebView2HostResourceAccessKind.Deny);
            browser.Settings.AreHostObjectsAllowed = false;
            browser.Settings.AreDevToolsEnabled = false;
            browser.Settings.AreDefaultContextMenusEnabled = false;
            browser.Settings.IsStatusBarEnabled = false;
            browser.NavigationStarting += (_, args) => args.Cancel = args.Uri != Home;
            browser.FrameNavigationStarting += (_, args) => args.Cancel = true;
            browser.NewWindowRequested += (_, args) => args.Handled = true;
            browser.PermissionRequested += (_, args) => args.State = CoreWebView2PermissionState.Deny;
            browser.DownloadStarting += (_, args) => args.Cancel = true;
            browser.WebMessageReceived += Receive;
            browser.Navigate(Home);
        }
        catch (WebView2RuntimeNotFoundException) when (!IsDisposed)
        {
            var message = apps.Language == "ar"
                ? "يحتاج Barq مكوّن Microsoft Edge WebView2 وهو غير موجود في هذا الجهاز. تفتح صفحة Microsoft لتنزيله؟"
                : "Barq needs Microsoft Edge WebView2, which is missing on this PC. Open Microsoft's download page?";
            if (MessageBox.Show(this, message, "Barq", MessageBoxButtons.YesNo, MessageBoxIcon.Information) == DialogResult.Yes)
                using (System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(
                    "https://developer.microsoft.com/microsoft-edge/webview2/") { UseShellExecute = true })) { }
            Close();
        }
        catch (Exception error) when (!IsDisposed)
        {
            var message = apps.Language == "ar"
                ? "تعذّر فتح Barq. فكّ ضغط الحزمة كاملة في مجلد محلي ثم افتح Barq.exe."
                : "Barq could not start. Extract the entire package to a local folder, then open Barq.exe.";
            MessageBox.Show(this, $"{message}\n\n0x{error.HResult:X8}", "Barq", MessageBoxButtons.OK, MessageBoxIcon.Error);
            Close();
        }
    }

    // Print the host's frozen receipt, never the live application or a caller-supplied URL.
    internal async Task<byte[]> RenderReceiptAsync(string html)
    {
        var environment = view.CoreWebView2.Environment;
        var controller = await environment.CreateCoreWebView2ControllerAsync(Handle);
        try
        {
            controller.IsVisible = false;
            controller.Bounds = new Rectangle(0, 0, 960, 1200);
            var page = controller.CoreWebView2;
            page.Settings.IsScriptEnabled = false;
            page.Settings.IsWebMessageEnabled = false;
            page.Settings.AreHostObjectsAllowed = false;
            page.NewWindowRequested += (_, e) => e.Handled = true;
            page.FrameNavigationStarting += (_, e) => e.Cancel = true;
            page.AddWebResourceRequestedFilter("*", CoreWebView2WebResourceContext.All);
            page.WebResourceRequested += (_, e) =>
                e.Response = environment.CreateWebResourceResponse(null, 403, "Forbidden", "");
            var loaded = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
            page.NavigationCompleted += (_, e) => loaded.TrySetResult(e.IsSuccess);
            page.NavigateToString(html);
            if (!await loaded.Task.WaitAsync(TimeSpan.FromSeconds(30))) throw new InvalidDataException();
            var settings = environment.CreatePrintSettings();
            settings.ShouldPrintHeaderAndFooter = false;
            settings.PageWidth = 210.0 / 25.4;
            settings.PageHeight = 297.0 / 25.4;
            using var stream = await page.PrintToPdfStreamAsync(settings).WaitAsync(TimeSpan.FromSeconds(60));
            using var buffer = new MemoryStream();
            stream.CopyTo(buffer);
            var bytes = buffer.ToArray();
            if (!bytes.AsSpan().StartsWith("%PDF-"u8) || bytes.AsSpan().IndexOf("%%EOF"u8) < 0)
                throw new InvalidDataException();
            return bytes;
        }
        finally { controller.Close(); }
    }

    private async void Receive(object? sender, CoreWebView2WebMessageReceivedEventArgs args)
    {
        if (args.Source != Home || view.CoreWebView2.Source != Home || args.WebMessageAsJson.Length > 8192)
            return;

        BridgeRequest? request;
        try { request = JsonSerializer.Deserialize<BridgeRequest>(args.WebMessageAsJson, JsonOptions); }
        catch (JsonException) { return; }
        if (request is null || request.Id <= 0)
            return;

        var serial = request.Action is not ("bootstrap" or "windowTheme" or "runStatus" or "readiness" or "resourceSample" or "overviewRead" or "overviewReference" or "tweaksCatalog" or "tweakInspect" or "tweakStates" or "healthRead" or "dnsInspect" or "dnsList" or "systemRecords" or "systemHistory" or "systemFeatures" or "driveSpace" or "updateState" or "restorePointState" or "memoryRead" or "cleanScan" or "startupList");
        if (serial && operating)
        {
            Reply(new { request.Id, error = "busy" });
            return;
        }
        if (serial) operating = true;
        try
        {
            var result = request.Action switch
            {
                "windowTheme" => PaintTitleBar(request.Value != "light"),
                "resourceSample" => await monitor.SampleAsync(),
                "overviewRead" => await overview.ReadAsync(request.Value),
                "overviewReference" => overview.Compare(),
                "overviewSave" => overview.Save(),
                _ => await apps.DispatchAsync(request, this)
            };
            Reply(new { request.Id, result });
        }
        catch (OperationCanceledException) { Reply(new { request.Id, result = (object?)null }); }
        catch (Exception error) { Reply(new { request.Id, error = error is ArgumentException ? "invalid" : "failed" }); }
        finally { if (serial) operating = false; }
    }

    private void Reply<T>(T response)
    {
        if (!IsDisposed && view.CoreWebView2.Source == Home)
            view.CoreWebView2.PostWebMessageAsJson(JsonSerializer.Serialize(response, JsonOptions));
    }
}

internal sealed record BridgeRequest(int Id, string Action, string? Value, string[]? Ids);
