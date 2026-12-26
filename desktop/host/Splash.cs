using System.Drawing.Drawing2D;

namespace Barq;

// Covers the first moments while Windows starts the browser engine, which cannot draw anything yet.
internal sealed class Splash : Control
{
    private readonly System.Windows.Forms.Timer timer = new() { Interval = 15 };
    private readonly long started = Environment.TickCount64;
    private readonly Bitmap logo;

    public Splash(Color back)
    {
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
        BackColor = back;
        Dock = DockStyle.Fill;
        using var icon = System.Drawing.Icon.ExtractIcon(Application.ExecutablePath, 0, 256) ?? SystemIcons.Application;
        logo = icon.ToBitmap();
        timer.Tick += (_, _) => Invalidate();
        timer.Start();
    }

    protected override void OnPaint(PaintEventArgs args)
    {
        var canvas = args.Graphics;
        var scale = DeviceDpi / 96f;
        var time = (Environment.TickCount64 - started) / 1000f;
        canvas.SmoothingMode = SmoothingMode.AntiAlias;
        canvas.InterpolationMode = InterpolationMode.HighQualityBicubic;
        canvas.TranslateTransform(ClientSize.Width / 2f, ClientSize.Height / 2f);
        var size = (92 + 4 * MathF.Sin(time * 4)) * scale;
        canvas.DrawImage(logo, -size / 2, -size / 2, size, size);
        var ring = 88 * scale;
        using var track = new Pen(Color.FromArgb(48, 255, 212, 59), 2 * scale);
        using var arc = new Pen(Color.FromArgb(255, 212, 59), 3 * scale) { StartCap = LineCap.Round, EndCap = LineCap.Round };
        canvas.DrawEllipse(track, -ring, -ring, ring * 2, ring * 2);
        canvas.DrawArc(arc, -ring, -ring, ring * 2, ring * 2, time * 300 % 360, 95 + 45 * MathF.Sin(time * 3));
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing) { timer.Dispose(); logo.Dispose(); }
        base.Dispose(disposing);
    }
}
