namespace Barq;

// The page sends an ID. Only addresses compiled here can open.
internal static class Links
{
    private static readonly Dictionary<string, string> Pages = new()
    {
        ["barq"] = "https://github.com/iKeen27/barq",
        // Owner accounts
        ["keenDiscord"] = "https://discord.gg/sZvmJPQEXq",
        ["keenTiktok"] = "https://www.tiktok.com/@ikeen0x",
        ["keenX"] = "https://x.com/ikeen__",
        ["winutil"] = "https://github.com/ChrisTitusTech/winutil",
        ["massgrave"] = "https://massgrave.dev/",
        // Board and GPU makers
        ["asus"] = "https://www.asus.com/support/download-center/",
        ["msi"] = "https://www.msi.com/support/download",
        ["gigabyte"] = "https://www.gigabyte.com/Support",
        ["asrock"] = "https://www.asrock.com/support/index.asp",
        ["nvidia"] = "https://www.nvidia.com/en-us/software/nvidia-app/",
        ["amd"] = "https://www.amd.com/en/support/download/drivers.html",
        ["intel"] = "https://www.intel.com/content/www/us/en/download-center/home.html",
        // Tools with no trusted WinGet package
        ["tiktok"] = "https://www.tiktok.com/studio/download",
        ["memtest"] = "https://memtest.org",
        ["cru"] = "https://www.monitortests.com/forum/Thread-Custom-Resolution-Utility-CRU",
        ["occt"] = "https://www.ocbase.com/download-personal",
        ["ycruncher"] = "https://www.numberworld.org/y-cruncher/",
        ["corecycler"] = "https://github.com/sp00n/corecycler",
        ["zentimings"] = "https://github.com/irusanov/ZenTimings",
        ["inspector"] = "https://github.com/Orbmu2k/nvidiaProfileInspector",
        ["dlss"] = "https://github.com/beeradmoore/dlss-swapper",
        ["lossless"] = "https://store.steampowered.com/app/993090/Lossless_Scaling/",
        ["iperf"] = "https://iperf.fr/iperf-download.php",
        ["lasso"] = "https://bitsum.com/",
        // BIOS guide sources
        ["recoverykey"] = "https://account.microsoft.com/devices/recoverykey",
        ["srcMemory"] = "https://www.tweaktown.com/news/113687/tests-show-ryzen-7-9800x3d-gains-only-2-percent-more-performance-in-games-jumping-from-ddr5-4800-to-ddr5-8000/index.html",
        ["srcRebar"] = "https://www.techpowerup.com/review/nvidia-pci-express-resizable-bar-performance-test/27.html",
        ["srcMicrocode"] = "https://www.tomshardware.com/pc-components/cpus/raptor-lake-instability-saga-continues-as-intel-releases-0x12f-update-to-fix-vmin-instability",
        ["srcEcores"] = "https://www.techpowerup.com/review/rtx-4090-53-games-core-i9-13900k-e-cores-enabled-vs-disabled/",
        ["srcSoc"] = "https://www.tomshardware.com/news/amd-issues-follow-up-statement-on-ryzen-burnout-issues-limits-soc-voltages",
        ["srcPbo"] = "https://www.amd.com/en/products/software/ryzen-master.html",
        ["srcTdp"] = "https://www.tomshardware.com/pc-components/cpus/ryzen-7-9700x-and-ryzen-5-9600x-gaming-performance-dont-benefit-from-a-higher-tdp-105w-tdp-mode-tested-in-three-modern-games",
        ["src200s"] = "https://www.tomshardware.com/pc-components/cpus/we-tested-intels-unreleased-200s-boost-feature-7-percent-higher-gaming-performance-thanks-to-memory-overclocking-now-covered-by-the-warranty",
        ["srcVanguard"] = "https://support.riotgames.com/en-us/riot/performance/vanguard-pre-check",
        ["srcFaceit"] = "https://www.faceit.com/en/news/faceit-rollout-of-tpm-secure-boot-iommu-and-vbs"
    };

    internal static string Get(string? id) => id != null && Pages.TryGetValue(id, out var url) ? url : throw new ArgumentException();
}
