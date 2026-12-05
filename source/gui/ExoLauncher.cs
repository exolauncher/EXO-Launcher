using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Threading;
using System.Windows.Forms;
using System.Web.Script.Serialization;
[assembly: AssemblyTitle("EXO Launcher")]
[assembly: AssemblyProduct("FuzeEXO")]
[assembly: AssemblyCompany("FuzeEXO")]
[assembly: AssemblyDescription("Game launcher and shader warmup for EXO Renderer")]
[assembly: AssemblyVersion("2026.12.5.1")]
[assembly: AssemblyFileVersion("2026.12.5.1")]
[assembly: AssemblyInformationalVersion("2026.12.05.1")]
internal static class ExoLauncher
{
    internal const string Play = "EXO Launcher.cmd";
    internal const string Warm = "EXO Warm Shaders.cmd";
    internal const string FluxerText = "Join us on Fluxer";
    internal const string FluxerUrl = "https://fluxer.gg/Yv8QJflD";
    internal static readonly string Root = AppDomain.CurrentDomain.BaseDirectory.TrimEnd(Path.DirectorySeparatorChar);
    internal static readonly Color Back = Color.FromArgb(12, 20, 29);
    internal static readonly Color TextColor = Color.FromArgb(239, 247, 249);
    internal static readonly Color Green = Color.FromArgb(137, 242, 200);
    internal const string MovieHelp = "Skips non-looping videos. Use the in-game Skip prompt for story scenes.";
    internal const string ConsoleHelp = "Choose the game's console profile for Play and Warm shaders. Conflicting output settings are adjusted with a backup. F1 Apply saves graphics and controls for later launches.";
    [STAThread]
    private static int Main(string[] args)
    {
        if (args.Length > 0 && args[0] == "--check")
        {
            // A fixture exception must produce diagnostic evidence instead of
            // entering a modal WinForms exception dialog outside its deadline.
            Application.SetUnhandledExceptionMode(UnhandledExceptionMode.ThrowException);
            AppDomain.CurrentDomain.UnhandledException += delegate(object sender, UnhandledExceptionEventArgs e)
            { LauncherCheck.RecordUnhandled(e.ExceptionObject); };
        }
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        if (args.Length > 0)
        {
            if (args[0] == "--check" && args.Length <= 2)
                return LauncherCheck.Run(args.Length == 2 ? args[1] : Path.Combine(Path.GetTempPath(), "EXO-Launcher-Check"));
            if (LauncherCheck.IsFixture(Root)) return LauncherCheck.Child(args);
            return 2;
        }
        string prefs = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "EXO Launcher", "skip-prerecorded.txt");
        using (var window = new LauncherWindow(Root, prefs, false)) Application.Run(window);
        return 0;
    }
    internal static string PackageRoot(string folder)
    {
        string full = Path.GetFullPath(folder);
        if (File.Exists(Path.Combine(full, "Tools", "Setup-EXO.ps1"))) return full;
        if (String.Equals(Path.GetFileName(full), "EXO-Launcher", StringComparison.OrdinalIgnoreCase))
        {
            var parent = Directory.GetParent(full);
            if (parent != null) return parent.FullName;
        }
        return full;
    }
    internal static string QuoteArgument(string value)
    {
        var result = new System.Text.StringBuilder("\"");
        int slashes = 0;
        foreach (char c in value)
        {
            if (c == '\\') { ++slashes; continue; }
            result.Append('\\', c == '"' ? slashes * 2 + 1 : slashes);
            result.Append(c); slashes = 0;
        }
        result.Append('\\', slashes * 2).Append('"');
        return result.ToString();
    }
    internal static string SavedGame(string folder)
    {
        string file = Path.Combine(PackageRoot(folder), "EXO-Launcher", "game-folder.txt");
        if (!File.Exists(file)) return null;
        if (new FileInfo(file).Length > 32768) throw new InvalidDataException("The saved game-folder selection is invalid. Choose Change game folder.");
        string value = File.ReadAllText(file).Trim();
        return value.Length == 0 ? null : value;
    }
    internal static bool NeedsFirstSelection(string folder)
    {
        try { return SavedGame(folder) == null; }
        catch (IOException) { return false; }
        catch (UnauthorizedAccessException) { return false; }
    }
    internal static bool ReadMovies(string file)
    {
        try
        {
            if (File.Exists(file)) return File.ReadAllText(file).Trim() != "0";
            string previous = Path.Combine(Path.GetDirectoryName(file), "Hydra", Path.GetFileName(file));
            if (!File.Exists(previous)) return true;
            string stored = File.ReadAllText(previous).Trim();
            if (stored != "0" && stored != "1") return true;
            bool skip = stored == "1";
            try { SaveMovies(file, skip, false); }
            catch (IOException) { return skip; }
            catch (UnauthorizedAccessException) { return skip; }
            return File.ReadAllText(file).Trim() != "0";
        }
        catch (IOException) { return true; }
        catch (UnauthorizedAccessException) { return true; }
    }
    internal static void SaveMovies(string file, bool value, bool replaceExisting = true)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(file));
        string tmp = file + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try
        {
            File.WriteAllText(tmp, value ? "1" : "0");
            try { File.Move(tmp, file); }
            catch (IOException)
            {
                if (!File.Exists(file)) throw;
                if (replaceExisting) File.Replace(tmp, file, null);
            }
        }
        finally { if (File.Exists(tmp)) File.Delete(tmp); }
    }
    internal static string WarmCachePreference(string moviePreference)
    {
        return Path.Combine(Path.GetDirectoryName(moviePreference), "keep-warm-cache.txt");
    }
    internal static bool ReadKeepWarmCache(string file)
    {
        try { return File.Exists(file) && new FileInfo(file).Length <= 16 && File.ReadAllText(file).Trim() == "1"; }
        catch (IOException) { return false; }
        catch (UnauthorizedAccessException) { return false; }
    }
    internal static string ConsolePreference(string moviePreference)
    {
        return Path.Combine(Path.GetDirectoryName(moviePreference), "console-profile.txt");
    }
    internal static bool ValidConsoleProfile(string value) { return value == "series-s" || value == "series-x"; }
    internal static string ReadConsoleProfile(string file)
    {
        try
        {
            if (!File.Exists(file) || new FileInfo(file).Length > 32) return "series-s";
            string value = File.ReadAllText(file).Trim();
            return ValidConsoleProfile(value) ? value : "series-s";
        }
        catch (IOException) { return "series-s"; }
        catch (UnauthorizedAccessException) { return "series-s"; }
    }
    internal static void SaveConsoleProfile(string file, string value)
    {
        if (!ValidConsoleProfile(value)) throw new ArgumentException("Choose Xbox Series S or Xbox Series X.");
        Directory.CreateDirectory(Path.GetDirectoryName(file));
        string temporary = file + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try
        {
            File.WriteAllText(temporary, value);
            try { File.Move(temporary, file); }
            catch (IOException)
            {
                if (!File.Exists(file)) throw;
                File.Replace(temporary, file, null);
            }
        }
        finally { if (File.Exists(temporary)) File.Delete(temporary); }
    }
    internal static string CreatePlayReport(string folder, bool fixture)
    {
        string id = DateTime.UtcNow.ToString("yyyyMMdd-HHmmss") + "-" + Guid.NewGuid().ToString("N");
        string[] roots = fixture ? new[] { Path.Combine(folder, "Diagnostics") } : new[] {
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "EXO Launcher", "Diagnostics"),
            Path.Combine(Path.GetTempPath(), "EXO Launcher", "Diagnostics") };
        foreach (string root in roots)
        {
            try
            {
                string report = Path.Combine(root, id, "crash-report.txt");
                Directory.CreateDirectory(Path.GetDirectoryName(report));
                File.WriteAllText(report, "EXO launch report\r\nStarted UTC: " + DateTime.UtcNow.ToString("o") +
                    "\r\nThe launcher started preparation. Detailed runtime evidence will appear here if preparation reaches the Play runner.\r\n");
                return report;
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
            catch (ArgumentException) { }
            catch (NotSupportedException) { }
        }
        return null;
    }
    internal static string ExitHex(int code) { return "0x" + unchecked((uint)code).ToString("X8"); }
    internal static string PlayExitMessage(int code, bool reportAvailable, string stage = null)
    {
        if (code == 0) return "";
        string details = " (" + ExitHex(code) + "; code " + code + ").";
        string help = reportAvailable ? " Open the crash report for details." : " A crash report could not be saved.";
        if (code == unchecked((int)0xC0000005)) return (stage == "runtime" ? "Runtime access violation" :
            stage == "preparation" ? "Preparation access violation" : "Access violation") + details + help;
        if (code == 130 || code == 1223 || code == unchecked((int)0xC000013A)) return "Play cancelled" + details;
        return "Play stopped" + details + help;
    }
    internal static string ReportStage(string report, int code)
    {
        try
        {
            string file = Path.Combine(Path.GetDirectoryName(report), "session.json");
            if (!File.Exists(file) || new FileInfo(file).Length > 65536) return null;
            var record = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(File.ReadAllText(file));
            if (!record.ContainsKey("exit_signed") || Convert.ToInt32(record["exit_signed"]) != code || !record.ContainsKey("stage")) return null;
            string stage = record["stage"] as string;
            return stage == "runtime" || stage == "preparation" ? stage : null;
        }
        catch (Exception) { return null; }
    }
    internal static Process StartWrapper(string folder, string name, bool skip, bool fixture, string progressFile, bool keepWarmCache = false, string playReport = null, string playPointer = null, string consoleProfile = "series-s")
    {
        if (name != Play && name != Warm) throw new ArgumentException("Unknown launcher command.");
        if (!ValidConsoleProfile(consoleProfile)) throw new ArgumentException("Choose Xbox Series S or Xbox Series X.");
        if (!File.Exists(Path.Combine(folder, name))) throw new FileNotFoundException("Could not find " + name + " beside EXO Launcher.exe.");
        var info = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "cmd.exe"), "/d /v:off /c call \".\\" + name + "\"");
        info.UseShellExecute = false;
        info.WorkingDirectory = folder;
        info.CreateNoWindow = fixture;
        string game = SavedGame(folder);
        if (game != null)
        {
            if (!Path.IsPathRooted(game) || !File.Exists(Path.Combine(game, "game_scarlett_master.exe")))
                throw new InvalidDataException("The selected game folder is unavailable. Choose Change game folder.");
            game = Path.GetFullPath(game);
            info.EnvironmentVariables["EXO_GAME_DIR"] = game;
            info.EnvironmentVariables["VICTORY_GAME_DIR"] = game;
        }
        else if (!fixture) throw new InvalidDataException("Select your game folder before playing.");
        info.EnvironmentVariables["EXO_CONSOLE_PROFILE"] = consoleProfile;
        info.EnvironmentVariables["VICTORY_CONSOLE"] = consoleProfile;
        info.EnvironmentVariables["EXO_KEEP_WARM_CACHE"] = keepWarmCache ? "1" : "0";
        if (name == Play) info.EnvironmentVariables["EXO_SKIP_PRERECORDED"] = skip ? "1" : "0";
        if (name == Play && playReport != null) info.EnvironmentVariables["EXO_DIAGNOSTIC_REPORT"] = playReport;
        if (name == Play && playPointer != null) info.EnvironmentVariables["EXO_DIAGNOSTIC_POINTER"] = playPointer;
        if (name == Warm && progressFile != null) info.EnvironmentVariables["EXO_WARM_PROGRESS_FILE"] = progressFile;
        return Process.Start(info);
    }
}
// A painted glass treatment, not desktop transparency. Native control types,
// hit targets and input handling stay intact. Nothing animates or polls here.
internal static class LauncherGlass
{
    internal static readonly Color Muted = Color.FromArgb(181, 200, 209);
    internal static readonly Color Ink = Color.FromArgb(12, 45, 36);
    internal static float Scale(Control control, Graphics graphics)
    {
        var window = control.FindForm() as LauncherWindow;
        // DrawToBitmap may supply a 96-DPI HDC for controls already scaled by
        // WinForms. The unchanged fixed client width is the layout's scale.
        return window == null ? graphics.DpiX / 96f : window.ClientSize.Width / 454f;
    }
    internal static GraphicsPath Round(RectangleF r, float radius)
    {
        var path = new GraphicsPath();
        float d = Math.Max(1, Math.Min(radius * 2, Math.Min(r.Width, r.Height)));
        path.AddArc(r.X, r.Y, d, d, 180, 90);
        path.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        path.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        path.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        path.CloseFigure();
        return path;
    }
    private static void Glow(Graphics g, RectangleF r, Color color)
    {
        using (var path = new GraphicsPath())
        {
            path.AddEllipse(r);
            using (var light = new PathGradientBrush(path))
            {
                light.CenterColor = color;
                light.SurroundColors = new[] { Color.FromArgb(0, color) };
                g.FillPath(light, path);
            }
        }
    }
    internal static void Surface(Graphics g, RectangleF r, float radius, Color top, Color bottom, Color rim, float scale)
    {
        using (var path = Round(r, radius))
        using (var fill = new LinearGradientBrush(r, top, bottom, LinearGradientMode.Vertical))
        using (var edge = new LinearGradientBrush(r, rim, Color.FromArgb(Math.Max(12, rim.A / 4), rim), LinearGradientMode.Vertical))
        using (var pen = new Pen(edge, Math.Max(1, scale)))
        {
            g.FillPath(fill, path);
            g.DrawPath(pen, path);
        }
    }
    internal static void Backdrop(Graphics g, Size size, float scale, bool hasStatus, int footerTop)
    {
        g.SmoothingMode = SmoothingMode.AntiAlias;
        var full = new Rectangle(0, 0, size.Width, size.Height);
        using (var ground = new LinearGradientBrush(full, Color.FromArgb(24, 38, 50), Color.FromArgb(9, 16, 25), 78f))
            g.FillRectangle(ground, full);
        Glow(g, new RectangleF(-120 * scale, -165 * scale, 590 * scale, 420 * scale), Color.FromArgb(82, 84, 177, 158));
        Glow(g, new RectangleF(220 * scale, -80 * scale, 410 * scale, 490 * scale), Color.FromArgb(58, 95, 126, 200));
        Glow(g, new RectangleF(-220 * scale, size.Height - 260 * scale, 520 * scale, 410 * scale), Color.FromArgb(32, 76, 142, 156));
        Surface(g, new RectangleF(8 * scale, 8 * scale, size.Width - 16 * scale, size.Height - 16 * scale), 22 * scale,
            Color.FromArgb(12, 240, 255, 255), Color.FromArgb(2, 235, 250, 255), Color.FromArgb(52, 211, 236, 245), scale);
        // Quiet inset material separates preferences from the raised actions.
        Surface(g, new RectangleF(17 * scale, 137 * scale, 420 * scale, 170 * scale), 18 * scale,
            Color.FromArgb(51, 65, 89, 103), Color.FromArgb(38, 24, 46, 60), Color.FromArgb(54, 209, 235, 245), scale);
        using (var divider = new Pen(Color.FromArgb(20, 221, 241, 249), Math.Max(1, scale)))
        {
            g.DrawLine(divider, 29 * scale, 70 * scale, 425 * scale, 70 * scale);
            g.DrawLine(divider, 29 * scale, 198 * scale, 425 * scale, 198 * scale);
            g.DrawLine(divider, 49 * scale, 252 * scale, 425 * scale, 252 * scale);
            if (footerTop > 0) g.DrawLine(divider, 29 * scale, footerTop - 8 * scale, 425 * scale, footerTop - 8 * scale);
        }
        using (var accent = new LinearGradientBrush(new RectangleF(28 * scale, 69 * scale, 86 * scale, 2 * scale),
            Color.FromArgb(192, ExoLauncher.Green), Color.FromArgb(0, ExoLauncher.Green), LinearGradientMode.Horizontal))
            g.FillRectangle(accent, 28 * scale, 69 * scale, 86 * scale, Math.Max(1, scale));
        if (hasStatus)
        {
            Surface(g, new RectangleF(17 * scale, 353 * scale, 420 * scale, 64 * scale), 13 * scale,
                Color.FromArgb(72, 9, 24, 33), Color.FromArgb(47, 12, 29, 40), Color.FromArgb(35, 169, 204, 217), scale);
            using (var pen = new Pen(Color.FromArgb(120, ExoLauncher.Green), Math.Max(2, 2 * scale)))
            { pen.StartCap = pen.EndCap = LineCap.Round; g.DrawLine(pen, 21 * scale, 365 * scale, 21 * scale, 402 * scale); }
        }
    }
    internal static void ParentBackground(Control control, Graphics graphics)
    {
        var window = control.Parent as LauncherWindow;
        if (window == null)
        {
            using (var brush = new SolidBrush(control.Parent == null ? ExoLauncher.Back : control.Parent.BackColor))
                graphics.FillRectangle(brush, control.ClientRectangle);
            return;
        }
        GraphicsState saved = graphics.Save();
        try
        {
            graphics.SetClip(control.ClientRectangle, CombineMode.Intersect);
            graphics.TranslateTransform(-control.Left, -control.Top);
            window.PaintGlassBackground(graphics);
        }
        finally { graphics.Restore(saved); }
    }
    internal static void ButtonFace(Graphics g, Rectangle bounds, float scale, bool primary, bool enabled, bool hot, bool down)
    {
        if (bounds.Width < 4 || bounds.Height < 4) return;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        var r = new RectangleF(1, 1, bounds.Width - 3, bounds.Height - 3);
        float radius = r.Height / 2;
        Color top, bottom, rim;
        if (!enabled)
        { top = Color.FromArgb(44, 56, 65); bottom = Color.FromArgb(28, 39, 48); rim = Color.FromArgb(57, 174, 198, 208); }
        else if (primary)
        {
            top = down ? Color.FromArgb(106, 222, 178) : hot ? Color.FromArgb(198, 255, 229) : Color.FromArgb(173, 250, 215);
            bottom = down ? Color.FromArgb(53, 168, 130) : hot ? Color.FromArgb(92, 224, 179) : Color.FromArgb(71, 202, 158);
            rim = Color.FromArgb(211, 232, 255, 244);
        }
        else
        {
            top = down ? Color.FromArgb(36, 55, 67) : hot ? Color.FromArgb(79, 106, 120) : Color.FromArgb(59, 81, 96);
            bottom = down ? Color.FromArgb(23, 38, 49) : hot ? Color.FromArgb(38, 63, 77) : Color.FromArgb(28, 45, 59);
            rim = Color.FromArgb(hot ? 146 : 94, 210, 238, 247);
        }
        using (var shadowPath = Round(new RectangleF(r.X, r.Y + scale, r.Width, r.Height), radius))
        using (var shadow = new SolidBrush(Color.FromArgb(80, 0, 7, 13))) g.FillPath(shadow, shadowPath);
        Surface(g, r, radius, top, bottom, rim, scale);
        using (var path = Round(r, radius))
        {
            GraphicsState saved = g.Save();
            try
            {
                g.SetClip(path, CombineMode.Intersect);
                var sheenBounds = new RectangleF(r.X, r.Y, r.Width, r.Height * .57f);
                using (var sheen = new LinearGradientBrush(sheenBounds, Color.FromArgb(enabled && !down ? 42 : 12, Color.White),
                    Color.FromArgb(0, Color.White), LinearGradientMode.Vertical)) g.FillRectangle(sheen, sheenBounds);
                using (var inner = Round(new RectangleF(r.X + scale, r.Y + scale, r.Width - 2 * scale, r.Height - 2 * scale), Math.Max(1, radius - scale)))
                using (var pen = new Pen(Color.FromArgb(enabled ? 26 : 12, Color.White), Math.Max(1, scale))) g.DrawPath(pen, inner);
            }
            finally { g.Restore(saved); }
        }
    }
    // Documented Windows 11 frame attributes. Unsupported Windows versions keep
    // their native frame; client rendering never depends on these calls.
    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);
    private static int ColorRef(Color c) { return c.R | (c.G << 8) | (c.B << 16); }
    internal static void Frame(Form window)
    {
        if (!window.IsHandleCreated) return;
        try
        {
            bool contrast = SystemInformation.HighContrast;
            int dark = contrast ? 0 : 1, corner = contrast ? 0 : 2;
            int caption = contrast ? -1 : ColorRef(Color.FromArgb(17, 29, 40));
            int text = contrast ? -1 : ColorRef(ExoLauncher.TextColor);
            int border = contrast ? -1 : ColorRef(Form.ActiveForm == window ? Color.FromArgb(74, 110, 121) : Color.FromArgb(38, 55, 67));
            DwmSetWindowAttribute(window.Handle, 20, ref dark, 4);
            DwmSetWindowAttribute(window.Handle, 33, ref corner, 4);
            DwmSetWindowAttribute(window.Handle, 34, ref border, 4);
            DwmSetWindowAttribute(window.Handle, 35, ref caption, 4);
            DwmSetWindowAttribute(window.Handle, 36, ref text, 4);
        }
        catch (DllNotFoundException) { }
        catch (EntryPointNotFoundException) { }
    }
}
internal sealed class GlassButton : Button
{
    internal bool Primary;
    private bool hot, down;
    internal GlassButton()
    {
        SetStyle(ControlStyles.SupportsTransparentBackColor | ControlStyles.OptimizedDoubleBuffer | ControlStyles.AllPaintingInWmPaint | ControlStyles.ResizeRedraw, true);
    }
    protected override void OnPaintBackground(PaintEventArgs e)
    { if (SystemInformation.HighContrast) base.OnPaintBackground(e); else LauncherGlass.ParentBackground(this, e.Graphics); }
    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e);
        if (SystemInformation.HighContrast) return;
        LauncherGlass.ParentBackground(this, e.Graphics);
        float scale = LauncherGlass.Scale(this, e.Graphics);
        LauncherGlass.ButtonFace(e.Graphics, ClientRectangle, scale, Primary, Enabled, hot, down);
        Color text = Enabled ? (Primary ? LauncherGlass.Ink : ExoLauncher.TextColor) : Color.FromArgb(154, 174, 186);
        var rect = ClientRectangle;
        rect.Inflate(-(int)Math.Ceiling(9 * scale), 0);
        if (down) rect.Offset(0, Math.Max(1, (int)scale));
        TextFormatFlags flags = TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine;
        if (!ShowKeyboardCues) flags |= TextFormatFlags.HidePrefix;
        TextRenderer.DrawText(e.Graphics, Text, Font, rect, text, flags);
        if (Focused && ShowFocusCues)
        {
            Rectangle focus = ClientRectangle;
            focus.Inflate(-(int)Math.Ceiling(5 * scale), -(int)Math.Ceiling(5 * scale));
            ControlPaint.DrawFocusRectangle(e.Graphics, focus, text, Primary ? ExoLauncher.Green : ExoLauncher.Back);
        }
    }
    protected override void OnMouseEnter(EventArgs e) { base.OnMouseEnter(e); hot = true; Invalidate(); }
    protected override void OnMouseLeave(EventArgs e) { base.OnMouseLeave(e); hot = down = false; Invalidate(); }
    protected override void OnMouseDown(MouseEventArgs e) { base.OnMouseDown(e); if (e.Button == MouseButtons.Left) down = true; Invalidate(); }
    protected override void OnMouseUp(MouseEventArgs e) { base.OnMouseUp(e); down = false; Invalidate(); }
    protected override void OnMouseCaptureChanged(EventArgs e) { base.OnMouseCaptureChanged(e); if (!Capture) down = false; Invalidate(); }
    protected override void OnKeyDown(KeyEventArgs e) { base.OnKeyDown(e); if (e.KeyCode == Keys.Space) { down = true; Invalidate(); } }
    protected override void OnKeyUp(KeyEventArgs e) { base.OnKeyUp(e); down = false; Invalidate(); }
    protected override void OnGotFocus(EventArgs e) { base.OnGotFocus(e); Invalidate(); }
    protected override void OnLostFocus(EventArgs e) { base.OnLostFocus(e); down = false; Invalidate(); }
    protected override void OnEnabledChanged(EventArgs e) { base.OnEnabledChanged(e); hot = down = false; Invalidate(); }
}
internal sealed class GlassCheckBox : CheckBox
{
    private bool hot;
    internal GlassCheckBox()
    { SetStyle(ControlStyles.SupportsTransparentBackColor | ControlStyles.OptimizedDoubleBuffer | ControlStyles.AllPaintingInWmPaint, true); }
    protected override void OnPaint(PaintEventArgs e)
    {
        // Let CheckBox retain its exact text layout, preferred size, focus cues
        // and accessibility state; only replace the existing small check glyph.
        base.OnPaint(e);
        if (SystemInformation.HighContrast || RightToLeft == RightToLeft.Yes) return;
        float scale = LauncherGlass.Scale(this, e.Graphics);
        GraphicsState saved = e.Graphics.Save();
        try
        {
            e.Graphics.SetClip(new RectangleF(0, 0, 16 * scale, Height), CombineMode.Intersect);
            LauncherGlass.ParentBackground(this, e.Graphics);
            e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
            var r = new RectangleF(scale, (Height - 13 * scale) / 2, 13 * scale, 13 * scale);
            Color top = Enabled ? (Checked ? Color.FromArgb(168, 251, 215) : Color.FromArgb(hot ? 71 : 47, 74, 88)) : Color.FromArgb(56, 69, 77);
            Color bottom = Enabled && Checked ? Color.FromArgb(77, 207, 163) : Color.FromArgb(28, 45, 57);
            Color rim = Enabled ? (hot ? Color.FromArgb(199, 235, 247) : Color.FromArgb(123, 155, 170)) : Color.FromArgb(91, 110, 119);
            LauncherGlass.Surface(e.Graphics, r, 3.5f * scale, top, bottom, rim, scale);
            if (CheckState != CheckState.Unchecked)
            {
                using (var pen = new Pen(Enabled ? LauncherGlass.Ink : Color.FromArgb(167, 185, 194), Math.Max(1.5f, 1.7f * scale)))
                {
                    pen.StartCap = pen.EndCap = LineCap.Round;
                    pen.LineJoin = LineJoin.Round;
                    if (CheckState == CheckState.Indeterminate) e.Graphics.DrawLine(pen, r.X + 3 * scale, r.Y + 6.5f * scale, r.Right - 3 * scale, r.Y + 6.5f * scale);
                    else e.Graphics.DrawLines(pen, new[] { new PointF(r.X + 3 * scale, r.Y + 6.5f * scale),
                        new PointF(r.X + 5.5f * scale, r.Y + 9 * scale), new PointF(r.X + 10 * scale, r.Y + 4 * scale) });
                }
            }
        }
        finally { e.Graphics.Restore(saved); }
    }
    protected override void OnMouseEnter(EventArgs e) { base.OnMouseEnter(e); hot = true; Invalidate(); }
    protected override void OnMouseLeave(EventArgs e) { base.OnMouseLeave(e); hot = false; Invalidate(); }
    protected override void OnEnabledChanged(EventArgs e) { base.OnEnabledChanged(e); hot = false; Invalidate(); }
}
internal sealed class GlassComboBox : ComboBox
{
    private bool hot;
    // Keep the native ComboBox class, DrawMode, item heights and popup. Painting
    // only the closed face does not replace keyboard, UIA or selection messages.
    protected override void WndProc(ref Message m)
    {
        base.WndProc(ref m);
        if (SystemInformation.HighContrast || IsDisposed || !IsHandleCreated) return;
        if (m.Msg == 0x000F) { using (Graphics g = CreateGraphics()) PaintFace(g); }
        else if ((m.Msg == 0x0318 || (m.Msg == 0x0317 && (m.LParam.ToInt64() & 4) != 0)) && m.WParam != IntPtr.Zero
            && ((m.LParam.ToInt64() & 1) == 0 || Visible))
        { using (Graphics g = Graphics.FromHdc(m.WParam)) PaintFace(g); }
    }
    private void PaintFace(Graphics g)
    {
        // An external WM_PRINT HDC is not guaranteed to be client-clipped.
        // Preserve its clip/state and never draw into neighbouring controls.
        GraphicsState saved = g.Save();
        try { g.SetClip(ClientRectangle, CombineMode.Intersect); PaintClippedFace(g); }
        finally { g.Restore(saved); }
    }
    private void PaintClippedFace(Graphics g)
    {
        LauncherGlass.ParentBackground(this, g);
        float scale = LauncherGlass.Scale(this, g);
        LauncherGlass.ButtonFace(g, ClientRectangle, scale, false, Enabled, hot || DroppedDown, false);
        Color color = Enabled ? ExoLauncher.TextColor : Color.FromArgb(154, 174, 186);
        bool rtl = RightToLeft == RightToLeft.Yes;
        int arrow = (int)Math.Ceiling(30 * scale), padding = (int)Math.Ceiling(11 * scale);
        var text = new Rectangle(rtl ? arrow : padding, 0, Math.Max(1, Width - arrow - padding), Height);
        TextFormatFlags flags = TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix;
        if (rtl) flags |= TextFormatFlags.Right | TextFormatFlags.RightToLeft;
        TextRenderer.DrawText(g, Text, Font, text, color, flags);
        float x = rtl ? 16 * scale : Width - 17 * scale, y = Height / 2f;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        using (var pen = new Pen(Enabled ? ExoLauncher.Green : color, Math.Max(1.4f, 1.5f * scale)))
        {
            pen.StartCap = pen.EndCap = LineCap.Round; pen.LineJoin = LineJoin.Round;
            g.DrawLines(pen, new[] { new PointF(x - 4 * scale, y - 2 * scale), new PointF(x, y + 2 * scale), new PointF(x + 4 * scale, y - 2 * scale) });
        }
        if (Focused && ShowFocusCues)
        { text.Inflate(-1, -(int)Math.Ceiling(4 * scale)); ControlPaint.DrawFocusRectangle(g, text, color, BackColor); }
    }
    protected override void OnMouseEnter(EventArgs e) { base.OnMouseEnter(e); hot = true; Invalidate(); }
    protected override void OnMouseLeave(EventArgs e) { base.OnMouseLeave(e); hot = false; Invalidate(); }
    protected override void OnDropDown(EventArgs e) { base.OnDropDown(e); Invalidate(); }
    protected override void OnDropDownClosed(EventArgs e) { base.OnDropDownClosed(e); Invalidate(); }
    protected override void OnSelectedIndexChanged(EventArgs e) { base.OnSelectedIndexChanged(e); Invalidate(); }
    protected override void OnGotFocus(EventArgs e) { base.OnGotFocus(e); Invalidate(); }
    protected override void OnLostFocus(EventArgs e) { base.OnLostFocus(e); Invalidate(); }
    protected override void OnEnabledChanged(EventArgs e) { base.OnEnabledChanged(e); hot = false; Invalidate(); }
}
internal sealed class LauncherWindow : Form
{
    private readonly string folder, settings;
    private readonly bool fixture;
    private readonly ToolTip tip = new ToolTip();
    internal readonly CheckBox Movies = new GlassCheckBox();
    internal readonly CheckBox KeepWarmCache = new GlassCheckBox();
    internal readonly ComboBox ConsoleProfile = new GlassComboBox();
    internal readonly Label ConsoleNote = new Label();
    internal string SelectedConsole { get { return ConsoleProfile.SelectedIndex == 1 ? "series-x" : "series-s"; } }
    internal readonly Button PlayButton = new GlassButton();
    internal readonly Button WarmButton = new GlassButton();
    internal readonly Button FluxerButton = new GlassButton();
    internal readonly Button FolderButton = new GlassButton();
    internal readonly LinkLabel CrashReportLink = new LinkLabel();
    internal string OpenedReportForCheck;
    private string playReport;
    private string playPointer;
    private bool reportAvailable;
    private readonly LinkLabel credits;
    private SetupReadiness readiness;
    private int openFluxerGeneration = -1;
    private LauncherSetup setup;
    private bool choosingFolder, awaitingSetupValidation;
    internal Func<string, string> FolderPickerForCheck;
    internal int FolderPrompts, SetupCompletions;
    internal bool SetupBusy { get { return setup != null; } }
    internal int ReadinessCompletions;
    internal string ReadinessKey, OpenedUrlForCheck;
    internal int ReadinessGeneration { get { return readiness == null ? -1 : readiness.Generation; } }
    internal int ReadinessExecutions { get { return readiness == null ? 0 : readiness.Executions; } }
    private readonly Label status = new Label();
    internal string StatusText { get { return status.Text; } }
    private Process command;
    private readonly System.Windows.Forms.Timer warmTimer = new System.Windows.Forms.Timer();
    private string warmProgressFile, warmState;
    private Bitmap glassBackground;
    private bool glassReady;
    internal LauncherWindow(string folder, string settings, bool fixture)
    {
        this.folder = folder;
        this.settings = settings;
        this.fixture = fixture;
        DoubleBuffered = true;
        SetStyle(ControlStyles.ResizeRedraw, true);
        Text = "EXO Launcher";
        AutoScaleDimensions = new SizeF(96, 96);
        AutoScaleMode = AutoScaleMode.Dpi;
        ClientSize = new Size(454, 456);
        BackColor = ExoLauncher.Back;
        ForeColor = ExoLauncher.TextColor;
        Font = new Font("Segoe UI", 10);
        FormBorderStyle = FormBorderStyle.FixedSingle;
        MaximizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;
        var title = new Label { Text = "EXO Launcher", Location = new Point(28, 21), Size = new Size(395, 45),
            Font = new Font("Segoe UI Semibold", 24, FontStyle.Regular), ForeColor = ExoLauncher.TextColor };
        Controls.Add(title);
        ConfigureButton(PlayButton, "Play", new Rectangle(28, 84, 187, 47), true);
        ConfigureButton(WarmButton, "Warm shaders", new Rectangle(225, 84, 201, 47), false);
        PlayButton.TabIndex = 0;
        WarmButton.TabIndex = 1;
        PlayButton.Click += delegate { Launch(ExoLauncher.Play); };
        WarmButton.Click += delegate { Launch(ExoLauncher.Warm); };
        AcceptButton = PlayButton;
        Controls.Add(new Label { Text = "&Console profile", Location = new Point(28, 148), Size = new Size(124, 25), TabIndex = 2 });
        ConsoleProfile.DropDownStyle = ComboBoxStyle.DropDownList;
        ConsoleProfile.SetBounds(156, 144, 270, 29);
        ConsoleProfile.BackColor = Color.FromArgb(37, 49, 43);
        ConsoleProfile.ForeColor = ExoLauncher.TextColor;
        ConsoleProfile.AccessibleName = "Xbox console profile";
        ConsoleProfile.AccessibleDescription = ExoLauncher.ConsoleHelp;
        ConsoleProfile.Items.AddRange(new object[] { "Xbox Series S", "Xbox Series X" });
        ConsoleProfile.SelectedIndex = ExoLauncher.ReadConsoleProfile(ExoLauncher.ConsolePreference(settings)) == "series-x" ? 1 : 0;
        ConsoleProfile.TabIndex = 3;
        ConsoleProfile.SelectedIndexChanged += delegate
        {
            try { ExoLauncher.SaveConsoleProfile(ExoLauncher.ConsolePreference(settings), SelectedConsole); }
            catch (Exception e) { Error("Could not save the console profile. " + e.Message); }
        };
        tip.SetToolTip(ConsoleProfile, ExoLauncher.ConsoleHelp);
        Controls.Add(ConsoleProfile);
        ConsoleNote.Text = "F1 settings persist; console choice adapts output.";
        ConsoleNote.SetBounds(28, 177, 398, 23);
        ConsoleNote.ForeColor = Color.FromArgb(180, 192, 185);
        ConsoleNote.Font = new Font("Segoe UI", 9);
        tip.SetToolTip(ConsoleNote, ExoLauncher.ConsoleHelp);
        Controls.Add(ConsoleNote);
        Movies.Text = "Skip prerecorded movies";
        Movies.AutoSize = true;
        Movies.Location = new Point(28, 204);
        Movies.TabIndex = 4;
        Movies.Checked = ExoLauncher.ReadMovies(settings);
        Movies.CheckedChanged += delegate
        {
            try { ExoLauncher.SaveMovies(settings, Movies.Checked); }
            catch (Exception e) { Error("Could not save the movie preference. " + e.Message); }
        };
        tip.SetToolTip(Movies, ExoLauncher.MovieHelp);
        Controls.Add(Movies);
        Controls.Add(new Label { Text = "Use the in-game Skip prompt for story scenes.", Location = new Point(48, 228),
            Size = new Size(380, 23), ForeColor = Color.FromArgb(180, 192, 185), Font = new Font("Segoe UI", 9) });
        KeepWarmCache.Text = "Keep warm cache";
        KeepWarmCache.AutoSize = true;
        KeepWarmCache.Location = new Point(28, 258);
        KeepWarmCache.TabIndex = 5;
        string cachePreference = ExoLauncher.WarmCachePreference(settings);
        KeepWarmCache.Checked = ExoLauncher.ReadKeepWarmCache(cachePreference);
        KeepWarmCache.CheckedChanged += delegate
        {
            try { ExoLauncher.SaveMovies(cachePreference, KeepWarmCache.Checked); }
            catch (Exception e) { Error("Could not save the warm-cache preference. " + e.Message); }
        };
        tip.SetToolTip(KeepWarmCache, "Reuse a verified warmup on later launches. Missing or incompatible data is prepared again. Warm shaders always checks for new pipelines.");
        Controls.Add(KeepWarmCache);
        Controls.Add(new Label { Text = "Reuse prepared shaders on later launches.", Location = new Point(48, 282),
            Size = new Size(380, 23), ForeColor = Color.FromArgb(180, 192, 185), Font = new Font("Segoe UI", 9) });
        ConfigureButton(FolderButton, "Change game folder", new Rectangle(28, 314, 398, 32), false);
        FolderButton.TabIndex = 6;
        FolderButton.Font = new Font("Segoe UI", 9);
        FolderButton.Click += delegate { ChooseGameFolder(); };
        UpdateFolderButton();
        status.SetBounds(28, 359, 398, 56);
        status.ForeColor = Color.FromArgb(213, 228, 216);
        status.AutoEllipsis = true;
        Controls.Add(status);
        CrashReportLink.Text = "Open crash report";
        CrashReportLink.AccessibleName = "Open EXO crash report";
        CrashReportLink.TabIndex = 7;
        CrashReportLink.AutoSize = true;
        CrashReportLink.Location = new Point(28, 417);
        CrashReportLink.LinkColor = CrashReportLink.VisitedLinkColor = ExoLauncher.Green;
        CrashReportLink.ActiveLinkColor = ExoLauncher.TextColor;
        CrashReportLink.Visible = CrashReportLink.Enabled = false;
        CrashReportLink.LinkClicked += delegate { OpenCrashReport(); };
        Controls.Add(CrashReportLink);
        ConfigureButton(FluxerButton, ExoLauncher.FluxerText, new Rectangle(28, 423, 398, 40), false);
        FluxerButton.Font = new Font("Segoe UI Semibold", 11, FontStyle.Regular);
        FluxerButton.AccessibleName = ExoLauncher.FluxerText;
        FluxerButton.TabIndex = 8;
        FluxerButton.Visible = FluxerButton.Enabled = false;
        FluxerButton.Click += delegate
        {
            if (readiness == null) return;
            SetFluxer(false);
            openFluxerGeneration = readiness.Request();
        };
        credits = new LinkLabel { Text = "Credits and third-party software", AutoSize = true, Location = new Point(28, 424),
            LinkColor = ExoLauncher.Green, ActiveLinkColor = ExoLauncher.TextColor, VisitedLinkColor = ExoLauncher.Green,
            AccessibleName = "EXO credits and third-party software", TabIndex = 9 };
        credits.LinkClicked += delegate { ShowCredits(); };
        Controls.Add(credits);
        warmTimer.Interval = 350;
        warmTimer.Tick += delegate { ReadWarmProgress(); };
        Shown += delegate
        {
            if (readiness == null) readiness = new SetupReadiness(folder, QueueReadiness);
            if (!fixture && ExoLauncher.NeedsFirstSelection(folder))
                BeginInvoke((MethodInvoker)delegate { if (!IsDisposed) ChooseGameFolder(); });
        };
        Activated += delegate { if (readiness != null) RequestReadiness(); };
        glassReady = true;
        ApplyGlassPalette();
    }
    internal void PaintGlassBackground(Graphics g)
    {
        if (SystemInformation.HighContrast)
        { using (var brush = new SolidBrush(SystemColors.Window)) g.FillRectangle(brush, ClientRectangle); return; }
        if (ClientSize.Width < 1 || ClientSize.Height < 1) return;
        if (glassBackground == null || glassBackground.Size != ClientSize || Math.Abs(glassBackground.HorizontalResolution - g.DpiX) > .1f)
        {
            ResetGlassBackground();
            glassBackground = new Bitmap(ClientSize.Width, ClientSize.Height, PixelFormat.Format32bppPArgb);
            glassBackground.SetResolution(g.DpiX, g.DpiY);
            using (Graphics artwork = Graphics.FromImage(glassBackground))
                LauncherGlass.Backdrop(artwork, ClientSize, ClientSize.Width / 454f, status.Text.Length != 0, credits == null ? 0 : credits.Top);
        }
        g.DrawImageUnscaled(glassBackground, 0, 0);
    }
    private void ResetGlassBackground()
    { if (glassBackground != null) { glassBackground.Dispose(); glassBackground = null; } }
    private void ApplyGlassPalette()
    {
        bool contrast = SystemInformation.HighContrast;
        BackColor = contrast ? SystemColors.Window : ExoLauncher.Back;
        ForeColor = contrast ? SystemColors.WindowText : ExoLauncher.TextColor;
        foreach (Control control in Controls)
        {
            var button = control as GlassButton;
            var link = control as LinkLabel;
            if (button != null)
            {
                button.FlatStyle = contrast ? FlatStyle.Standard : FlatStyle.Flat;
                button.BackColor = contrast ? SystemColors.Control : Color.Transparent;
                button.ForeColor = contrast ? SystemColors.ControlText : button.Primary ? LauncherGlass.Ink : ExoLauncher.TextColor;
                button.UseVisualStyleBackColor = contrast;
            }
            else if (control is ComboBox)
            { control.BackColor = contrast ? SystemColors.Window : Color.FromArgb(28, 45, 59); control.ForeColor = ForeColor; }
            else
            {
                control.BackColor = Color.Transparent;
                control.ForeColor = contrast ? SystemColors.WindowText : control.Font.SizeInPoints < Font.SizeInPoints ? LauncherGlass.Muted : ExoLauncher.TextColor;
                if (link != null)
                {
                    link.LinkColor = link.VisitedLinkColor = contrast ? SystemColors.HotTrack : ExoLauncher.Green;
                    link.ActiveLinkColor = contrast ? SystemColors.Highlight : ExoLauncher.TextColor;
                }
            }
        }
        ResetGlassBackground();
        LauncherGlass.Frame(this);
        Invalidate(true);
    }
    protected override void OnPaintBackground(PaintEventArgs e)
    { if (!glassReady || SystemInformation.HighContrast) base.OnPaintBackground(e); else PaintGlassBackground(e.Graphics); }
    protected override void OnSizeChanged(EventArgs e) { ResetGlassBackground(); base.OnSizeChanged(e); }
    protected override void OnSystemColorsChanged(EventArgs e) { base.OnSystemColorsChanged(e); if (glassReady) ApplyGlassPalette(); }
    protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); LauncherGlass.Frame(this); }
    protected override void OnActivated(EventArgs e) { base.OnActivated(e); LauncherGlass.Frame(this); }
    protected override void OnDeactivate(EventArgs e) { base.OnDeactivate(e); LauncherGlass.Frame(this); }
    protected override void WndProc(ref Message m)
    {
        base.WndProc(ref m);
        if (glassReady && (m.Msg == 0x001A || m.Msg == 0x031A)) ApplyGlassPalette();
    }
    private void SetFluxer(bool ready)
    {
        bool changed = FluxerButton.Visible != ready;
        FluxerButton.Visible = FluxerButton.Enabled = ready;
        if (!changed) return;
        LayoutFooter();
    }
    private void LayoutFooter()
    {
        using (Graphics graphics = CreateGraphics())
        {
            float scale = graphics.DpiY / 96f;
            int extra = reportAvailable ? 26 : 0;
            ClientSize = new Size(ClientSize.Width, (int)Math.Round(((FluxerButton.Visible ? 511 : 456) + extra) * scale));
            FluxerButton.Top = (int)Math.Round((423 + extra) * scale);
            credits.Top = (int)Math.Round(((FluxerButton.Visible ? 479 : 424) + extra) * scale);
        }
        ResetGlassBackground();
        Invalidate(true);
    }
    internal void OpenCrashReport()
    {
        if (!reportAvailable || playReport == null || !File.Exists(playReport)) return;
        if (fixture) { OpenedReportForCheck = playReport; return; }
        try
        {
            using (var viewer = Process.Start(new ProcessStartInfo(playReport) { UseShellExecute = true })) { }
        }
        catch (Exception e) { SetStatus("Could not open the crash report. " + e.Message); }
    }
    private void FinishPlay(int code)
    {
        if (playPointer != null)
        {
            try
            {
                if (File.Exists(playPointer) && new FileInfo(playPointer).Length <= 32768)
                {
                    string actual = File.ReadAllText(playPointer).Trim();
                    if (Path.IsPathRooted(actual) && Path.GetFileName(actual) == "crash-report.txt" && File.Exists(actual))
                        playReport = Path.GetFullPath(actual);
                }
            }
            catch (Exception) { }
            ClearPlayPointer();
        }
        string stage = playReport == null ? null : ExoLauncher.ReportStage(playReport, code);
        if (playReport != null)
        {
            try { File.AppendAllText(playReport, "\r\nLauncher observed exit: " + code + " (" + ExoLauncher.ExitHex(code) + ").\r\n" +
                (stage == null ? "The Play runner did not provide matching final metadata. This launcher record does not identify the failure stage.\r\n" : "")); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
        reportAvailable = code != 0 && playReport != null && File.Exists(playReport);
        CrashReportLink.Visible = CrashReportLink.Enabled = reportAvailable;
        LayoutFooter();
        SetStatus(ExoLauncher.PlayExitMessage(code, reportAvailable, stage));
    }
    private void ClearPlayPointer()
    {
        if (playPointer == null) return;
        try { File.Delete(playPointer); }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
        playPointer = null;
    }
    private void QueueReadiness(int token, string key, bool ready, bool complete)
    {
        try { BeginInvoke((MethodInvoker)delegate { AcceptReadiness(token, key, ready, complete); }); }
        catch (InvalidOperationException) { }
    }
    internal void RequestReadiness()
    {
        SetFluxer(false);
        openFluxerGeneration = -1;
        if (readiness != null) readiness.Request();
    }
    internal void AcceptReadiness(int token, string key, bool ready, bool complete)
    {
        if (IsDisposed || choosingFolder || setup != null || readiness == null || !readiness.IsCurrent(token, ready ? key : null)) return;
        SetFluxer(ready);
        if (ready) ReadinessKey = key;
        if (openFluxerGeneration != token) openFluxerGeneration = -1;
        if (!complete) return;
        ++ReadinessCompletions;
        if (awaitingSetupValidation)
        {
            awaitingSetupValidation = false;
            SetStatus(ready ? "Game folder saved. Ready to play." : "Setup could not verify this folder. Choose Change game folder to try again.");
        }
        if (openFluxerGeneration != token) return;
        openFluxerGeneration = -1;
        if (!ready || readiness == null || !readiness.IsCurrent(token, key)) return;
        if (fixture) { OpenedUrlForCheck = ExoLauncher.FluxerUrl; return; }
        try
        {
            using (var browser = Process.Start(new ProcessStartInfo(ExoLauncher.FluxerUrl) { UseShellExecute = true })) { }
        }
        catch (Exception e) { Error("Could not open Fluxer. " + e.Message); }
    }
    private void UpdateFolderButton()
    {
        FolderButton.Text = ExoLauncher.NeedsFirstSelection(folder) ? "Select game folder" : "Change game folder";
    }
    internal void ChooseGameFolder()
    {
        if (IsDisposed || command != null || setup != null || choosingFolder) return;
        choosingFolder = true; awaitingSetupValidation = false;
        RequestReadiness();
        string selected = null; bool pickerFailed = false;
        try
        {
            string previous = null;
            try { previous = ExoLauncher.SavedGame(folder); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
            ++FolderPrompts;
            if (fixture)
            {
                // QA exercises the production acceptance path without opening an interactive dialog.
                selected = FolderPickerForCheck == null ? null : FolderPickerForCheck(previous);
            }
            else using (var dialog = new FolderBrowserDialog())
            {
                dialog.Description = "Select your existing game installation folder.";
                dialog.ShowNewFolderButton = false;
                if (previous != null && Directory.Exists(previous)) dialog.SelectedPath = previous;
                if (dialog.ShowDialog(this) == DialogResult.OK) selected = dialog.SelectedPath;
            }
        }
        catch (Exception e) { pickerFailed = true; SetStatus("Could not select the game folder. " + e.Message); }
        finally { choosingFolder = false; }
        if (pickerFailed) { RequestReadiness(); return; }
        if (String.IsNullOrEmpty(selected))
        {
            SetStatus("Folder selection cancelled. Your saved selection has not changed.");
            RequestReadiness(); return;
        }
        try
        {
            selected = Path.GetFullPath(selected);
            if (!File.Exists(Path.Combine(selected, "game_scarlett_master.exe")))
                throw new InvalidDataException("Choose the folder containing your complete game installation.");
            string root = ExoLauncher.PackageRoot(folder);
            if (!File.Exists(Path.Combine(root, "Tools", "Setup-EXO.ps1")))
                throw new FileNotFoundException("Setup is missing. Extract the entire launcher ZIP into a new folder.");
            var job = new LauncherSetup(root, selected);
            setup = job;
            PlayButton.Enabled = WarmButton.Enabled = Movies.Enabled = KeepWarmCache.Enabled = ConsoleProfile.Enabled = FolderButton.Enabled = false;
            SetStatus("Checking your game folder and bundled launcher files...");
            job.Start(delegate(int code, string message)
            {
                try { BeginInvoke((MethodInvoker)delegate { FinishSetup(job, code, message); }); }
                catch (InvalidOperationException) { }
            });
        }
        catch (Exception e)
        {
            if (setup != null) { setup.Dispose(); setup = null; }
            PlayButton.Enabled = WarmButton.Enabled = Movies.Enabled = KeepWarmCache.Enabled = ConsoleProfile.Enabled = FolderButton.Enabled = true;
            SetStatus(e.Message); RequestReadiness();
        }
    }
    private void FinishSetup(LauncherSetup job, int code, string message)
    {
        if (IsDisposed || setup != job) return;
        setup = null; job.Dispose(); ++SetupCompletions;
        PlayButton.Enabled = WarmButton.Enabled = Movies.Enabled = KeepWarmCache.Enabled = ConsoleProfile.Enabled = FolderButton.Enabled = true;
        UpdateFolderButton();
        if (code == 0)
        {
            awaitingSetupValidation = true;
            SetStatus("Game folder saved. Checking readiness...");
        }
        else SetStatus(String.IsNullOrWhiteSpace(message) ? "Setup could not finish. Extract the complete ZIP and select your game folder again." : message);
        RequestReadiness();
    }
    private void ShowCredits()
    {
        string root = ExoLauncher.PackageRoot(folder);
        string notices = Path.Combine(root, "THIRD-PARTY-NOTICES.txt");
        string text = "EXO Renderer and shader tools\r\nDistributed under the GNU General Public License.\r\n\r\n" +
            "NVIDIA DLSS and NVIDIA Streamline\r\nNVIDIA and its partners provide the NVIDIA graphics components.\r\n\r\n" +
            "AMD FidelityFX\r\nAdvanced Micro Devices, Inc.\r\n\r\n" +
            "Microsoft Direct3D 12 Agility SDK, DirectX Shader Compiler and runtime libraries\r\nMicrosoft Corporation.";
        if (File.Exists(notices)) {
            try { text = File.ReadAllText(notices); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
        using (var about = new Form())
        using (var detail = new TextBox())
        {
            about.Text = "EXO credits and third-party software";
            about.StartPosition = FormStartPosition.CenterParent;
            about.ClientSize = new Size(560, 390);
            about.MinimizeBox = false;
            detail.Multiline = true;
            detail.ReadOnly = true;
            detail.ScrollBars = ScrollBars.Vertical;
            detail.Dock = DockStyle.Fill;
            detail.Font = Font;
            detail.Text = text.Replace("\r\n","\n").Replace("\n","\r\n");
            detail.Select(0, 0);
            about.Controls.Add(detail);
            about.ShowDialog(this);
        }
    }
    private void ConfigureButton(Button button, string text, Rectangle bounds, bool primary)
    {
        button.Text = text;
        ((GlassButton)button).Primary = primary;
        button.Bounds = bounds;
        button.FlatStyle = FlatStyle.Flat;
        button.UseVisualStyleBackColor = false;
        button.Font = new Font("Segoe UI Semibold", 12, FontStyle.Regular);
        button.BackColor = primary ? ExoLauncher.Green : Color.FromArgb(38, 48, 42);
        button.ForeColor = primary ? Color.FromArgb(15, 41, 25) : ExoLauncher.TextColor;
        button.FlatAppearance.BorderColor = primary ? ExoLauncher.Green : Color.FromArgb(85, 104, 91);
        button.FlatAppearance.BorderSize = primary ? 0 : 1;
        Controls.Add(button);
    }
    private void Error(string text)
    {
        if (fixture) throw new IOException(text);
        SetStatus(text);
    }
    private void SetStatus(string text)
    {
        bool hadText = status.Text.Length != 0;
        status.Text = text;
        tip.SetToolTip(status, text);
        if (hadText != (status.Text.Length != 0)) { ResetGlassBackground(); Invalidate(true); }
    }
    private void BeginWarmProgress()
    {
        warmState = null;
        try { warmProgressFile = Path.GetTempFileName(); }
        catch (IOException) { warmProgressFile = null; }
        catch (UnauthorizedAccessException) { warmProgressFile = null; }
        if (warmProgressFile != null) warmTimer.Start();
    }
    private void ReadWarmProgress()
    {
        if (warmProgressFile == null) return;
        try
        {
            using (var stream = new FileStream(warmProgressFile, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
            using (var reader = new StreamReader(stream))
            {
                string state = reader.ReadLine(), message = reader.ReadLine();
                if (String.IsNullOrWhiteSpace(message)) return;
                switch (state)
                {
                    case "active": case "complete": case "busy": case "empty": case "partial":
                    case "cancelled": case "error": case "unconfirmed":
                        warmState = state;
                        SetStatus(message);
                        break;
                }
            }
        }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }
    private void EndWarmProgress()
    {
        warmTimer.Stop();
        if (warmProgressFile != null)
        {
            try { File.Delete(warmProgressFile); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
            warmProgressFile = null;
        }
    }
    private void Launch(string name)
    {
        if (command != null || setup != null || choosingFolder) return;
        if (!fixture && ExoLauncher.NeedsFirstSelection(folder)) { ChooseGameFolder(); return; }
        awaitingSetupValidation = false;
        bool warming = name == ExoLauncher.Warm;
        try
        {
            if (warming) BeginWarmProgress();
            else
            {
                try { playReport = ExoLauncher.CreatePlayReport(folder, fixture); }
                catch (Exception) { playReport = null; } // Diagnostic storage never prevents Play.
                ClearPlayPointer();
                try { playPointer = Path.GetTempFileName(); }
                catch (Exception) { playPointer = null; }
                reportAvailable = false;
                CrashReportLink.Visible = CrashReportLink.Enabled = false;
                LayoutFooter();
            }
            Process started = ExoLauncher.StartWrapper(folder, name, Movies.Checked, fixture, warmProgressFile, KeepWarmCache.Checked,
                warming ? null : playReport, warming ? null : playPointer, SelectedConsole);
            command = started;
            PlayButton.Enabled = WarmButton.Enabled = Movies.Enabled = KeepWarmCache.Enabled = ConsoleProfile.Enabled = FolderButton.Enabled = false;
            SetStatus(warming ? "Reading the recorded shader cache..." : "Starting EXO Renderer...");
            command.Exited += delegate
            {
                try
                {
                    BeginInvoke((MethodInvoker)delegate
                    {
                        if (command != started) return;
                        int code = started.ExitCode;
                        if (warming) ReadWarmProgress();
                        Finished();
                        if (warming)
                        {
                            if (warmState != null && warmState != "active") return;
                            string last = warmState == "active" ? " " + status.Text : "";
                            if (code == 130 || code == 1223 || code == unchecked((int)0xC000013A))
                                SetStatus("Warm cancelled (code " + code + ")." + last);
                            else if (code == 255)
                                SetStatus("Warm interrupted (exit 255)." + last);
                            else if (code == 0)
                                SetStatus("Warm ended without a verified result." + last);
                            else
                                SetStatus("Warm stopped (code " + code + ")." + (last.Length > 0 ? last : " See the setup steps in README.md."));
                        }
                        else FinishPlay(code);
                    });
                }
                catch (InvalidOperationException) { }
            };
            command.EnableRaisingEvents = true;
        }
        catch (Exception e) { Finished(); ClearPlayPointer(); Error(e.Message); }
    }
    private void Finished()
    {
        if (command != null) { command.Dispose(); command = null; }
        PlayButton.Enabled = WarmButton.Enabled = Movies.Enabled = KeepWarmCache.Enabled = ConsoleProfile.Enabled = FolderButton.Enabled = true;
        EndWarmProgress();
    }
    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            ResetGlassBackground();
            if (readiness != null) { readiness.Dispose(); readiness = null; }
            if (setup != null) { setup.Dispose(); setup = null; }
            EndWarmProgress();
            ClearPlayPointer();
            warmTimer.Dispose();
            if (command != null) { command.Dispose(); command = null; }
            tip.Dispose();
        }
        base.Dispose(disposing);
    }
}
// Normal setup is a separate owned child. Neither hashing nor process waits run
// on the UI thread; cancellation never touches an independent Play/Warm child.
internal sealed class LauncherSetup : IDisposable
{
    private readonly object gate = new object();
    private readonly string root, game;
    private Process child;
    private bool disposed;
    internal LauncherSetup(string root, string game) { this.root = root; this.game = game; }
    internal void Start(Action<int, string> completed)
    {
        ThreadPool.QueueUserWorkItem(delegate
        {
            int code = 1; string message = "";
            try
            {
                var info = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "WindowsPowerShell", "v1.0", "powershell.exe"),
                    "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File " + ExoLauncher.QuoteArgument(Path.Combine(root, "Tools", "Setup-EXO.ps1")) +
                    " -GameDirectory " + ExoLauncher.QuoteArgument(game));
                info.UseShellExecute = false; info.CreateNoWindow = true; info.WorkingDirectory = root;
                info.RedirectStandardOutput = true; info.RedirectStandardError = true;
                var errors = new System.Text.StringBuilder();
                object capture = new object();
                using (var errorEnd = new ManualResetEvent(false))
                using (var process = new Process { StartInfo = info })
                {
                    process.OutputDataReceived += delegate { };
                    process.ErrorDataReceived += delegate(object sender, DataReceivedEventArgs e)
                    {
                        if (e.Data == null) { try { errorEnd.Set(); } catch (ObjectDisposedException) { } return; }
                        lock (capture)
                        {
                            int remaining = 8192 - errors.Length;
                            if (remaining > 0) errors.Append((e.Data + Environment.NewLine).Substring(0, Math.Min(remaining, e.Data.Length + Environment.NewLine.Length)));
                        }
                    };
                    lock (gate)
                    {
                        if (disposed) return;
                        child = process; process.Start();
                    }
                    try
                    {
                        process.BeginOutputReadLine(); process.BeginErrorReadLine();
                        if (!process.WaitForExit(120000))
                        {
                            Stop(process);
                            message = "Setup took too long. Check that the extracted launcher and game folder are available locally, then select the folder again.";
                        }
                        else
                        {
                            code = process.ExitCode;
                            errorEnd.WaitOne(1500);
                            lock (capture) message = errors.ToString().Trim();
                        }
                    }
                    finally
                    {
                        Stop(process);
                        lock (gate) { if (child == process) child = null; }
                    }
                }
            }
            catch (Exception e) { code = 1; message = "Setup could not start or finish. " + e.Message; }
            lock (gate) { if (disposed) return; }
            completed(code, message);
        });
    }
    private static void Stop(Process process)
    {
        if (process == null) return;
        try { if (!process.HasExited) process.Kill(); }
        catch (InvalidOperationException) { }
        catch (System.ComponentModel.Win32Exception) { }
    }
    public void Dispose()
    {
        Process process;
        lock (gate) { if (disposed) return; disposed = true; process = child; }
        Stop(process);
    }
}

// Read-only setup checks run on the thread pool. The timer inspects metadata;
// PowerShell runs only after a change or an explicit click, never on the UI thread.
internal sealed class SetupReadiness : IDisposable
{
    private readonly object gate = new object();
    private readonly string root;
    private readonly Action<int, string, bool, bool> publish;
    private readonly System.Threading.Timer timer;
    private readonly List<FileSystemWatcher> watchers = new List<FileSystemWatcher>();
    private string[] watchedFiles = new string[0], manifestFiles = new string[0];
    private string watchKey, manifestTag, signature;
    private int generation, executions;
    private bool disposed, running, force = true;
    private Process child;
    internal int Generation { get { lock (gate) return generation; } }
    internal int Executions { get { return Interlocked.CompareExchange(ref executions, 0, 0); } }
    internal SetupReadiness(string folder, Action<int, string, bool, bool> publish)
    {
        root = ExoLauncher.PackageRoot(folder);
        this.publish = publish;
        timer = new System.Threading.Timer(Poll, null, 100, 750);
    }
    internal bool IsCurrent(int token, string key)
    {
        lock (gate) return !disposed && token == generation && (key == null || key == signature);
    }
    internal int Request()
    {
        int token;
        lock (gate) { if (disposed) return -1; token = ++generation; force = true; }
        publish(token, null, false, false);
        ThreadPool.QueueUserWorkItem(Poll);
        return token;
    }
    private sealed class State
    {
        internal string Key, Game;
        internal bool CanCheck;
        internal string[] Files;
    }
    private static string Tag(string path)
    {
        var file = new FileInfo(path);
        return file.Exists ? file.Length + ":" + file.LastWriteTimeUtc.Ticks + ":" +
            file.CreationTimeUtc.Ticks + ":" + (int)file.Attributes : "missing";
    }
    private static string SmallText(string path, int maximum)
    {
        var file = new FileInfo(path);
        if (!file.Exists || file.Length > maximum) return null;
        return File.ReadAllText(path).Trim();
    }
    private void AddPart(List<string> files, object value)
    {
        var row = value as Dictionary<string, object>;
        if (row == null || !row.ContainsKey("file")) throw new InvalidDataException("Invalid component record.");
        string relative = row["file"] as string;
        if (String.IsNullOrEmpty(relative) || Path.IsPathRooted(relative)) throw new InvalidDataException("Invalid component path.");
        foreach (string part in relative.Replace('/', '\\').Split('\\'))
            if (part.Length == 0 || part == "." || part == ".." || part.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0)
                throw new InvalidDataException("Invalid component path.");
        files.Add(Path.GetFullPath(Path.Combine(root, relative.Replace('/', Path.DirectorySeparatorChar))));
    }
    private State Snapshot(bool refreshManifest)
    {
        string manifest = Path.Combine(root, "Components", "manifest.json");
        string selection = Path.Combine(root, "EXO-Launcher", "game-folder.txt");
        string stamp = Path.Combine(root, "EXO-Launcher", "offline-setup.sha256");
        string setup = Path.Combine(root, "Tools", "Setup-EXO.ps1");
        var files = new List<string>(new[] { manifest, selection, stamp, setup });
        try
        {
            string tag = Tag(manifest);
            if (refreshManifest || tag != manifestTag)
            {
                string text = SmallText(manifest, 524288);
                if (text == null) throw new InvalidDataException("Missing manifest.");
                var data = new JavaScriptSerializer { MaxJsonLength = 524288 }.DeserializeObject(text) as Dictionary<string, object>;
                if (data == null) throw new InvalidDataException("Invalid manifest.");
                var inventory = new List<string>();
                foreach (string name in new[] { "components", "redistributables", "launcherFiles" })
                {
                    object value;
                    if (!data.TryGetValue(name, out value) || !(value is object[])) throw new InvalidDataException("Missing inventory.");
                    var rows = (object[])value;
                    if (rows.Length > 512) throw new InvalidDataException("Oversized inventory.");
                    foreach (object row in rows) AddPart(inventory, row);
                }
                foreach (string name in new[] { "coordinator", "optionalCoordinator" })
                {
                    object value;
                    if (data.TryGetValue(name, out value) && value != null) AddPart(inventory, value);
                }
                object decoderValue;
                if (data.TryGetValue("decoder", out decoderValue))
                {
                    var decoder = decoderValue as Dictionary<string, object>;
                    if (decoder != null && decoder.ContainsKey("file"))
                    {
                        AddPart(inventory, decoder);
                        foreach (object value in (object[])data["components"])
                        {
                            var part = value as Dictionary<string, object>;
                            if (part != null && part.ContainsKey("edition") && (part["edition"] as string) == "native60")
                            {
                                string file = Path.Combine(root, ((string)part["file"]).Replace('/', Path.DirectorySeparatorChar));
                                inventory.Add(Path.Combine(Path.GetDirectoryName(file), "EXO-BCPack-v1.bin"));
                            }
                        }
                    }
                }
                manifestFiles = inventory.ToArray();
                manifestTag = tag;
            }
            files.AddRange(manifestFiles);
            string game = SmallText(selection, 32768);
            if (!String.IsNullOrEmpty(game) && Path.IsPathRooted(game)) game = Path.GetFullPath(game);
            else game = null;
            string gameExe = game == null ? null : Path.Combine(game, "game_scarlett_master.exe");
            if (gameExe != null) files.Add(gameExe);
            var key = new System.Text.StringBuilder();
            key.Append(game).Append('|').Append(SmallText(stamp, 256));
            foreach (string file in files) key.Append('|').Append(file).Append('=').Append(Tag(file));
            return new State { Key = key.ToString(), Game = game, Files = files.ToArray(),
                CanCheck = gameExe != null && File.Exists(gameExe) && File.Exists(stamp) && File.Exists(setup) };
        }
        catch (Exception e)
        {
            if (!(e is IOException || e is UnauthorizedAccessException || e is ArgumentException ||
                  e is InvalidOperationException || e is System.Security.SecurityException)) throw;
            return new State { Key = "unavailable", Files = files.ToArray(), CanCheck = false };
        }
    }
    private void Changed(object sender, FileSystemEventArgs e)
    {
        string[] files;
        lock (gate) { if (disposed) return; files = watchedFiles; }
        var renamed = e as RenamedEventArgs;
        foreach (string file in files)
            if (file.Equals(e.FullPath, StringComparison.OrdinalIgnoreCase) ||
                file.StartsWith(e.FullPath + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase) ||
                (renamed != null && (file.Equals(renamed.OldFullPath, StringComparison.OrdinalIgnoreCase) ||
                 file.StartsWith(renamed.OldFullPath + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase))))
            { Request(); return; }
    }
    private void Track(string[] files)
    {
        var directories = new SortedSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (string file in files)
        {
            string dir = Path.GetDirectoryName(file);
            while (!String.IsNullOrEmpty(dir) && !Directory.Exists(dir)) dir = Path.GetDirectoryName(dir);
            if (!String.IsNullOrEmpty(dir)) directories.Add(dir);
        }
        string key = String.Join("|", new List<string>(directories).ToArray());
        FileSystemWatcher[] previous;
        lock (gate)
        {
            if (disposed) return;
            watchedFiles = files;
            if (key == watchKey) return;
            previous = watchers.ToArray();
            watchers.Clear();
            watchKey = null;
        }
        // Framework FileSystemWatcher dispatches callbacks under its own
        // monitor; Component.Dispose takes that same monitor. Never dispose a
        // watcher while holding the readiness gate used by those callbacks.
        foreach (var watcher in previous) watcher.Dispose();
        var fresh = new List<FileSystemWatcher>();
        try
        {
            foreach (string dir in directories)
            {
                lock (gate) { if (disposed) return; }
                var watcher = new FileSystemWatcher(dir);
                watcher.NotifyFilter = NotifyFilters.FileName | NotifyFilters.DirectoryName | NotifyFilters.Size | NotifyFilters.LastWrite;
                watcher.Changed += Changed; watcher.Created += Changed; watcher.Deleted += Changed; watcher.Renamed += Changed;
                watcher.Error += delegate { Request(); };
                fresh.Add(watcher);
                watcher.EnableRaisingEvents = true;
            }
            lock (gate)
            {
                if (disposed) return;
                watchers.AddRange(fresh); watchKey = key;
                fresh.Clear(); // Ownership transfers only after the disposed check.
            }
        }
        catch
        {
            lock (gate) { if (!disposed) force = true; }
            throw;
        }
        finally
        {
            foreach (var watcher in fresh) watcher.Dispose();
        }
    }
    private bool RunCheck(string game, int token)
    {
        var info = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "WindowsPowerShell", "v1.0", "powershell.exe"),
            "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File " + ExoLauncher.QuoteArgument(Path.Combine(root, "Tools", "Setup-EXO.ps1")) +
            " -CheckReady -GameDirectory " + ExoLauncher.QuoteArgument(game));
        info.UseShellExecute = false; info.CreateNoWindow = true; info.WorkingDirectory = root;
        info.RedirectStandardOutput = true; info.RedirectStandardError = true;
        using (var process = new Process { StartInfo = info })
        {
            process.OutputDataReceived += delegate { }; process.ErrorDataReceived += delegate { };
            lock (gate)
            {
                if (disposed || token != generation) return false;
                child = process;
                process.Start(); Interlocked.Increment(ref executions);
            }
            try
            {
                process.BeginOutputReadLine(); process.BeginErrorReadLine();
                if (!process.WaitForExit(12000)) { Stop(process); return false; }
                return process.ExitCode == 0;
            }
            finally { lock (gate) { if (child == process) child = null; } }
        }
    }
    private void Poll(object unused)
    {
        int token; bool requested;
        lock (gate)
        {
            if (disposed || running) return;
            running = true; token = generation; requested = force; force = false;
        }
        try
        {
            State before = Snapshot(requested);
            Track(before.Files);
            lock (gate)
            {
                if (disposed || token != generation) return;
                if (!requested && before.Key == signature) return;
                if (before.Key != signature) { token = ++generation; signature = before.Key; }
            }
            publish(token, null, false, false);
            bool ready = before.CanCheck && RunCheck(before.Game, token);
            State after = Snapshot(true);
            bool changed;
            lock (gate)
            {
                if (disposed || token != generation) return;
                changed = before.Key != after.Key;
                if (changed) { force = true; token = ++generation; ready = false; }
            }
            // Publication can enter WinForms marshaling; generation/signature
            // checks at the receiver reject any change after this gate release.
            if (!changed) { publish(token, before.Key, ready, true); return; }
            publish(token, null, false, false);
        }
        catch (Exception)
        {
            lock (gate) { if (disposed || token != generation) return; }
            publish(token, null, false, true);
        }
        finally { lock (gate) running = false; }
    }
    private static void Stop(Process process)
    {
        if (process == null) return;
        try { if (!process.HasExited) process.Kill(); }
        catch (InvalidOperationException) { }
        catch (System.ComponentModel.Win32Exception) { }
    }
    public void Dispose()
    {
        Process process;
        FileSystemWatcher[] previous;
        lock (gate)
        {
            if (disposed) return;
            disposed = true; ++generation; process = child;
            previous = watchers.ToArray();
            watchers.Clear();
        }
        timer.Dispose();
        Stop(process); // Never touches the independent Play/Warm process.
        foreach (var watcher in previous) watcher.Dispose();
    }
}

internal static class LauncherCheck
{
    private const string Token = "EXO launcher private QA v1";
    private static string progressFile;
    private static void Trace(string phase)
    {
        if (progressFile != null) File.AppendAllText(progressFile, DateTime.UtcNow.ToString("o") + " " + phase + Environment.NewLine);
    }
    internal static void RecordUnhandled(object error)
    {
        try { Trace("UNHANDLED " + error); }
        catch (Exception) { }
    }
    internal static bool IsFixture(string root)
    {
        string full = Path.GetFullPath(root);
        string prefix = Path.GetFullPath(Path.GetTempPath()).TrimEnd(Path.DirectorySeparatorChar) + Path.DirectorySeparatorChar + "EXO-QA-";
        string marker = Path.Combine(full, "qa.marker");
        return full.StartsWith(prefix, StringComparison.OrdinalIgnoreCase) && File.Exists(marker) && File.ReadAllText(marker) == Token;
    }
    private static void Require(bool condition, string text) { if (!condition) throw new InvalidOperationException(text); }
    private static void WaitFile(string path)
    {
        var sw = Stopwatch.StartNew();
        while (!File.Exists(path) && sw.ElapsedMilliseconds < 12000) Thread.Sleep(25);
        Require(File.Exists(path), "Timeout waiting for " + Path.GetFileName(path));
    }
    internal static int Child(string[] args)
    {
        if (args.Length == 1 && args[0] == "--qa-finish")
        {
            WaitFile("qa.release");
            File.WriteAllText("qa.finished", "wrapper completed after launcher exit");
            return 0;
        }
        if (args.Length != 4 || args[0] != "--qa-dispatch" || !ExoLauncher.ValidConsoleProfile(args[3])) return 2;
        using (var w = new LauncherWindow(ExoLauncher.Root, Path.Combine(ExoLauncher.Root,"pref.txt"), true))
        {
            w.StartPosition = FormStartPosition.Manual;
            w.Location = new Point(-24000,-24000);
            w.ShowInTaskbar = false;
            w.Opacity = 0;
            w.Show();
            Application.DoEvents();
            w.Movies.Checked = args[2] == "1";
            w.KeepWarmCache.Checked = args[2] == "1";
            w.ConsoleProfile.SelectedIndex = args[3] == "series-x" ? 1 : 0;
            if (args[1] == "play") w.PlayButton.PerformClick();
            else if (args[1] == "warm") w.WarmButton.PerformClick(); else return 3;
            Require(!w.PlayButton.Enabled && !w.WarmButton.Enabled && !w.ConsoleProfile.Enabled, "launch controls did not lock during dispatch");
            w.Close();
        }
        return 0;
    }
    private static void Exercise(string folder, string name, bool skip, List<string> checks, string consoleProfile = "series-s")
    {
        foreach (string f in new[]{"qa.release","qa.finished","qa.started","qa.cwd"}) if (File.Exists(Path.Combine(folder,f))) File.Delete(Path.Combine(folder,f));
        string exe = Path.Combine(folder,"EXO Launcher.exe");
        var info = new ProcessStartInfo(exe, "--qa-dispatch " + name + " " + (skip ? "1" : "0") + " " + consoleProfile);
        info.WorkingDirectory = folder;
        info.UseShellExecute = false;
        info.CreateNoWindow = true;
        info.EnvironmentVariables["EXO_SKIP_PRERECORDED"] = "inherited";
        info.EnvironmentVariables["EXO_CONFIG"] = "fixture-profile";
        info.EnvironmentVariables["EXO_KEEP_WARM_CACHE"] = "inherited";
        info.EnvironmentVariables["VICTORY_CONSOLE"] = consoleProfile == "series-s" ? "series-x" : "series-s";
        info.EnvironmentVariables["EXO_CONSOLE_PROFILE"] = "invalid-inherited-profile";
        using (var p = Process.Start(info))
        {
            Require(p.WaitForExit(12000) && p.ExitCode == 0, "fixture GUI failed: "+name);
        }
        string started=Path.Combine(folder,"qa.started");
        WaitFile(started);
        var words=File.ReadAllLines(started);
        string value=name=="warm" ? "inherited" : (skip ? "1" : "0");
        Require(words.Length==6 && words[0]==name && words[1]==value && words[2]=="fixture-profile" && words[3]==(skip ? "1" : "0") &&
            words[4]==consoleProfile && words[5]==consoleProfile,"child environment, selected console and explicit warm-cache preference");
        Require(File.ReadAllText(Path.Combine(folder,"qa.cwd")).Trim().Equals(folder,StringComparison.OrdinalIgnoreCase),"child working directory");
        Require(!File.Exists(Path.Combine(folder,"qa.finished")),"child unexpectedly ended");
        File.WriteAllText(Path.Combine(folder,"qa.release"),"1");
        WaitFile(Path.Combine(folder,"qa.finished"));
        Require(ExoLauncher.ReadMovies(Path.Combine(folder,"pref.txt"))==skip,"preference reload");
        Require(ExoLauncher.ReadConsoleProfile(ExoLauncher.ConsolePreference(Path.Combine(folder,"pref.txt")))==consoleProfile,"console preference reload");
        checks.Add(name+" with "+consoleProfile+", movie option "+(skip?"1":"0")+", inherited profile, spaced directory and child completion after GUI exit");
    }
    private static void PumpUntil(Func<bool> condition, string message)
    {
        Trace("WAIT BEGIN " + message);
        var clock = Stopwatch.StartNew();
        while (!condition() && clock.ElapsedMilliseconds < 18000)
        { Application.DoEvents(); Thread.Sleep(15); }
        Require(condition(), message);
        Trace("WAIT END " + message);
    }
    private static string Hash(string file)
    {
        using (var algorithm = SHA256.Create())
        using (var stream = File.OpenRead(file))
            return BitConverter.ToString(algorithm.ComputeHash(stream)).Replace("-", "").ToLowerInvariant();
    }
    private static void Capture(LauncherWindow window, string path)
    {
        using (var bitmap = new Bitmap(window.Width, window.Height))
        {
            window.DrawToBitmap(bitmap, new Rectangle(0, 0, bitmap.Width, bitmap.Height));
            bitmap.Save(path, ImageFormat.Png);
        }
    }
    private static void ShowFixture(LauncherWindow window)
    {
        window.StartPosition = FormStartPosition.Manual;
        window.Location = new Point(-24000, -24000);
        window.ShowInTaskbar = false; window.Opacity = 0;
        window.Show(); Application.DoEvents();
    }
    private static Dictionary<string, object> Part(string package, string relative)
    {
        string path = Path.Combine(package, relative.Replace('/', Path.DirectorySeparatorChar));
        Directory.CreateDirectory(Path.GetDirectoryName(path));
        File.WriteAllText(path, "Private readiness fixture; never executed.");
        return new Dictionary<string, object> { { "file", relative }, { "bytes", new FileInfo(path).Length }, { "sha256", Hash(path) } };
    }
    private static string ExerciseFluxer(string privateRoot, string results, List<string> checks)
    {
        string script = Path.Combine(ExoLauncher.PackageRoot(ExoLauncher.Root), "Tools", "Setup-EXO.ps1");
        if (!File.Exists(script)) script = Path.Combine(ExoLauncher.Root, "Setup-EXO.ps1");
        Require(File.Exists(script), "Readiness QA needs the matching package Setup-EXO.ps1 under Tools or beside the check executable.");
        string package = Path.Combine(privateRoot, "Readiness package (QA)");
        string game = Path.Combine(privateRoot, "Selected GTAVI & spaces");
        string gameExe = Path.Combine(game, "game_scarlett_master.exe");
        Directory.CreateDirectory(Path.Combine(package, "Tools"));
        Directory.CreateDirectory(Path.Combine(package, "Components"));
        Directory.CreateDirectory(Path.Combine(package, "EXO-Launcher"));
        Directory.CreateDirectory(game);
        File.Copy(script, Path.Combine(package, "Tools", "Setup-EXO.ps1"));
        File.WriteAllText(Path.Combine(package, "qa.marker"), Token);
        var renderer = Part(package, "EXO-Runtime/EXO-Renderer.exe"); renderer["edition"] = "stable";
        var coordinator = Part(package, "EXO-Runtime/EXO Warm Coordinator.exe");
        var runtime = Part(package, "EXO-Runtime/fixture-runtime.dll");
        var cacheHelper = Part(package, "EXO-Launcher/Compatibility/Persistent-WarmCache.ps1");
        var manifest = new Dictionary<string, object> { { "schema", 3 }, { "components", new object[] { renderer } },
            { "coordinator", coordinator }, { "redistributables", new object[] { runtime } },
            { "launcherFiles", new object[] { cacheHelper } },
            { "decoder", new Dictionary<string, object> { { "mode", "builtin" } } } };
        string manifestFile = Path.Combine(package, "Components", "manifest.json");
        File.WriteAllText(manifestFile, new JavaScriptSerializer().Serialize(manifest));
        string selection = Path.Combine(package, "EXO-Launcher", "game-folder.txt");
        string stamp = Path.Combine(package, "EXO-Launcher", "offline-setup.sha256");
        File.WriteAllText(gameExe, "Private fixture; never executed.");
        using (var win = new LauncherWindow(package, Path.Combine(package, "qa-pref.txt"), true))
        {
            ShowFixture(win);
            PumpUntil(delegate { return win.ReadinessCompletions > 0; }, "Initial readiness did not settle.");
            Require(!win.FluxerButton.Visible && !win.FluxerButton.Enabled, "Fluxer appeared without a persisted selection.");
            Capture(win, Path.Combine(results, "launcher-before-validation.png"));
            int completed = win.ReadinessCompletions;
            win.RequestReadiness(); // Cancelled selection leaves no persisted folder or stamp.
            PumpUntil(delegate { return win.ReadinessCompletions > completed; }, "Cancelled-selection state did not settle.");
            Require(!win.FluxerButton.Visible, "Cancelled setup exposed Fluxer.");
            checks.Add("Fluxer hidden for no persisted selection and unchanged state after a cancelled selection");

            File.WriteAllText(selection, game + Environment.NewLine);
            File.WriteAllText(stamp, "invalid setup stamp");
            completed = win.ReadinessCompletions; win.RequestReadiness();
            PumpUntil(delegate { return win.ReadinessCompletions > completed; }, "Invalid setup did not settle.");
            Require(!win.FluxerButton.Visible && win.ReadinessExecutions > 0, "Real CheckReady did not reject the invalid stamp.");
            File.WriteAllText(stamp, Hash(manifestFile) + Environment.NewLine);
            win.RequestReadiness();
            PumpUntil(delegate { return win.FluxerButton.Visible && win.FluxerButton.Enabled; }, "Real CheckReady did not accept the complete private fixture.");
            Require(win.FluxerButton.Text == "Join us on Fluxer" && win.FluxerButton.Bottom < win.ClientSize.Height,
                "Fluxer label or bounds differ.");
            Capture(win, Path.Combine(results, "launcher-after-validation.png"));
            checks.Add("The packaged real Setup-EXO.ps1 -CheckReady rejects a bad stamp and accepts the complete builtin-decoder fixture");

            int executions = win.ReadinessExecutions;
            var quiet = Stopwatch.StartNew();
            PumpUntil(delegate { return quiet.ElapsedMilliseconds >= 1600; }, "Idle observation did not finish.");
            Require(win.ReadinessExecutions == executions, "Unchanged readiness repeatedly launched PowerShell.");
            win.FluxerButton.PerformClick();
            Require(!win.FluxerButton.Visible, "Fluxer stayed actionable while click validation was pending.");
            PumpUntil(delegate { return win.OpenedUrlForCheck != null; }, "Click was not revalidated.");
            Require(win.OpenedUrlForCheck == "https://fluxer.gg/Yv8QJflD" && win.ReadinessExecutions > executions,
                "Fluxer click did not recheck or route the exact URL.");
            checks.Add("Idle metadata monitoring does not relaunch PowerShell; click revalidates the exact Fluxer URL without opening a browser in QA");

            int oldToken = win.ReadinessGeneration; string oldKey = win.ReadinessKey;
            win.OpenedUrlForCheck = null;
            File.Delete(gameExe);
            PumpUntil(delegate { return !win.FluxerButton.Visible; }, "Removing the game executable did not invalidate the button.");
            win.AcceptReadiness(oldToken, oldKey, true, true); // Deliver an already superseded success through the real UI commit path.
            Require(!win.FluxerButton.Visible && win.OpenedUrlForCheck == null, "A stale completion restored readiness.");
            File.WriteAllText(gameExe, "Private fixture; never executed.");
            win.RequestReadiness();
            PumpUntil(delegate { return win.FluxerButton.Visible; }, "Restored game fixture did not revalidate.");
            win.FluxerButton.PerformClick();
            File.Delete(gameExe); win.RequestReadiness();
            completed = win.ReadinessCompletions;
            PumpUntil(delegate { return win.ReadinessCompletions > completed; }, "Invalidated pending click did not settle.");
            Require(!win.FluxerButton.Visible && win.OpenedUrlForCheck == null, "Invalidated pending click opened Fluxer.");
            checks.Add("Game removal immediately invalidates detected readiness; stale UI completion and cancelled pending click cannot restore it or navigate");

            File.WriteAllText(gameExe, "Private fixture; never executed.");
            win.RequestReadiness();
            PumpUntil(delegate { return win.FluxerButton.Visible; }, "Restored fixture did not revalidate.");
            string component = Path.Combine(package, "EXO-Runtime", "fixture-runtime.dll");
            File.Delete(component);
            PumpUntil(delegate { return !win.FluxerButton.Visible; }, "Removing a required component did not invalidate readiness.");
            Part(package, "EXO-Runtime/fixture-runtime.dll");
            win.RequestReadiness();
            PumpUntil(delegate { return win.FluxerButton.Visible; }, "Restored component did not revalidate.");
            checks.Add("Required component removal hides Fluxer and restoration requires a fresh real setup check");
            string helperPath = Path.Combine(package, "EXO-Launcher", "Compatibility", "Persistent-WarmCache.ps1");
            string oldStamp = File.ReadAllText(stamp), oldSelection = File.ReadAllText(selection);
            File.Delete(helperPath);
            completed = win.ReadinessCompletions; win.RequestReadiness();
            PumpUntil(delegate { return win.ReadinessCompletions > completed; }, "Missing warm-cache support did not complete a readiness rejection.");
            Require(!win.FluxerButton.Visible, "Missing required warm-cache support was considered ready.");
            int setupCount = win.SetupCompletions;
            win.FolderPickerForCheck = delegate(string previous) { return game; };
            win.ChooseGameFolder();
            PumpUntil(delegate { return !win.SetupBusy && win.SetupCompletions > setupCount; }, "Normal Setup did not reject missing warm-cache support.");
            Require(win.StatusText.Contains("Persistent-WarmCache.ps1") && File.ReadAllText(stamp) == oldStamp &&
                File.ReadAllText(selection) == oldSelection, "Missing helper did not preserve the prior setup or identify its dependency.");
            Part(package, "EXO-Launcher/Compatibility/Persistent-WarmCache.ps1");
            win.RequestReadiness();
            PumpUntil(delegate { return win.FluxerButton.Visible; }, "Restored warm-cache helper did not revalidate.");
            checks.Add("Required warm-cache helper is tracked: removal fails real readiness and normal Setup, preserves selection/stamp, and restoration revalidates");
        }
        string nested = Path.Combine(package, "EXO-Launcher");
        Require(ExoLauncher.PackageRoot(nested).Equals(package, StringComparison.OrdinalIgnoreCase), "Nested launcher root resolution failed.");
        using (var win = new LauncherWindow(nested, Path.Combine(package, "qa-pref.txt"), true))
        {
            ShowFixture(win);
            PumpUntil(delegate { return win.FluxerButton.Visible; }, "Nested alias did not validate the same package.");
            Capture(win, Path.Combine(results, "launcher-nested-after-validation.png"));
        }
        checks.Add("Root and EXO-Launcher nested aliases share the same validated package gate");
        ExerciseFolderSetup(package, game, results, checks);
        return Hash(script);
    }

    private static void ExerciseFolderSetup(string package, string game, string results, List<string> checks)
    {
        Trace("FOLDER begin " + package);
        string selection = Path.Combine(package, "EXO-Launcher", "game-folder.txt");
        string stamp = Path.Combine(package, "EXO-Launcher", "offline-setup.sha256");
        string component = Path.Combine(package, "EXO-Runtime", "fixture-runtime.dll");
        string nextGame = Path.Combine(Path.GetDirectoryName(package), "Changed game & spaces (QA)");
        Directory.CreateDirectory(nextGame);
        File.WriteAllText(Path.Combine(nextGame, "game_scarlett_master.exe"), "Private setup fixture; never executed.");
        File.Delete(selection); File.Delete(stamp);
        Require(ExoLauncher.NeedsFirstSelection(package), "An absent selection did not request first-run setup.");
        File.WriteAllText(selection, "  \r\n");
        Require(ExoLauncher.NeedsFirstSelection(package), "An empty selection did not request first-run setup.");
        File.WriteAllText(selection, Path.Combine(package, "Unavailable saved folder"));
        Require(!ExoLauncher.NeedsFirstSelection(package), "An unavailable saved selection incorrectly requested another automatic picker.");
        File.Delete(selection);
        string inheritedExo = Environment.GetEnvironmentVariable("EXO_GAME_DIR");
        string inheritedVictory = Environment.GetEnvironmentVariable("VICTORY_GAME_DIR");
        try
        {
            Environment.SetEnvironmentVariable("EXO_GAME_DIR", Path.Combine(package, "Wrong inherited game"));
            Environment.SetEnvironmentVariable("VICTORY_GAME_DIR", Path.Combine(package, "Wrong inherited game"));
            using (var win = new LauncherWindow(package, Path.Combine(package, "qa-pref.txt"), true))
            {
                Trace("FOLDER first window showing");
                ShowFixture(win);
                Trace("FOLDER first window shown");
                Require(win.FolderPrompts == 0, "A private fixture auto-opened a folder picker.");
                win.FolderPickerForCheck = delegate { return null; };
                win.FolderButton.PerformClick();
                Require(win.FolderPrompts == 1 && !win.SetupBusy && !File.Exists(selection) && !File.Exists(stamp),
                    "Cancelling first-run selection changed setup state.");
                Require(!win.FluxerButton.Visible && win.StatusText.Contains("cancelled"), "Cancelled first selection exposed readiness.");
                checks.Add("First-run selection is required only when absent or empty; fixtures suppress automatic dialogs and cancelled selection writes nothing");
                Trace("FOLDER first cancellation passed");

                win.FolderPickerForCheck = delegate { return game; };
                Trace("FOLDER first setup clicking");
                win.FolderButton.PerformClick();
                Trace("FOLDER first setup clicked; busy=" + win.SetupBusy);
                Require(win.SetupBusy && !win.PlayButton.Enabled && !win.FolderButton.Enabled && !win.ConsoleProfile.Enabled, "Setup did not run as an owned background operation with profile controls locked.");
                PumpUntil(delegate { return !win.SetupBusy && win.FluxerButton.Visible; }, "Real setup did not persist and validate the first selected folder.");
                Require(ExoLauncher.SavedGame(package) == game && File.ReadAllText(stamp).Trim() == Hash(Path.Combine(package, "Components", "manifest.json")),
                    "Normal Setup did not persist the explicit folder and matching stamp.");
                Capture(win, Path.Combine(results, "launcher-after-setup.png"));
                checks.Add("Normal real Setup runs asynchronously, hashes the synthetic bundled files and saves the explicit selected folder despite conflicting inherited paths");
                Trace("FOLDER first setup passed");

                string beforeSelection = File.ReadAllText(selection), beforeStamp = File.ReadAllText(stamp);
                int finished = win.SetupCompletions;
                File.Delete(component);
                win.FolderPickerForCheck = delegate { return nextGame; };
                Trace("FOLDER missing-component setup clicking");
                win.FolderButton.PerformClick();
                Trace("FOLDER missing-component setup clicked; busy=" + win.SetupBusy);
                PumpUntil(delegate { return win.SetupCompletions > finished && !win.SetupBusy; }, "Failed normal setup did not report completion.");
                Require(win.StatusText.Contains("missing bundled file") && !win.FluxerButton.Visible &&
                    File.ReadAllText(selection) == beforeSelection && File.ReadAllText(stamp) == beforeStamp,
                    "Setup failure did not show the real error and preserve the prior saved selection.");
                checks.Add("A missing bundled component fails real normal Setup, displays its diagnostic and preserves the previous selection and stamp");
                Trace("FOLDER missing-component setup passed");

                Part(package, "EXO-Runtime/fixture-runtime.dll");
                finished = win.SetupCompletions;
                Trace("FOLDER change setup clicking");
                win.FolderButton.PerformClick();
                Trace("FOLDER change setup clicked; busy=" + win.SetupBusy);
                PumpUntil(delegate { return win.SetupCompletions > finished && win.FluxerButton.Visible; }, "Change game folder did not validate the new selection.");
                Require(ExoLauncher.SavedGame(package) == nextGame && !ExoLauncher.NeedsFirstSelection(package), "Changed selection was not persisted.");
                Trace("FOLDER change setup passed");
                beforeSelection = File.ReadAllText(selection); beforeStamp = File.ReadAllText(stamp);
                win.FolderPickerForCheck = delegate { return null; };
                Trace("FOLDER cancel existing clicking");
                win.FolderButton.PerformClick();
                Trace("FOLDER cancel existing clicked");
                PumpUntil(delegate { return win.FluxerButton.Visible; }, "Cancelling Change did not revalidate the unchanged saved folder.");
                Require(File.ReadAllText(selection) == beforeSelection && File.ReadAllText(stamp) == beforeStamp,
                    "Cancelled Change modified an existing selection.");
                checks.Add("Change game folder persists the new successful selection; cancelling a later change preserves it and requires fresh readiness");
                Trace("FOLDER cancel existing passed; closing window");
            }
            Trace("FOLDER first window disposed; reopening");
            using (var reopened = new LauncherWindow(package, Path.Combine(package, "qa-pref.txt"), true))
            {
                ShowFixture(reopened);
                Trace("FOLDER reopened window shown");
                PumpUntil(delegate { return reopened.FluxerButton.Visible; }, "Reopened launcher did not validate its saved selection.");
                Require(reopened.FolderPrompts == 0 && reopened.FolderButton.Text == "Change game folder", "Reopening unnecessarily requested folder selection.");
                Trace("FOLDER reopened readiness passed; closing window");
            }
            Trace("FOLDER reopened window disposed");
            checks.Add("Reopening uses the saved game folder, keeps Change game folder available and revalidates Fluxer without prompting");

            foreach (string name in new[] { ExoLauncher.Play, ExoLauncher.Warm })
            {
                Trace("FOLDER selected wrapper start " + name);
                string output = name == ExoLauncher.Play ? "qa-selected-play.txt" : "qa-selected-warm.txt";
                File.WriteAllLines(Path.Combine(package, name), new[] { "@echo off", ">\"" + output + "\" echo \"%EXO_GAME_DIR%\"",
                    ">>\"" + output + "\" echo \"%VICTORY_GAME_DIR%\"", "exit /b 0" });
                using (var process = ExoLauncher.StartWrapper(package, name, true, true, null))
                    Require(process.WaitForExit(12000) && process.ExitCode == 0, "Selected-folder wrapper fixture failed.");
                string[] selected = File.ReadAllLines(Path.Combine(package, output));
                Require(selected.Length == 2 && selected[0].Trim('"') == nextGame && selected[1].Trim('"') == nextGame,
                    "A wrapper inherited a different game folder instead of the saved selection.");
                Trace("FOLDER selected wrapper passed " + name);
            }
            checks.Add("Actual Play and Warm wrapper children receive the persisted selection in both game-folder variables instead of conflicting inherited paths");
        }
        finally
        {
            Environment.SetEnvironmentVariable("EXO_GAME_DIR", inheritedExo);
            Environment.SetEnvironmentVariable("VICTORY_GAME_DIR", inheritedVictory);
            Trace("FOLDER inherited environment restored");
        }
    }

    private static void ExerciseWatcherClose(string folder, List<string> checks)
    {
        Trace("WATCHER contention regression beginning");
        folder = Path.Combine(folder, "Watcher lock fixture");
        Directory.CreateDirectory(Path.Combine(folder, "Components"));
        File.WriteAllText(Path.Combine(folder, "Components", "manifest.json"), "{\"schema\":3,\"components\":[],\"redistributables\":[],\"launcherFiles\":[]}");
        using (var settled = new ManualResetEvent(false))
        using (var requestFinished = new ManualResetEvent(false))
        using (var readiness = new SetupReadiness(folder, delegate(int token, string key, bool ready, bool complete)
        {
            if (complete) { try { settled.Set(); } catch (ObjectDisposedException) { } }
        }))
        {
            // This private fixture has no setup/selection/stamp, so settling only
            // installs real metadata watchers and never launches PowerShell.
            PumpUntil(delegate { return settled.WaitOne(0); }, "Metadata watcher fixture did not settle.");
            var flags = BindingFlags.Instance | BindingFlags.NonPublic;
            object gate = typeof(SetupReadiness).GetField("gate", flags).GetValue(readiness);
            FileSystemWatcher watcher;
            lock (gate)
            {
                var list = (List<FileSystemWatcher>)typeof(SetupReadiness).GetField("watchers", flags).GetValue(readiness);
                Require(list.Count > 0, "Metadata watcher fixture has no watcher.");
                watcher = list[0];
            }
            Require(watcher.EnableRaisingEvents, "Metadata watcher was not active.");
            Exception closeError = null, requestError = null;
            int requestToken = 0;
            var closer = new Thread(delegate()
            {
                try { readiness.Dispose(); }
                catch (Exception e) { closeError = e; }
            });
            var requester = new Thread(delegate()
            {
                try { requestToken = readiness.Request(); }
                catch (Exception e) { requestError = e; }
                finally { requestFinished.Set(); }
            });
            closer.IsBackground = requester.IsBackground = true;
            bool shutdownStarted = false, gateAvailable = false, requestStarted = false;
            Monitor.Enter(watcher);
            try
            {
                closer.Start();
                var deadline = Stopwatch.StartNew();
                while (watcher.EnableRaisingEvents && deadline.ElapsedMilliseconds < 5000) Thread.Sleep(1);
                shutdownStarted = !watcher.EnableRaisingEvents;
                if (shutdownStarted)
                {
                    requester.Start(); requestStarted = true;
                    gateAvailable = requestFinished.WaitOne(1500);
                }
            }
            finally { Monitor.Exit(watcher); }
            // Always release the held monitor and join before asserting. The
            // old lock order fails promptly without leaving a deadlocked test.
            bool closeJoined = closer.Join(5000);
            bool requestJoined = !requestStarted || requester.Join(5000);
            Require(shutdownStarted && closeJoined && requestJoined && closeError == null && requestError == null,
                "Watcher contention fixture could not finish cleanup.");
            Require(gateAvailable && requestToken == -1,
                "Readiness disposal held its gate while waiting for the watcher monitor.");
        }
        checks.Add("Disposal releases the readiness gate before waiting for a real watcher monitor; a concurrent disposed Request returns and both helpers finish");
        Trace("WATCHER contention regression passed");
    }

    internal static int Run(string resultDir)
    {
        Directory.CreateDirectory(resultDir);
        progressFile = Path.Combine(resultDir, "launcher-qa-progress.log");
        Trace("RUN BEGIN");
        string root=Path.Combine(Path.GetTempPath(),"EXO-QA-"+Guid.NewGuid().ToString("N"));
        string folder=Path.Combine(root,"Release with spaces & parentheses (QA)");
        var checks=new List<string>();
        var result=new Dictionary<string,object>();
        int code=0;
        try
        {
            Directory.CreateDirectory(folder);
            File.WriteAllText(Path.Combine(folder,"qa.marker"),Token);
            File.Copy(Assembly.GetExecutingAssembly().Location,Path.Combine(folder,"EXO Launcher.exe"));
            ExerciseWatcherClose(folder, checks);
            foreach (string name in new[]{"play","warm"})
                File.WriteAllLines(Path.Combine(folder,name=="play"?ExoLauncher.Play:ExoLauncher.Warm),new[]{
                    "@echo off","cd > qa.cwd",">qa.staging echo "+name,">>qa.staging echo %EXO_SKIP_PRERECORDED%",">>qa.staging echo %EXO_CONFIG%",">>qa.staging echo %EXO_KEEP_WARM_CACHE%",">>qa.staging echo %VICTORY_CONSOLE%",">>qa.staging echo %EXO_CONSOLE_PROFILE%","move /y qa.staging qa.started >nul","\".\\EXO Launcher.exe\" --qa-finish","exit /b %errorlevel%"
                });
            string prefs=Path.Combine(folder,"pref.txt");
            Require(ExoLauncher.ReadMovies(prefs),"default movie setting");
            checks.Add("new preferences default to skipping prerecorded movies");
            string oldPrefs = Path.Combine(folder, "Hydra", "pref.txt");
            Directory.CreateDirectory(Path.GetDirectoryName(oldPrefs));
            File.WriteAllText(oldPrefs, "0");
            Require(!ExoLauncher.ReadMovies(prefs) && File.ReadAllText(prefs) == "0", "earlier movie preference");
            ExoLauncher.SaveMovies(prefs, true);
            Require(ExoLauncher.ReadMovies(prefs) && File.ReadAllText(oldPrefs) == "0", "current preference has priority");
            checks.Add("the earlier movie preference is migrated once and the current setting takes precedence");
            string cachePrefs=ExoLauncher.WarmCachePreference(prefs);
            Require(!ExoLauncher.ReadKeepWarmCache(cachePrefs),"warm cache must be opt in");
            ExoLauncher.SaveMovies(cachePrefs,true);
            Require(ExoLauncher.ReadKeepWarmCache(cachePrefs),"warm cache persistence");
            File.WriteAllText(cachePrefs,"corrupt");
            Require(!ExoLauncher.ReadKeepWarmCache(cachePrefs),"corrupt warm preference must not enable reuse");
            ExoLauncher.SaveMovies(cachePrefs,false);
            checks.Add("warm-cache reuse is opt in, persists both states, and fails closed on an invalid preference");
            string consolePrefs=ExoLauncher.ConsolePreference(prefs);
            Require(ExoLauncher.ReadConsoleProfile(consolePrefs)=="series-s","new console preference must default to Series S");
            string movieBefore=File.ReadAllText(prefs), cacheBefore=File.ReadAllText(cachePrefs);
            ExoLauncher.SaveConsoleProfile(consolePrefs,"series-x");
            using (var reopened=new LauncherWindow(folder,prefs,true))
            {
                Require(reopened.SelectedConsole=="series-x" && reopened.ConsoleProfile.Items.Count==2 &&
                    reopened.ConsoleProfile.DropDownStyle==ComboBoxStyle.DropDownList &&
                    reopened.ConsoleProfile.AccessibleName=="Xbox console profile","Series X persistence and accessible two-choice selector");
                reopened.ConsoleProfile.SelectedIndex=0;
                Require(ExoLauncher.ReadConsoleProfile(consolePrefs)=="series-s","Series S selection did not persist");
                reopened.ConsoleProfile.SelectedIndex=1;
                Require(ExoLauncher.ReadConsoleProfile(consolePrefs)=="series-x","Series X selection did not persist");
            }
            Require(File.ReadAllText(prefs)==movieBefore && File.ReadAllText(cachePrefs)==cacheBefore,"console selection changed another preference");
            File.WriteAllText(consolePrefs,"not-a-console");
            using (var fallback=new LauncherWindow(folder,prefs,true)) Require(fallback.SelectedConsole=="series-s","invalid console preference fallback");
            Require(File.ReadAllText(consolePrefs)=="not-a-console","reading an invalid preference rewrote it");
            File.WriteAllText(consolePrefs,new string('x',64));
            Require(ExoLauncher.ReadConsoleProfile(consolePrefs)=="series-s","oversized console preference fallback");
            ExoLauncher.SaveConsoleProfile(consolePrefs,"series-s");
            checks.Add("console selector defaults to Series S, persists either choice atomically, rejects invalid saved values and preserves other preferences");
            using (var win=new LauncherWindow(folder,prefs,true))
            {
                win.StartPosition=FormStartPosition.Manual;
                win.Location=new Point(-24000,-24000);
                win.ShowInTaskbar=false;
                win.Opacity=0;
                win.Show();
                Application.DoEvents();
                Require(win.PlayButton.Right<win.WarmButton.Left && win.WarmButton.Right<=win.ClientSize.Width &&
                    win.WarmButton.Bottom<win.ConsoleProfile.Top && win.ConsoleProfile.Bottom<win.ConsoleNote.Top &&
                    win.ConsoleNote.Bottom<win.Movies.Top && win.Movies.Bottom<win.KeepWarmCache.Top &&
                    win.KeepWarmCache.Bottom<win.FolderButton.Top && win.FolderButton.Bottom<win.ClientSize.Height &&
                    TextRenderer.MeasureText(win.ConsoleNote.Text,win.ConsoleNote.Font).Width<=win.ConsoleNote.Width,"control bounds and profile note visibility");
                using (var bmp=new Bitmap(win.Width,win.Height))
                {
                    win.DrawToBitmap(bmp,new Rectangle(0,0,bmp.Width,bmp.Height));
                    bmp.Save(Path.Combine(resultDir,"launcher-preview.png"),ImageFormat.Png);
                }
                win.Close();
            }
            checks.Add("offscreen WinForms render and control bounds");
            Exercise(folder,"play",false,checks);
            Exercise(folder,"play",true,checks);
            Exercise(folder,"warm",true,checks);
            Exercise(folder,"play",true,checks,"series-x");
            Exercise(folder,"warm",true,checks,"series-x");
            File.WriteAllText(Path.Combine(folder, ExoLauncher.Play), "@echo off\r\nexit /b 37\r\n");
            using (var win = new LauncherWindow(folder, prefs, true))
            {
                win.StartPosition = FormStartPosition.Manual;
                win.Location = new Point(-24000, -24000);
                win.ShowInTaskbar = false;
                win.Opacity = 0;
                win.Show();
                win.PlayButton.PerformClick();
                var timer = Stopwatch.StartNew();
                while (!win.PlayButton.Enabled && timer.ElapsedMilliseconds < 12000)
                {
                    Application.DoEvents();
                    Thread.Sleep(15);
                }
                Require(win.PlayButton.Enabled && win.WarmButton.Enabled && win.ConsoleProfile.Enabled && win.StatusText.Contains("code 37"),
                        "wrapper exit code was not shown");
            }
            checks.Add("the launcher shows a nonzero wrapper exit code and re-enables the controls");
            File.WriteAllText(Path.Combine(folder, ExoLauncher.Play), "@echo off\r\nexit /b -1073741819\r\n");
            using (var win = new LauncherWindow(folder, prefs, true))
            {
                win.StartPosition = FormStartPosition.Manual;
                win.Location = new Point(-24000, -24000);
                win.ShowInTaskbar = false;
                win.Opacity = 0;
                win.Show();
                win.PlayButton.PerformClick();
                PumpUntil(delegate { return win.PlayButton.Enabled; }, "Access-violation fixture did not finish.");
                Require(win.StatusText.Contains("Access violation") && win.StatusText.Contains("0xC0000005") &&
                    win.StatusText.Contains("-1073741819") && win.CrashReportLink.Visible && win.CrashReportLink.Enabled,
                    "Access violation was not classified with its signed and hexadecimal codes and report link.");
                win.OpenCrashReport();
                string savedReport = win.OpenedReportForCheck;
                Require(savedReport != null && File.ReadAllText(savedReport).Contains("-1073741819 (0xC0000005)"),
                    "The report action did not select the matching persisted report.");
                Require(win.CrashReportLink.Bottom < win.FluxerButton.Top,
                    "The crash-report action overlaps the footer.");
                using (var bmp = new Bitmap(win.Width, win.Height))
                {
                    win.DrawToBitmap(bmp, new Rectangle(0, 0, bmp.Width, bmp.Height));
                    bmp.Save(Path.Combine(resultDir, "launcher-crash-preview.png"), ImageFormat.Png);
                }
                File.WriteAllText(Path.Combine(folder, ExoLauncher.Play), "@echo off\r\nexit /b 0\r\n");
                win.PlayButton.PerformClick();
                PumpUntil(delegate { return win.PlayButton.Enabled; }, "Normal-exit fixture did not finish.");
                Require(win.StatusText == "" && !win.CrashReportLink.Visible && File.Exists(savedReport),
                    "Normal exit must clear the error action without deleting the prior crash report.");
            }
            checks.Add("native signed access-violation exit reaches GUI classification and the matching report action; normal exit preserves the previous report and clears the action");
            File.Delete(Path.Combine(folder, "qa.release"));
            File.WriteAllLines(Path.Combine(folder, ExoLauncher.Warm), new[] {
                "@echo off", "> \"%EXO_WARM_PROGRESS_FILE%\" echo active", ">> \"%EXO_WARM_PROGRESS_FILE%\" echo Worker 40 / 80 attempted. 40 built.",
                "\".\\EXO Launcher.exe\" --qa-finish", "> \"%EXO_WARM_PROGRESS_FILE%\" echo complete",
                ">> \"%EXO_WARM_PROGRESS_FILE%\" echo Warm complete. 80 built, 12 already cached.", "exit /b 0"
            });
            using (var win = new LauncherWindow(folder, prefs, true))
            {
                win.StartPosition = FormStartPosition.Manual;
                win.Location = new Point(-24000, -24000);
                win.ShowInTaskbar = false;
                win.Opacity = 0;
                win.Show();
                win.WarmButton.PerformClick();
                var timer = Stopwatch.StartNew();
                while (!win.StatusText.Contains("40 / 80") && timer.ElapsedMilliseconds < 10000)
                {
                    Application.DoEvents();
                    Thread.Sleep(15);
                }
                Require(win.StatusText.Contains("40 / 80") && !win.WarmButton.Enabled && !win.ConsoleProfile.Enabled, "live worker counts or locked profile control were not visible");
                File.WriteAllText(Path.Combine(folder, "qa.release"), "1");
                timer.Restart();
                while (!win.WarmButton.Enabled && timer.ElapsedMilliseconds < 10000)
                {
                    Application.DoEvents();
                    Thread.Sleep(15);
                }
                Require(win.WarmButton.Enabled && win.PlayButton.Enabled && win.ConsoleProfile.Enabled && win.StatusText.Contains("80 built, 12 already cached"),
                        "the final shader counts were not retained");
                win.Movies.Checked = !win.Movies.Checked;
                Require(win.StatusText.Contains("80 built"), "changing movie preferences cleared the warm result");
                File.WriteAllLines(Path.Combine(folder, ExoLauncher.Warm), new[] {
                    "@echo off", "> \"%EXO_WARM_PROGRESS_FILE%\" echo active",
                    ">> \"%EXO_WARM_PROGRESS_FILE%\" echo Worker 2 / 5 attempted.", "exit /b 255"
                });
                win.WarmButton.PerformClick();
                timer.Restart();
                while (!win.WarmButton.Enabled && timer.ElapsedMilliseconds < 10000)
                {
                    Application.DoEvents();
                    Thread.Sleep(15);
                }
                Require(win.StatusText.Contains("interrupted (exit 255)") && win.StatusText.Contains("2 / 5"),
                        "interrupting the batch did not retain the latest worker counts");
            }
            checks.Add("live worker counts before process exit, retained completion counts and usable controls afterward");
            checks.Add("Windows batch interruption preserves exit 255 and the latest reported worker counts");
            Trace("Core checks passed; entering readiness and folder checks");
            result["readiness_setup_script_sha256"] = ExerciseFluxer(root, resultDir, checks);
            result["passed"]=true;
            Trace("All " + checks.Count + " checks passed");
        }
        catch(Exception e) { result["passed"]=false; result["error"]=e.ToString(); code=1; Trace("FAIL " + e); }
        finally
        {
            Trace("FINALIZE code=" + code + " checks=" + checks.Count);
            if(code==0 && IsFixture(folder))
            {
                for(int i=0;i<20;i++) { try { Directory.Delete(root,true);break; } catch(IOException){Thread.Sleep(50);} catch(UnauthorizedAccessException){Thread.Sleep(50);} }
            }
            result["checks"]=checks;
            result["real_game_launched"]=false;
            result["browser_opened"]=false;
            result["fluxer_url_checked"]=ExoLauncher.FluxerUrl;
            result["readiness_fixture_scope"]="unchanged real Setup -CheckReady against small synthetic component/game files; cancellation leaves selection absent; stale completion injected through production UI acceptance";
            result["setup_fixture_scope"]="real normal Setup with synthetic components and game placeholders; picker choices/cancellation injected through production selection path; actual wrapper children verify explicit selected-folder environment";
            result["settings_scope"]="private temporary fixture";
            File.WriteAllText(Path.Combine(resultDir,"launcher-qa.json"),new JavaScriptSerializer().Serialize(result)+Environment.NewLine);
            Trace("RUN END code=" + code);
        }
        return code;
    }
}

