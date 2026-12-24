using System.Diagnostics;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace Barq;

internal sealed partial class AppsOperations
{
    // Only native file dialogs and verified worker outputs establish path authority.
    private sealed record Selection(string Path, string Expected, string Token);
    private Selection? visit, evidence;
    private JsonElement? reportVisit;
    private readonly Dictionary<string,Selection> obsSelections = new();
    private static string Nonce() => Guid.NewGuid().ToString("N");
    private static string VisitDigest(string path)
    {
        var file = new FileInfo(path);
        if (file.Length > 262144 || file.Attributes.HasFlag(FileAttributes.ReparsePoint)) throw new InvalidDataException();
        using var stream = file.OpenRead();
        return Convert.ToHexString(SHA256.HashData(stream));
    }

    private async Task<object?> VisitOperation(BridgeRequest request,IWin32Window owner)
    {
        const string worker = "DesktopVisit.ps1";
        string Pick(string filter, bool visits=false)
        {
            using var dialog = new OpenFileDialog { Filter=filter,CheckFileExists=true,RestoreDirectory=true };
            if (visits && Directory.Exists(Path.Combine(DataRoot,"Visits"))) dialog.InitialDirectory=Path.Combine(DataRoot,"Visits");
            if (dialog.ShowDialog(owner)!=DialogResult.OK) throw new OperationCanceledException();
            return dialog.FileName;
        }
        static void Reveal(string path,bool select)
        {
            if (select ? !File.Exists(path) : !Directory.Exists(path)) throw new FileNotFoundException();
            var explorer=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),"explorer.exe");
            using var process=Process.Start(new ProcessStartInfo(explorer,(select?"/select,":"")+"\""+path+"\""){UseShellExecute=true});
        }
        var value=request.Value;
        if (request.Action=="visitInspect") return await InvokeScriptAsync(worker,"-Action","Inspect");
        if (request.Action=="visitEvidence")
        {
            var file=Pick("JSON|*.json");
            evidence=new(file,VisitDigest(file),Nonce());
            return new {token=evidence.Token,name=Path.GetFileName(file)};
        }
        if (request.Action.StartsWith("obs",StringComparison.Ordinal))
        {
            if (value is not ("Profile" or "Scenes")) throw new ArgumentException();
            var preview=request.Action=="obsPreview";
            Selection? prior=null;
            if (!preview && (!obsSelections.TryGetValue(value,out prior) || request.Ids is not [var ticket] || ticket!=prior.Token))
                throw new ArgumentException();
            if (request.Action=="obsFolder")
            {
                if (prior!.Expected!="") throw new ArgumentException();
                Reveal(prior.Path,false);
                return true;
            }
            var source=preview ? Pick(value=="Scenes"?"OBS JSON|*.json":"OBS basic.ini|basic.ini") : prior!.Path;
            if (!preview && prior!.Expected=="") throw new ArgumentException();
            var args=new List<string>{"-Action",value,"-Source",source};
            if (!preview) args.AddRange(["-Expected",prior!.Expected]);
            obsSelections.Remove(value);
            var result=await InvokeScriptAsync(worker,args.ToArray());
            var status=result.GetProperty("status").GetString();
            var token=Nonce();
            if (preview && status is "ObsPreviewed" or "ObsScenePreviewed")
            {
                var selection=result.GetProperty("selection").GetString();
                if (string.IsNullOrEmpty(selection)) throw new InvalidDataException();
                obsSelections[value]=new(source,selection,token);
            }
            if (!preview && status is "ObsPrepared" or "ObsScenePrepared")
            {
                var path=result.GetProperty("path").GetString()!;
                var folder=Path.GetFullPath(value=="Scenes"?Path.GetDirectoryName(path)!:path);
                var root=Path.Combine(DataRoot,"OBS",value=="Scenes"?"SceneImports":"ProfileImports")+Path.DirectorySeparatorChar;
                if (!folder.StartsWith(root,StringComparison.OrdinalIgnoreCase) || !Directory.Exists(folder))
                    throw new InvalidDataException();
                obsSelections[value]=new(folder,"",token);
            }
            if (!preview) RecordActivity([value], status);
            return new {data=result,token,file=Path.GetFileName(source)};
        }

        if (request.Action=="visitFolder")
        {
            if (visit==null || value!=visit.Token) throw new ArgumentException();
            Reveal(visit.Path,true);
            return true;
        }
        var action=request.Action switch
        {
            "visitCapture" when value is "Before" or "After" => value,
            "visitOpen" or "visitCompare" => "Compare",
            _ => throw new ArgumentException()
        };
        string? expectedVisit=null;
        var parameters=new List<string>{"-Action",action};
        if (action!="Before")
        {
            var open=request.Action=="visitOpen";
            if (!open && (visit==null || (action=="Compare"?value:request.Ids?.FirstOrDefault())!=visit.Token)) throw new ArgumentException();
            var path=open?Pick("Barq-Measure.json|Barq-Measure.json",true):visit!.Path;
            expectedVisit=open?VisitDigest(path):visit!.Expected;
            parameters.AddRange(["-Source",path,"-Expected",expectedVisit]);
        }
        if (action!="Compare")
        {
            if (request.Ids is not [_,var settings,var attachment] || settings.Length>4096) throw new ArgumentException();
            using var json=JsonDocument.Parse(settings);
            if (json.RootElement.ValueKind!=JsonValueKind.Object) throw new ArgumentException();
            parameters.AddRange(["-Settings",Convert.ToBase64String(Encoding.UTF8.GetBytes(settings))]);
            if (attachment!="")
            {
                if (evidence==null || evidence.Token!=attachment || VisitDigest(evidence.Path)!=evidence.Expected)
                    throw new InvalidDataException();
                parameters.AddRange(["-Evidence",evidence.Path]);
            }
        }
        var measured=await InvokeScriptAsync(worker,parameters.ToArray());
        var report=measured.GetProperty("path").GetString()!;
        var data=measured.GetProperty("visit");
        var digest=VisitDigest(report);
        if (action=="Compare" && digest!=expectedVisit) throw new InvalidDataException();
        foreach (var side in new[]{"before","after"})
        {
            if (side=="after" && (!data.TryGetProperty(side,out var after) || after.ValueKind==JsonValueKind.Null)) continue;
            var capture=data.GetProperty(side);
            if (capture.GetProperty("conditions").ValueKind!=JsonValueKind.Object ||
                capture.GetProperty("frames").ValueKind!=JsonValueKind.Object ||
                (capture.TryGetProperty("processes",out var processes) && processes.ValueKind is not (JsonValueKind.Array or JsonValueKind.Null)))
                throw new InvalidDataException();
        }
        visit=new(report,digest,Nonce());
        reportVisit=data.Clone();
        return new {data,token=visit.Token};
    }
}
