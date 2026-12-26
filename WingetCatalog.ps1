#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Catalog','Readiness','Check','Install','Uninstall','InstallBatch','UpgradeAll','ReadList','SaveList')][string]$Action = 'Catalog',
    [string]$Id,
    [string]$BatchIds,
    [string]$ListPath,
    [string]$ReceiptPath
)

$ErrorActionPreference = 'Stop'
$catalog = @(
    [pscustomobject]@{name='7-Zip'; id='7zip.7zip'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Notepad++'; id='Notepad++.Notepad++'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='VLC'; id='VideoLAN.VLC'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Google Chrome'; id='Google.Chrome'; source='winget'; category='AppBrowsers'}
    [pscustomobject]@{name='Mozilla Firefox'; id='Mozilla.Firefox'; source='winget'; category='AppBrowsers'}
    [pscustomobject]@{name='Brave'; id='Brave.Brave'; source='winget'; category='AppBrowsers'}
    [pscustomobject]@{name='Steam'; id='Valve.Steam'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Epic Games Launcher'; id='EpicGames.EpicGamesLauncher'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Discord'; id='Discord.Discord'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Microsoft PowerToys'; id='Microsoft.PowerToys'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Visual Studio Code'; id='Microsoft.VisualStudioCode'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Vivaldi'; id='Vivaldi.Vivaldi'; source='winget'; category='AppBrowsers'}
    [pscustomobject]@{name='LibreWolf'; id='LibreWolf.LibreWolf'; source='winget'; category='AppBrowsers'}
    [pscustomobject]@{name='Battle.net'; id='Blizzard.BattleNet'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='EA App'; id='ElectronicArts.EADesktop'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='GOG Galaxy'; id='GOG.Galaxy'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Ubisoft Connect'; id='Ubisoft.Connect'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='GeForce NOW'; id='Nvidia.GeForceNow'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Playnite'; id='Playnite.Playnite'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='CPU-Z'; id='CPUID.CPU-Z'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='GPU-Z'; id='TechPowerUp.GPU-Z'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='HWiNFO'; id='REALiX.HWiNFO'; source='winget'; category='AppHardware'; note='Personal'}
    [pscustomobject]@{name='HWMonitor'; id='CPUID.HWMonitor'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='MSI Afterburner'; id='Guru3D.Afterburner'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='CrystalDiskInfo'; id='CrystalDewWorld.CrystalDiskInfo'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='CrystalDiskMark'; id='CrystalDewWorld.CrystalDiskMark'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='Cinebench R23'; id='Maxon.CinebenchR23'; source='winget'; category='AppHardware'; note='Old'}
    [pscustomobject]@{name='OBS Studio'; id='OBSProject.OBSStudio'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Audacity'; id='Audacity.Audacity'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Blender'; id='BlenderFoundation.Blender'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='HandBrake'; id='HandBrake.HandBrake'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='GIMP'; id='GIMP.GIMP.3'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Paint.NET'; id='dotPDN.PaintDotNet'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='ShareX'; id='ShareX.ShareX'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='AIMP'; id='AIMP.AIMP'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Telegram Desktop'; id='Telegram.TelegramDesktop'; source='winget'; category='AppChat'}
    [pscustomobject]@{name='Signal'; id='OpenWhisperSystems.Signal'; source='winget'; category='AppChat'}
    [pscustomobject]@{name='Microsoft Teams'; id='Microsoft.Teams'; source='winget'; category='AppChat'}
    [pscustomobject]@{name='Zoom'; id='Zoom.Zoom'; source='winget'; category='AppChat'}
    [pscustomobject]@{name='Slack'; id='SlackTechnologies.Slack'; source='winget'; category='AppChat'}
    [pscustomobject]@{name='TeamSpeak 3'; id='TeamSpeakSystems.TeamSpeakClient'; source='winget'; category='AppChat'}
    [pscustomobject]@{name='Adobe Acrobat Reader'; id='Adobe.Acrobat.Reader.64-bit'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='SumatraPDF'; id='SumatraPDF.SumatraPDF'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='LibreOffice'; id='TheDocumentFoundation.LibreOffice'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='Obsidian'; id='Obsidian.Obsidian'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='Thunderbird'; id='Mozilla.Thunderbird'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='Google Drive'; id='Google.GoogleDrive'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='Dropbox'; id='Dropbox.Dropbox'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='Microsoft OneDrive'; id='Microsoft.OneDrive'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='WinRAR'; id='RARLab.WinRAR'; source='winget'; category='AppUtilities'; note='Paid'}
    [pscustomobject]@{name='Everything'; id='voidtools.Everything'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Revo Uninstaller'; id='RevoUninstaller.RevoUninstaller'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='WizTree'; id='AntibodySoftware.WizTree'; source='winget'; category='AppUtilities'; note='Personal'}
    [pscustomobject]@{name='Rufus'; id='Rufus.Rufus'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Bitwarden'; id='Bitwarden.Bitwarden'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='LocalSend'; id='LocalSend.LocalSend'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='AnyDesk'; id='AnyDesk.AnyDesk'; source='winget'; category='AppUtilities'; note='Personal'}
    [pscustomobject]@{name='TeamViewer'; id='TeamViewer.TeamViewer'; source='winget'; category='AppUtilities'; note='Personal'}
    [pscustomobject]@{name='Git'; id='Git.Git'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='GitHub Desktop'; id='GitHub.GitHubDesktop'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='Node.js LTS'; id='OpenJS.NodeJS.LTS'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='Python 3.14'; id='Python.Python.3.14'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='PowerShell 7'; id='Microsoft.PowerShell'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='Windows Terminal'; id='Microsoft.WindowsTerminal'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='.NET Desktop Runtime 8'; id='Microsoft.DotNet.DesktopRuntime.8'; source='winget'; category='AppDev'; note='Old'}
    [pscustomobject]@{name='.NET Desktop Runtime 10'; id='Microsoft.DotNet.DesktopRuntime.10'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='Visual C++ Redistributable (x64)'; id='Microsoft.VCRedist.2015+.x64'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='Visual C++ Redistributable (x86)'; id='Microsoft.VCRedist.2015+.x86'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='ONLYOFFICE'; id='ONLYOFFICE.DesktopEditors'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='PDF24 Creator'; id='geeksoftwareGmbH.PDF24Creator'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='NAPS2'; id='Cyanfish.NAPS2'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='Al-Bayan'; id='tecwindow.Albayan'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='Mostaqem'; id='Mostaqem.Mostaqem'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='Viber'; id='Rakuten.Viber'; source='winget'; category='AppChat'}
    [pscustomobject]@{name='Parsec'; id='Parsec.Parsec'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Heroic Games Launcher'; id='HeroicGamesLauncher.HeroicGamesLauncher'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='CurseForge'; id='Overwolf.CurseForge'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Roblox'; id='Roblox.Roblox'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Moonlight'; id='MoonlightGameStreamingProject.Moonlight'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Sunshine'; id='LizardByte.Sunshine'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='CapFrameX'; id='CXWorld.CapFrameX'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='RivaTuner Statistics Server'; id='Guru3D.RTSS'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Logitech G HUB'; id='Logitech.GHUB'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='SteelSeries GG'; id='SteelSeries.GG'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='Corsair iCUE'; id='Corsair.iCUE.5'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='OpenRGB'; id='OpenRGB.OpenRGB'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='FanControl'; id='Rem0o.FanControl'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='FurMark 2'; id='Geeks3D.FurMark.2'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='LibreHardwareMonitor'; id='LibreHardwareMonitor.LibreHardwareMonitor'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='LatencyMon'; id='Resplendence.LatencyMon'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='Speedtest by Ookla'; id='Ookla.Speedtest.Desktop'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='Display Driver Uninstaller'; id='Wagnardsoft.DisplayDriverUninstaller'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='NVCleanstall'; id='TechPowerUp.NVCleanstall'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='Snappy Driver Installer Origin'; id='GlennDelahoy.SnappyDriverInstallerOrigin'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='Intel Driver & Support Assistant'; id='Intel.IntelDriverAndSupportAssistant'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='Driver Store Explorer'; id='lostindark.DriverStoreExplorer'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='K-Lite Codec Pack'; id='CodecGuide.K-LiteCodecPack.Standard'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='ImageGlass'; id='DuongDieuPhap.ImageGlass'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='CapCut'; id='ByteDance.CapCut'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Kdenlive'; id='KDE.Kdenlive'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Streamlabs Desktop'; id='Streamlabs.Streamlabs'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Streamer.bot'; id='streamerbot.streamerbot'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Elgato Stream Deck'; id='Elgato.StreamDeck'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Elgato Wave Link'; id='Elgato.WaveLink'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Voicemeeter Banana'; id='VB-Audio.Voicemeeter.Banana'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='KeePassXC'; id='KeePassXCTeam.KeePassXC'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='AB Download Manager'; id='amir1376.ABDownloadManager'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='UltraViewer'; id='DucFabulous.UltraViewer'; source='winget'; category='AppUtilities'; note='Personal'}
    [pscustomobject]@{name='Ventoy'; id='Ventoy.Ventoy'; source='winget'; category='AppRepair'}
    [pscustomobject]@{name='Raspberry Pi Imager'; id='RaspberryPiFoundation.RaspberryPiImager'; source='winget'; category='AppRepair'}
    [pscustomobject]@{name='TestDisk & PhotoRec'; id='CGSecurity.TestDisk'; source='winget'; category='AppRepair'}
    [pscustomobject]@{name='Recuva'; id='Piriform.Recuva'; source='winget'; category='AppRepair'}
    [pscustomobject]@{name='DiskGenius'; id='Eassos.DiskGenius'; source='winget'; category='AppRepair'}
    [pscustomobject]@{name='Hasleo Backup Suite'; id='Hasleo.BackupSuiteFree'; source='winget'; category='AppRepair'}
    [pscustomobject]@{name='Veeam Agent'; id='Veeam.VeeamAgent'; source='winget'; category='AppRepair'}
    [pscustomobject]@{name='WinDirStat'; id='WinDirStat.WinDirStat'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Bulk Crap Uninstaller'; id='Klocman.BulkCrapUninstaller'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='BleachBit'; id='BleachBit.BleachBit'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Windhawk'; id='RamenSoftware.Windhawk'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='TranslucentTB'; id='CharlesMilette.TranslucentTB'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='StartAllBack'; id='StartIsBack.StartAllBack'; source='winget'; category='AppUtilities'; note='Paid'}
    [pscustomobject]@{name='Advanced IP Scanner'; id='Famatech.AdvancedIPScanner'; source='winget'; category='AppRepair'}
    [pscustomobject]@{name='Wireshark'; id='WiresharkFoundation.Wireshark'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='PuTTY'; id='PuTTY.PuTTY'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='WinSCP'; id='WinSCP.WinSCP'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='Tailscale'; id='Tailscale.Tailscale'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Proton VPN'; id='Proton.ProtonVPN'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Malwarebytes'; id='Malwarebytes.Malwarebytes'; source='winget'; category='AppRepair'}
    [pscustomobject]@{name='AdwCleaner'; id='Malwarebytes.AdwCleaner'; source='winget'; category='AppRepair'}
    [pscustomobject]@{name='Emsisoft Emergency Kit'; id='Emsisoft.EmergencyKit'; source='winget'; category='AppRepair'}
    [pscustomobject]@{name='Microsoft Safety Scanner'; id='Microsoft.SafetyScanner'; source='winget'; category='AppRepair'}
    [pscustomobject]@{name='Autoruns'; id='Microsoft.Sysinternals.Autoruns'; source='winget'; category='AppRepair'}
    [pscustomobject]@{name='Process Explorer'; id='Microsoft.Sysinternals.ProcessExplorer'; source='winget'; category='AppRepair'}
    [pscustomobject]@{name='simplewall'; id='Henry++.simplewall'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Claude'; id='Anthropic.Claude'; source='winget'; category='AppAi'}
    [pscustomobject]@{name='ChatGPT'; id='OpenAI.ChatGPT'; source='winget'; category='AppAi'}
    [pscustomobject]@{name='Ollama'; id='Ollama.Ollama'; source='winget'; category='AppAi'}
    [pscustomobject]@{name='LM Studio'; id='ElementLabs.LMStudio'; source='winget'; category='AppAi'}
    [pscustomobject]@{name='Visual C++ 2013 (x64)'; id='Microsoft.VCRedist.2013.x64'; source='winget'; category='AppDev'; note='Old'}
    [pscustomobject]@{name='Visual C++ 2013 (x86)'; id='Microsoft.VCRedist.2013.x86'; source='winget'; category='AppDev'; note='Old'}
    [pscustomobject]@{name='Visual C++ 2012 (x64)'; id='Microsoft.VCRedist.2012.x64'; source='winget'; category='AppDev'; note='Old'}
    [pscustomobject]@{name='Visual C++ 2012 (x86)'; id='Microsoft.VCRedist.2012.x86'; source='winget'; category='AppDev'; note='Old'}
    [pscustomobject]@{name='Visual C++ 2010 (x64)'; id='Microsoft.VCRedist.2010.x64'; source='winget'; category='AppDev'; note='Old'}
    [pscustomobject]@{name='Visual C++ 2010 (x86)'; id='Microsoft.VCRedist.2010.x86'; source='winget'; category='AppDev'; note='Old'}
    [pscustomobject]@{name='DirectX End-User Runtime'; id='Microsoft.DirectX'; source='winget'; category='AppDev'; note='Old'}
    [pscustomobject]@{name='Minecraft Launcher'; id='Mojang.MinecraftLauncher'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Prism Launcher'; id='PrismLauncher.PrismLauncher'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='VALORANT'; id='RiotGames.Valorant.EU'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='PS Remote Play'; id='PlayStation.PSRemotePlay'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='PlayStation Accessories'; id='PlayStation.PlayStationAccessories'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Google Play Games'; id='Google.PlayGames'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='BlueStacks'; id='BlueStack.BlueStacks'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='RetroArch'; id='Libretro.RetroArch'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Razer Synapse 4'; id='RazerInc.RazerInstaller.Synapse4'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='Armoury Crate'; id='Asus.ArmouryCrate'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='G-Helper'; id='seerge.g-helper'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='OCCT'; id='OCBase.OCCT.Personal'; source='winget'; category='AppHardware'; note='Personal'}
    [pscustomobject]@{name='Geekbench 6'; id='PrimateLabs.Geekbench.6'; source='winget'; category='AppHardware'; note='Personal'}
    [pscustomobject]@{name='Superposition Benchmark'; id='Unigine.SuperpositionBenchmark'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='GSmartControl'; id='AlexanderShaduri.GSmartControl'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='Twinkle Tray'; id='xanderfrangos.twinkletray'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='Spotify'; id='Spotify.Spotify'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Meld Studio'; id='MeldStudio.MeldStudio'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Elgato Camera Hub'; id='Elgato.CameraHub'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='DroidCam'; id='dev47apps.DroidCam'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Krita'; id='KDE.Krita'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Inkscape'; id='Inkscape.Inkscape'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Shotcut'; id='Meltytech.Shotcut'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='EarTrumpet'; id='File-New-Project.EarTrumpet'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='SoundSwitch'; id='AntoineAflalo.SoundSwitch'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Flow Launcher'; id='Flow-Launcher.Flow-Launcher'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Ditto'; id='Ditto.Ditto'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='qBittorrent'; id='qBittorrent.qBittorrent'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='NanaZip'; id='M2Team.NanaZip'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='TeraCopy'; id='CodeSector.TeraCopy'; source='winget'; category='AppUtilities'; note='Personal'}
    [pscustomobject]@{name='QuickLook'; id='QL-Win.QuickLook'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Lively Wallpaper'; id='rocksdanister.LivelyWallpaper'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Rainmeter'; id='Rainmeter.Rainmeter'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Cloudflare WARP'; id='Cloudflare.Warp'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='UniGetUI'; id='Devolutions.UniGetUI'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Opera GX'; id='Opera.OperaGX'; source='winget'; category='AppBrowsers'}
    [pscustomobject]@{name='Zen Browser'; id='Zen-Team.Zen-Browser'; source='winget'; category='AppBrowsers'}
    [pscustomobject]@{name='Java 21 (Temurin)'; id='EclipseAdoptium.Temurin.21.JRE'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='OpenAL'; id='CreativeTechnology.OpenAL'; source='winget'; category='AppDev'; note='Old'}
    [pscustomobject]@{name='FFmpeg'; id='Gyan.FFmpeg'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='yt-dlp'; id='yt-dlp.yt-dlp'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='AutoHotkey'; id='AutoHotkey.AutoHotkey'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='Notion'; id='Notion.Notion'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='MEGA'; id='Mega.MEGASync'; source='winget'; category='AppOffice'}
)
if ($Action -eq 'Catalog') { return $catalog }
# These install for the signed-in account, are a single portable file, or refuse an administrator (Spotify), so they never join
# the administrator batch. Read from the installer manifests in microsoft/winget-pkgs on 2026-12-26. A wrong entry costs one
# extra prompt, or one failed try that is repeated without administrator rights.
$accountInstalls = @(
    'Discord.Discord','Microsoft.VisualStudioCode','Vivaldi.Vivaldi','Nvidia.GeForceNow','Playnite.Playnite',
    'Maxon.CinebenchR23','GIMP.GIMP.3','ShareX.ShareX','Telegram.TelegramDesktop','OpenWhisperSystems.Signal',
    'Microsoft.Teams','SlackTechnologies.Slack','TeamSpeakSystems.TeamSpeakClient','Microsoft.OneDrive','Rufus.Rufus',
    'Bitwarden.Bitwarden','GitHub.GitHubDesktop','Microsoft.PowerShell','Microsoft.WindowsTerminal','HeroicGamesLauncher.HeroicGamesLauncher',
    'Overwolf.CurseForge','Roblox.Roblox','LibreHardwareMonitor.LibreHardwareMonitor','GlennDelahoy.SnappyDriverInstallerOrigin','lostindark.DriverStoreExplorer',
    'DuongDieuPhap.ImageGlass','ByteDance.CapCut','KDE.Kdenlive','streamerbot.streamerbot','Elgato.WaveLink',
    'amir1376.ABDownloadManager','Ventoy.Ventoy','CGSecurity.TestDisk','BleachBit.BleachBit','CharlesMilette.TranslucentTB',
    'StartIsBack.StartAllBack','Malwarebytes.AdwCleaner','Microsoft.SafetyScanner','Microsoft.Sysinternals.Autoruns','Microsoft.Sysinternals.ProcessExplorer',
    'Anthropic.Claude','OpenAI.ChatGPT','Ollama.Ollama','ElementLabs.LMStudio','PrismLauncher.PrismLauncher',
    'RiotGames.Valorant.EU','seerge.g-helper','OCBase.OCCT.Personal','xanderfrangos.twinkletray','Spotify.Spotify',
    'MeldStudio.MeldStudio','File-New-Project.EarTrumpet','Flow-Launcher.Flow-Launcher','M2Team.NanaZip','QL-Win.QuickLook',
    'Opera.OperaGX','Gyan.FFmpeg','yt-dlp.yt-dlp','AutoHotkey.AutoHotkey','Notion.Notion'
)

$local = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
$winget = Join-Path $local 'Microsoft\WindowsApps\winget.exe'

function Test-BarqCommunitySource([string]$Json,[string]$Name) {
    try { $source = ConvertFrom-Json -InputObject $Json } catch { return $false }
    if ($source -isnot [pscustomobject]) { return $false }
    return $source.Name -ceq $Name -and $source.Type -ceq 'Microsoft.PreIndexed.Package' -and
        $source.Arg -ceq 'https://cdn.winget.microsoft.com/cache' -and
        $source.Identifier -ceq 'Microsoft.Winget.Source_8wekyb3d8bbwe' -and
        'StoreOrigin' -cin $source.TrustLevel
}

function Get-BarqInstallerRegistration {
    Get-AppxPackage -Name Microsoft.DesktopAppInstaller | Where-Object PackageFamilyName -CEQ 'Microsoft.DesktopAppInstaller_8wekyb3d8bbwe'
}

function Test-BarqWinGetAlias {
    Test-Path -LiteralPath $winget -PathType Leaf
}

function Test-BarqNetworkAvailable {
    [Net.NetworkInformation.NetworkInterface]::GetIsNetworkAvailable()
}

function Invoke-BarqWinGetProbe([string]$Arguments,[int]$TimeoutSeconds) {
    $launch = [Diagnostics.ProcessStartInfo]::new($winget,$Arguments)
    $launch.UseShellExecute = $false
    $launch.WorkingDirectory = [Environment]::SystemDirectory
    $launch.CreateNoWindow = $true
    $launch.RedirectStandardOutput = $true
    $launch.RedirectStandardError = $true
    $process = [Diagnostics.Process]::Start($launch)
    try {
        $output = $process.StandardOutput.ReadToEndAsync()
        $null = $process.StandardError.ReadToEndAsync()
        if (!$process.WaitForExit($TimeoutSeconds * 1000)) {
            if (!$process.HasExited) { $process.Kill() }
            return [pscustomobject]@{exitCode=$null; output=''}
        }
        if (!$output.Wait(500)) { return [pscustomobject]@{exitCode=$null; output=''} }
        return [pscustomobject]@{exitCode=$process.ExitCode; output=$output.Result}
    } finally { $process.Dispose() }
}

if ($Action -eq 'Readiness') {
    if ($Id -or $BatchIds -or $ListPath -or $ReceiptPath) { throw 'Readiness takes no package IDs or paths.' }
    $readiness = [pscustomobject]@{client='WingetClientUnknown'; source='WingetSourceNotChecked'}
    try { $registration = @(Get-BarqInstallerRegistration) } catch { return $readiness }
    if (!$registration.Count) {
        $readiness.client = 'WingetInstallerUnregistered'
        return $readiness
    }
    try {
        if (!(Test-BarqWinGetAlias)) {
            $readiness.client = 'WingetAliasUnavailable'
            return $readiness
        }
        $version = Invoke-BarqWinGetProbe '--version' 3
        if ($version.exitCode -ne 0 -or $version.output.Trim() -notmatch '^v?\d+(?:\.\d+){1,3}(?:[-+][A-Za-z0-9.-]+)?$') {
            $readiness.client = 'WingetClientUnavailable'
            return $readiness
        }
    } catch {
        $readiness.client = 'WingetClientUnavailable'
        return $readiness
    }
    $readiness.client = 'WingetClientResponded'
    try {
        $source = Invoke-BarqWinGetProbe 'source export --name winget --disable-interactivity' 4
        $readiness.source = 'WingetSourceUnavailable'
        if ($source.exitCode -ne 0) { return $readiness }
        if (!(Test-BarqCommunitySource $source.output 'winget')) {
            $readiness.source = 'WingetSourceUnexpected'
            return $readiness
        }
        if (!(Test-BarqNetworkAvailable)) {
            $readiness.source = 'WingetSourceNoNetwork'
            return $readiness
        }
        $probe = Invoke-BarqWinGetProbe 'search --id 7zip.7zip --exact --source winget --disable-interactivity' 8
        $readiness.source = switch ($probe.exitCode) {
            0 { 'WingetSourceResponded' }
            -1978335162 { 'WingetSourceAgreementRequired' }
            default { 'WingetSourceUnavailable' }
        }
    } catch { $readiness.source = 'WingetSourceUnavailable' }
    return $readiness
}

if ($ReceiptPath -and $Action -notin 'Check','Install','InstallBatch','Uninstall') { throw 'This action does not create a WinGet run.' }
if (($Action -in 'ReadList','SaveList') -ne [bool]$ListPath) { throw 'Provide a path only when reading or saving an install list.' }
$requested = if ($Action -eq 'ReadList') {
    if ($Id -or $BatchIds) { throw 'Provide the install list path only.' }
    if ([IO.FileInfo]::new($ListPath).Length -gt 16384) { throw 'Install list exceeds 16 KiB.' }
    $json = [IO.File]::ReadAllText($ListPath).TrimStart()
    if (!$json.StartsWith('{',[StringComparison]::Ordinal)) { throw 'Unsupported Barq install list.' }
    $list = ConvertFrom-Json -InputObject $json
    if (!$list -or $list.kind -cne 'BarqInstallList' -or
        ($list.schemaVersion -isnot [int] -and $list.schemaVersion -isnot [long]) -or $list.schemaVersion -ne 1 -or
        @($list.PSObject.Properties).Count -ne 3 -or $list.packageIds -isnot [Array] -or
        @($list.packageIds | Where-Object { $_ -isnot [string] }).Count) { throw 'Unsupported Barq install list.' }
    # Older lists can still name an app that left the catalog.
    $list.packageIds | Where-Object { $_ -cne 'Tonec.InternetDownloadManager' }
} elseif ($Action -in 'InstallBatch','SaveList') {
    if ($Id -or !$BatchIds) { throw 'Provide an install list using BatchIds.' }
    $BatchIds.Split(',')
} else {
    if ($BatchIds) { throw 'BatchIds is only supported for install lists.' }
    $Id
}
if ($Action -eq 'UpgradeAll') {
    if ($Id -or $BatchIds) { throw 'UpgradeAll takes no package IDs.' }
    $requested = $catalog.id
}
$packages = @($catalog | Where-Object { $_.id -cin $requested })
if (!$packages.Count -or $packages.Count -ne @($requested).Count) {
    throw 'Select unique exact package IDs from the Barq catalog.'
}
if ($Action -eq 'ReadList') { return $packages }
if ($Action -eq 'SaveList') {
    $path = [IO.Path]::GetFullPath($ListPath)
    if ([IO.File]::Exists($path)) { throw 'Choose a new install list filename.' }
    $json = [ordered]@{kind='BarqInstallList'; schemaVersion=1; packageIds=@($packages.id)} | ConvertTo-Json
    $temp = $path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        [IO.File]::WriteAllText($temp, $json + [Environment]::NewLine)
        [IO.File]::Move($temp,$path)
    } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
    return
}
$sourceName = $packages[0].source
# A confirmed list installs unattended. A single app keeps its own installer window,
# which also serves apps whose installer cannot run silently.
$installMode = if ($Action -eq 'InstallBatch') {
    '--silent','--accept-package-agreements','--accept-source-agreements','--disable-interactivity'
} else { @('--interactive') }

function Assert-BarqWinGetSource {
    if (!(Test-BarqWinGetAlias)) {
        throw 'WinGet is unavailable for this account. Install or enable Microsoft App Installer in Windows.'
    }
    $sourceJson = & $winget source export --name $sourceName --disable-interactivity
    if ($LASTEXITCODE -ne 0) { throw 'WinGet could not export the catalog source.' }
    if (!(Test-BarqCommunitySource ($sourceJson -join "`n") $sourceName)) {
        throw 'The configured WinGet source does not match the Microsoft community source. Review winget source list.'
    }
}

function Invoke-BarqCatalogCommand([string[]]$Arguments) {
    & $winget @Arguments | Out-Host
    return [int]$LASTEXITCODE
}

function Read-BarqInstalledState($Row,[string[]]$Selection) {
    $Row.listCode = Invoke-BarqCatalogCommand (@('list') + $Selection + '--disable-interactivity')
    $Row.installed = switch ($Row.listCode) {
        0 { 'Installed' }
        -1978335212 { 'Absent' }
        default { 'Unknown' }
    }
}

# One administrator approval for a whole list. The elevated side is Windows PowerShell with the text below and nothing from this
# folder. It starts Microsoft's signed WinGet from the protected package folder, never the alias in the account folder, and
# reports through HKLM, where only an administrator can write.
$elevatedInstall = @'
$ErrorActionPreference = 'Stop'
if ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value -cne '{sid}') { exit 5 }
$home1 = Join-Path $env:ProgramFiles 'WindowsApps\Microsoft.DesktopAppInstaller_'
$found = @(Get-AppxPackage -Name Microsoft.DesktopAppInstaller | Where-Object { $_.PackageFamilyName -ceq 'Microsoft.DesktopAppInstaller_8wekyb3d8bbwe' })[0]
$tool = Join-Path $found.InstallLocation 'winget.exe'
if (!$tool.StartsWith($home1,[StringComparison]::OrdinalIgnoreCase)) { exit 6 }
$signature = Get-AuthenticodeSignature -LiteralPath $tool
if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notlike '*O=Microsoft Corporation*') { exit 6 }
$key = [Microsoft.Win32.Registry]::LocalMachine.CreateSubKey('SOFTWARE\Barq\InstallRun')
foreach ($name in $key.GetValueNames()) { $key.DeleteValue($name) }
$key.SetValue('#ticket','{ticket}')
foreach ($id in '{ids}'.Split(',')) {
    $owner = Get-Process -Id {owner} -ErrorAction SilentlyContinue
    if (!$owner -or $owner.StartTime.ToUniversalTime().Ticks -ne {started}) { break }
    $key.SetValue('#current',$id)
    & $tool install --id $id --exact --source '{source}' --silent --accept-package-agreements --accept-source-agreements --disable-interactivity --no-upgrade | Out-Null
    $key.SetValue($id,[string]$LASTEXITCODE)
    if ($LASTEXITCODE -in {restart}) { break }
}
exit 0
'@
$restartCodes = 1641,3010,-1978334967,-1978334966,-1978334965
function Start-BarqElevatedInstall([string[]]$Ids) {
    $self = [Diagnostics.Process]::GetCurrentProcess()
    try { $started = $self.StartTime.ToUniversalTime().Ticks } finally { $self.Dispose() }
    $ticket = [guid]::NewGuid().ToString('N')
    $text = $elevatedInstall.Replace('{sid}',[Security.Principal.WindowsIdentity]::GetCurrent().User.Value).Replace('{ticket}',$ticket).Replace('{ids}',($Ids -join ',')).
        Replace('{owner}',[string]$PID).Replace('{started}',[string]$started).Replace('{source}',$sourceName).Replace('{restart}',($restartCodes -join ','))
    if ($text.Contains([string][char]34) -or $text.Length -gt 30000) { throw 'Unexpected elevated command.' }
    $shell = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
    $process = Start-Process -FilePath $shell -Verb RunAs -WindowStyle Hidden -PassThru -WorkingDirectory ([Environment]::SystemDirectory) -ArgumentList ('-NoLogo -NoProfile -NonInteractive -Command "' + $text + '"')
    # Keeps the exit code readable after the process ends.
    $null = $process.Handle
    @{ process=$process; ticket=$ticket }
}
function Set-BarqOutcome($Row,[string[]]$Selection,[string]$Desired) {
    $Row.outcome = if ($Row.operationCode -in $restartCodes) {'RestartRequired'}
        elseif ($Row.operationCode -in 1602,-1978334964,-1978335126) {'Cancelled'}
        elseif ($Row.operationCode -in 0,-1978335135,-1978334963) {'Unknown'}
        else {'Failed'}
    Save-BarqWinGetRun $ReceiptPath $run
    Read-BarqInstalledState $Row $Selection
    if ($Row.outcome -eq 'Unknown' -and $Row.installed -eq $Desired) {
        $Row.outcome = if ($Row.operationCode -eq 0) { 'Verified' } else { 'AlreadySatisfied' }
    } elseif ($Row.outcome -eq 'Unknown' -and $Row.installed -ne 'Unknown') { $Row.outcome = 'Failed' }
    Save-BarqWinGetRun $ReceiptPath $run
}
# Returns the packages that still need the ordinary, one by one install.
function Invoke-BarqAdminBatch($Packages) {
    $left = @(foreach ($package in $Packages) {
        $row = $run.rows | Where-Object id -CEQ $package.id
        $row.outcome = 'Working'
        Save-BarqWinGetRun $ReceiptPath $run
        Read-BarqInstalledState $row @('--id',$package.id,'--exact','--source',$package.source)
        $row.outcome = if ($row.installed -eq 'Installed') { 'AlreadySatisfied' } elseif ($run.retry -and $row.installed -eq 'Unknown') { 'Unknown' } else { 'Pending' }
        Save-BarqWinGetRun $ReceiptPath $run
        if ($row.outcome -eq 'Pending') { $package }
    })
    if ($left.Count -lt 2) { return $left }
    Write-Host "`nWindows asks for permission once. It covers these $($left.Count) apps:"
    $left | ForEach-Object { Write-Host "  $($_.name)" }
    try { $work = Start-BarqElevatedInstall @($left.id) }
    catch [InvalidOperationException] {
        # The user said no. Nothing was installed, and asking again for every app would ignore that answer.
        foreach ($package in $left) { ($run.rows | Where-Object id -CEQ $package.id).outcome = 'Cancelled' }
        $run.status = 'Cancelled'
        return
    }
    $repeat = @()
    $waiting = @($left)
    do {
        $ended = $work.process.WaitForExit(1000)
        $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Barq\InstallRun')
        if (!$key) { continue }
        try {
            if ($key.GetValue('#ticket') -cne $work.ticket) { continue }
            $now = $key.GetValue('#current')
            foreach ($package in @($waiting)) {
                $row = $run.rows | Where-Object id -CEQ $package.id
                $code = $key.GetValue($package.id)
                if ($null -eq $code) {
                    if ($package.id -ceq $now -and $row.outcome -ne 'Working') { $row.outcome = 'Working'; Save-BarqWinGetRun $ReceiptPath $run; Write-Host "`n--- $($package.name) ---" }
                    continue
                }
                $waiting = @($waiting | Where-Object id -CNE $package.id)
                # This installer refuses administrators. It gets an ordinary try after the others.
                if ([int]$code -eq -1978335146) { $row.outcome = 'Pending'; $repeat += $package; continue }
                $row.operationCode = [int]$code
                Set-BarqOutcome $row @('--id',$package.id,'--exact','--source',$package.source) 'Installed'
                Write-Host "$($package.name): $($row.outcome)"
            }
        } finally { $key.Dispose() }
    } until ($ended)
    # A different administrator account, or a WinGet that could not be trusted, installs nothing. The ordinary way still works.
    if ($work.process.ExitCode -in 5,6) { return $left }
    foreach ($package in $waiting) { $row = $run.rows | Where-Object id -CEQ $package.id; if ($row.outcome -eq 'Working') { $row.outcome = 'Unknown' } }
    if (@($run.rows | Where-Object outcome -EQ 'RestartRequired').Count) { $run.status = 'Completed'; return }
    return $repeat
}
function Invoke-BarqTrackedPackage($Row,$Package) {
    $selection = @('--id',$Package.id,'--exact','--source',$Package.source)
    $desired = if ($Action -eq 'Uninstall') { 'Absent' } else { 'Installed' }
    $Row.outcome = 'Working'
    Save-BarqWinGetRun $ReceiptPath $run
    Read-BarqInstalledState $Row $selection
    if ($Action -eq 'Check') {
        $Row.outcome = if ($Row.installed -eq 'Unknown') { 'Unknown' } else { 'Checked' }
        return
    }
    if ($Row.installed -eq $desired) { $Row.outcome = 'AlreadySatisfied'; return }
    if ($run.retry -and $Row.installed -eq 'Unknown') { $Row.outcome = 'Unknown'; return }
    $Row.installed = 'Unknown'
    $Row.listCode = $null
    Save-BarqWinGetRun $ReceiptPath $run
    $Row.operationCode = if ($Action -eq 'Uninstall') {
        Invoke-BarqCatalogCommand (@('uninstall') + $selection + '--interactive')
    } else {
        Invoke-BarqCatalogCommand (@('install') + $selection + $installMode + '--no-upgrade')
    }
    Set-BarqOutcome $Row $selection $desired
}

if ($ReceiptPath) {
    Import-Module (Join-Path $PSScriptRoot 'lib\Barq.WinGetRuns.psm1')
    $lock = $null
    $claimed = $false
    try {
        $lock = [IO.File]::Open((Join-Path (Split-Path -Parent $ReceiptPath) 'Operation.lock'),
            [IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
        $run = Read-BarqWinGetRun $ReceiptPath $catalog.id
        if ($run.status -cne 'Queued' -or $run.action -cne $Action -or
            (($run.targets | Sort-Object) -join ',') -cne (($packages.id | Sort-Object) -join ',')) {
            throw 'WinGet run does not match the launching request.'
        }
        $claimed = $true
        $process = [Diagnostics.Process]::GetCurrentProcess()
        try { $run.workerStarted = $process.StartTime.ToUniversalTime().Ticks } finally { $process.Dispose() }
        $run.workerId = $PID
        $run.status = 'Running'
        Save-BarqWinGetRun $ReceiptPath $run
        Assert-BarqWinGetSource
        # Apps that need an administrator go first, while the user is still at the PC to answer the one question.
        if ($Action -eq 'InstallBatch') {
            $admin = @($packages | Where-Object id -CNotIn $accountInstalls)
            $again = @(if ($admin.Count) { Invoke-BarqAdminBatch $admin })
            $packages = @(if ($run.status -eq 'Running') { $again; $packages | Where-Object id -CIn $accountInstalls })
        }
        foreach ($package in $packages) {
            $row = $run.rows | Where-Object id -CEQ $package.id
            Write-Host "`n--- $($package.name) ---"
            try { Invoke-BarqTrackedPackage $row $package }
            catch {
                if ($row.outcome -eq 'Working') { $row.outcome = 'Unknown' }
                Write-Host $_.Exception.Message
            }
            Save-BarqWinGetRun $ReceiptPath $run
            if ($row.outcome -eq 'Cancelled') { $run.status = 'Cancelled'; break }
            if ($row.outcome -eq 'RestartRequired') { break }
        }
        if ($run.status -eq 'Running') { $run.status = 'Completed' }
    } catch {
        if (!$claimed) { throw }
        $run.status = 'Blocked'
        Write-Host $_.Exception.Message
    } finally {
        try { if ($claimed) { Save-BarqWinGetRun $ReceiptPath $run } }
        finally { if ($lock) { $lock.Dispose() } }
    }
    return $run
}

if ($Action -eq 'UpgradeAll') {
    # Pinned packages and packages with an unknown version stay untouched. The window stays open for the results.
    $host.UI.RawUI.WindowTitle = 'Barq - Update all apps'
    $folder = [IO.Directory]::CreateDirectory((Join-Path $local 'Barq\WinGetRuns')).FullName
    $lock = $null
    try {
        $lock = [IO.File]::Open((Join-Path $folder 'Operation.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
        Assert-BarqWinGetSource
        $quiet = '--source',$sourceName,'--silent','--accept-package-agreements','--accept-source-agreements','--disable-interactivity'
        # Account apps first, without an administrator. Then one approval covers the rest.
        & $winget upgrade --all --scope user @quiet
        $text = $elevatedInstall.Substring(0,$elevatedInstall.IndexOf('$key = [')).Replace('{sid}',[Security.Principal.WindowsIdentity]::GetCurrent().User.Value) +
            '& $tool upgrade --all ' + ($quiet -join ' ') + "`r`nexit `$LASTEXITCODE"
        if ($text.Contains([string][char]34)) { throw 'Unexpected elevated command.' }
        Write-Host "`nWindows asks for permission once for the remaining apps. A second window shows their progress."
        try {
            $rest = Start-Process -FilePath (Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe') -Verb RunAs -PassThru -Wait -WorkingDirectory ([Environment]::SystemDirectory) -ArgumentList ('-NoLogo -NoProfile -Command "' + $text + '"')
            $upgradeCode = $rest.ExitCode
            if ($upgradeCode -in 5,6) { & $winget upgrade --all @quiet; $upgradeCode = $LASTEXITCODE }
        } catch [InvalidOperationException] { $upgradeCode = 'permission refused' }
        Write-Host "`nWinGet exit code: $upgradeCode"
        Write-Host "`nStill waiting for an update:"
        & $winget upgrade --source $sourceName --disable-interactivity
    } catch { Write-Host $_.Exception.Message }
    finally { if ($lock) { $lock.Dispose() } }
    $null = Read-Host "`nPress Enter to close"
    return
}
Assert-BarqWinGetSource
function Invoke-CatalogPackage($Package) {
    $selection = @('--id', $Package.id, '--exact', '--source', $Package.source)
    $installCode = 0
    $uninstallCode = $null
    if ($Action -in 'Install','InstallBatch') {
        & $winget install @selection @installMode --no-upgrade
        $installCode = $LASTEXITCODE
        Write-Host "`nWinGet install exit code: $installCode"
    }
    if ($Action -eq 'Uninstall') {
        & $winget uninstall @selection --interactive
        $uninstallCode = $LASTEXITCODE
        Write-Host "`nWinGet uninstall exit code: $uninstallCode"
    }

    Write-Host "`nInstalled package check for $($Package.id)"
    & $winget list @selection
    $listCode = $LASTEXITCODE
    Write-Host "WinGet list exit code: $listCode"
    [pscustomobject]@{id=$Package.id; action=$Action; installExitCode=$installCode; uninstallExitCode=$uninstallCode; listExitCode=$listCode}
}

foreach ($package in $packages) {
    if ($Action -eq 'InstallBatch') { Write-Host "`n--- $($package.name) ---" }
    Invoke-CatalogPackage $package
}
