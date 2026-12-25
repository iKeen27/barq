// Runs the desktop readings and the polite close against small windows of its own. It never names another program.
using System.Diagnostics;
using System.Text.Json;

if (args is ["window" or "stubborn"])
{
    var form = new Form { Text = "Barq probe", Width = 320, Height = 160 };
    if (args[0] == "stubborn") form.FormClosing += (_, e) => e.Cancel = e.CloseReason == CloseReason.UserClosing;
    Application.Run(form);
    return 0;
}
var log = new List<string>();
var failed = 0;
void Check(string name, bool ok) { log.Add((ok ? "ok   " : "FAIL ") + name); if (!ok) failed++; }

var sample = JsonSerializer.SerializeToElement(await new Barq.ResourceMonitor().SampleAsync());
log.Add("Sample: " + sample);
Check("processor and memory readings are percentages", sample.GetProperty("cpu").GetDouble() is >= 0 and <= 100 && sample.GetProperty("ram").GetDouble() is > 0 and <= 100);

var folder = Path.Combine(Path.GetTempPath(), "barq-probe-" + Guid.NewGuid().ToString("N"));
Directory.CreateDirectory(folder);
foreach (var file in Directory.GetFiles(AppContext.BaseDirectory)) File.Copy(file, Path.Combine(folder, Path.GetFileName(file)));
var copy = Path.Combine(folder, Path.GetFileName(Environment.ProcessPath!));
foreach (var (mode, expected) in new[] { ("window", "Closed"), ("stubborn", "StillOpen") })
{
    using var child = Process.Start(new ProcessStartInfo(copy, mode) { UseShellExecute = false })!;
    for (var i = 0; i < 40 && child.MainWindowHandle == 0; i++) { await Task.Delay(250); child.Refresh(); }
    var answer = Barq.MemoryUse.Close(copy);
    Check($"{mode}: {answer}", answer == expected && child.HasExited == (expected == "Closed"));
    if (!child.HasExited) { child.Kill(); child.WaitForExit(); }
}
foreach (var refused in new[] { Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe"), Environment.ProcessPath!, copy, "" })
    try { Barq.MemoryUse.Close(refused); Check("refuses " + refused, false); } catch (ArgumentException) { Check("refuses " + Path.GetFileName(refused), true); }
var items = JsonSerializer.SerializeToElement(Barq.MemoryUse.Read()).GetProperty("items").EnumerateArray().Select(item => item.GetProperty("bytes").GetUInt64()).ToArray();
Check("programs are listed from the largest", items.Length > 0 && items.SequenceEqual(items.OrderDescending()));
try { Directory.Delete(folder, true); } catch (Exception error) when (error is IOException or UnauthorizedAccessException) { }
File.WriteAllLines("host-probe.log", log);
return failed;
