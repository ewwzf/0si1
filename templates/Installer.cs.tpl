using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Win32;

namespace InstallerStudioRuntime
{
    internal static class Program
    {
        [STAThread]
        private static void Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            bool silent = false;
            string overrideDir = null;
            foreach (string a in args)
            {
                if (string.Equals(a, "/S", StringComparison.OrdinalIgnoreCase)) silent = true;
                if (a.StartsWith("/D=", StringComparison.OrdinalIgnoreCase)) overrideDir = a.Substring(3).Trim('"');
            }
            Config cfg = Config.Load();
            if (silent)
            {
                try { InstallerForm.InstallSilent(cfg, overrideDir); Environment.Exit(0); }
                catch (Exception ex) { try { File.WriteAllText(Path.Combine(Path.GetTempPath(), "installer-studio-install-error.log"), ex.ToString()); } catch { } Environment.Exit(1); }
                return;
            }
            Application.Run(new InstallerForm(cfg, overrideDir));
        }
    }

    internal sealed class Config
    {
        private Dictionary<string, object> d;

        public static Config Load()
        {
            Config c = new Config();
            using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream("installer.json"))
            {
                using (StreamReader r = new StreamReader(s, System.Text.Encoding.UTF8))
                {
                    c.d = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(r.ReadToEnd());
                }
            }
            return c;
        }

        public string S(string key, string fallback)
        {
            object v;
            if (d.TryGetValue(key, out v) && v != null) return Convert.ToString(v);
            return fallback;
        }

        public bool B(string key, bool fallback)
        {
            object v;
            if (d.TryGetValue(key, out v) && v != null)
            {
                if (v is bool) return (bool)v;
                bool b;
                if (bool.TryParse(Convert.ToString(v), out b)) return b;
            }
            return fallback;
        }

        public int I(string key, int fallback)
        {
            object v;
            int i;
            if (d.TryGetValue(key, out v) && v != null && int.TryParse(Convert.ToString(v), out i)) return i;
            return fallback;
        }

        public double D(string key, double fallback)
        {
            object v;
            double x;
            if (d.TryGetValue(key, out v) && v != null && double.TryParse(Convert.ToString(v), out x)) return x;
            return fallback;
        }
    }

    internal sealed class ConcatStream : Stream
    {
        private readonly FileStream[] parts;
        private readonly long[] starts;
        private readonly long length;
        private long position;

        public ConcatStream(string[] paths)
        {
            parts = new FileStream[paths.Length];
            starts = new long[paths.Length];
            long total = 0;
            for (int i = 0; i < paths.Length; i++)
            {
                parts[i] = new FileStream(paths[i], FileMode.Open, FileAccess.Read, FileShare.Read);
                starts[i] = total;
                total += parts[i].Length;
            }
            length = total;
        }

        public override bool CanRead { get { return true; } }
        public override bool CanSeek { get { return true; } }
        public override bool CanWrite { get { return false; } }
        public override long Length { get { return length; } }
        public override long Position
        {
            get { return position; }
            set { Seek(value, SeekOrigin.Begin); }
        }

        public override int Read(byte[] buffer, int offset, int count)
        {
            if (position >= length || count <= 0) return 0;
            int totalRead = 0;
            while (count > 0 && position < length)
            {
                int index = 0;
                while (index < parts.Length - 1 && position >= starts[index] + parts[index].Length) index++;
                long local = position - starts[index];
                if (local >= parts[index].Length) break;
                parts[index].Position = local;
                int want = (int)Math.Min(count, parts[index].Length - local);
                int read = parts[index].Read(buffer, offset, want);
                if (read <= 0) break;
                totalRead += read;
                offset += read;
                count -= read;
                position += read;
            }
            return totalRead;
        }

        public override long Seek(long offset, SeekOrigin origin)
        {
            long next = origin == SeekOrigin.Begin ? offset : origin == SeekOrigin.Current ? position + offset : length + offset;
            if (next < 0) throw new IOException("无效的流位置。");
            position = next;
            return position;
        }

        public override void Flush() { }
        public override void SetLength(long value) { throw new NotSupportedException(); }
        public override void Write(byte[] buffer, int offset, int count) { throw new NotSupportedException(); }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                foreach (FileStream f in parts) { try { f.Dispose(); } catch { } }
            }
            base.Dispose(disposing);
        }
    }

    internal sealed class InstallerForm : Form
    {
        private const int W = 1080;
        private const int H = 690;
        private const int H_EXPANDED = 800;
        private const int PANEL_TOP = 470;

        private readonly Config cfg;
        private readonly string product;
        private readonly string version;
        private readonly string publisher;
        private readonly string exeName;
        private readonly string scope;
        private readonly string accentHex;
        private readonly string fontFamily;
        private readonly float windowScale;
        private readonly int windowRadius;
        private readonly float buttonRadius;
        private readonly int logoSize;
        private readonly Color panelColor;
        private readonly bool licenseEnabled;
        private readonly bool showVersion;
        private readonly bool customPanel;
        private readonly string[] optLabels = new string[4];
        private readonly bool[] optValues = new bool[4];
        private readonly string[] extraLabels = new string[2];
        private readonly bool[] extraValues = new bool[2];

        private readonly Image cover;
        private readonly Image logo;
        private readonly float dpi;
        private readonly Font fTitle, fTagline, fBody, fSmall, fTiny, fButton, fBig, fFinish, fInstallLabel, fPercent;

        private string installDir;
        private int page; // 0 welcome, 1 installing, 2 finish
        private bool expanded;
        private bool licenseAccepted;
        private int progress;
        private string stageText = "";
        private volatile bool cancelRequested;
        private bool installing;
        private string toast = "";
        private int toastUntil;
        private readonly System.Windows.Forms.Timer toastTimer;
        private PointF mouse;
        private bool hoverInstall, hoverFolder, hoverClose, hoverMin, hoverCustom, hoverCancel, hoverFinishPrimary, hoverFinishSecondary;

        private bool[] optState;
        private bool[] extraState;

        private static readonly Color Muted = Color.FromArgb(158, 162, 173);
        private static readonly Color Green = Color.FromArgb(98, 201, 141);

        public InstallerForm(Config cfg, string overrideDir)
        {
            this.cfg = cfg;
            product = cfg.S("product", "应用程序");
            version = cfg.S("version", "1.0.0");
            publisher = cfg.S("publisher", "");
            exeName = cfg.S("exeName", "app.exe");
            scope = cfg.S("scope", "user");
            accentHex = cfg.S("accent", "#D9B878");
            fontFamily = cfg.S("font", "Microsoft YaHei UI");
            windowScale = (float)Math.Max(0.8, Math.Min(1.2, cfg.D("windowScale", 1.0)));
            windowRadius = Math.Max(0, Math.Min(24, cfg.I("windowRadius", 10)));
            buttonRadius = (float)Math.Max(0, Math.Min(14, cfg.I("buttonRadius", 4)));
            logoSize = Math.Max(24, Math.Min(64, cfg.I("logoSize", 42)));
            panelColor = ParseColor(cfg.S("panelColor", "#101115"), Color.FromArgb(16, 17, 21));
            licenseEnabled = cfg.B("licenseEnabled", true);
            showVersion = cfg.B("showVersion", true);
            customPanel = cfg.B("customPanel", true);
            installDir = Environment.ExpandEnvironmentVariables(overrideDir ?? cfg.S("installDir", Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "App")));

            optLabels[0] = cfg.S("optDesktopLabel", "创建桌面快捷方式");
            optLabels[1] = cfg.S("optQuickLabel", "添加到快速启动栏");
            optLabels[2] = cfg.S("optStartLabel", "创建开始菜单项");
            optLabels[3] = cfg.S("optAutoLabel", "开机自动启动");
            optValues[0] = cfg.B("optDesktop", true);
            optValues[1] = cfg.B("optQuick", false);
            optValues[2] = cfg.B("optStart", true);
            optValues[3] = cfg.B("optAuto", false);
            optState = new bool[] { optValues[0], optValues[1], optValues[2], optValues[3] };
            extraState = new bool[] { optValues[2], optValues[3] };

            extraLabels[0] = optLabels[2];
            extraLabels[1] = optLabels[3];

            cover = LoadImage("cover.png");
            logo = TryLoadImage("logo.png");

            dpi = CreateGraphics().DpiX / 96f * windowScale;
            Rectangle wa = Screen.PrimaryScreen.WorkingArea;
            float fit = Math.Min((wa.Width - 24f) / W, (wa.Height - 24f) / H_EXPANDED);
            if (fit < dpi) dpi = fit;
            if (dpi < 0.75f) dpi = 0.75f;
            FontFamily fam;
            try { fam = new FontFamily(fontFamily); }
            catch { fam = new FontFamily("Microsoft YaHei UI"); }

            fTitle = new Font(fam, 55, FontStyle.Bold, GraphicsUnit.Pixel);
            fTagline = new Font(fam, 17, FontStyle.Regular, GraphicsUnit.Pixel);
            fBody = new Font(fam, 14, FontStyle.Regular, GraphicsUnit.Pixel);
            fSmall = new Font(fam, 12.5f, FontStyle.Regular, GraphicsUnit.Pixel);
            fTiny = new Font(fam, 11.5f, FontStyle.Regular, GraphicsUnit.Pixel);
            fButton = new Font(fam, 19, FontStyle.Bold, GraphicsUnit.Pixel);
            fBig = new Font(fam, 42, FontStyle.Bold, GraphicsUnit.Pixel);
            fFinish = new Font(fam, 15, FontStyle.Regular, GraphicsUnit.Pixel);
            fInstallLabel = new Font(fam, 20, FontStyle.Regular, GraphicsUnit.Pixel);
            fPercent = new Font(fam, 30, FontStyle.Bold, GraphicsUnit.Pixel);

            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.FromArgb(9, 10, 13);
            DoubleBuffered = true;
            KeyPreview = true;
            Text = cfg.S("windowTitle", product + " 安装程序");
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);

            ClientSize = new Size(S(W), S(H));
            toastTimer = new System.Windows.Forms.Timer();
            toastTimer.Interval = 120;
            toastTimer.Tick += delegate { if (Environment.TickCount > toastUntil) { toast = ""; toastTimer.Stop(); Invalidate(); } };
            UpdateRegion();
        }

        private int S(float v) { return (int)Math.Round(v * dpi); }

        private void UpdateRegion()
        {
            using (GraphicsPath p = Round(new RectangleF(0, 0, ClientSize.Width, ClientSize.Height), S(windowRadius)))
            {
                Region = new Region(p);
            }
        }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams cp = base.CreateParams;
                cp.ClassStyle |= 0x20000;
                return cp;
            }
        }

        private static Image LoadImage(string name)
        {
            using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream(name))
            {
                if (s == null) return null;
                using (MemoryStream ms = new MemoryStream())
                {
                    s.CopyTo(ms);
                    ms.Position = 0;
                    return Image.FromStream(ms);
                }
            }
        }

        private static Image TryLoadImage(string name)
        {
            try { return LoadImage(name); } catch { return null; }
        }

        private Color Accent { get { return ParseColor(accentHex, Color.FromArgb(217, 184, 120)); } }
        private Color TextColor { get { return ParseColor(cfg.S("textColor", "#F4F1EA"), Color.FromArgb(244, 241, 234)); } }

        private static Color ParseColor(string hex, Color fallback)
        {
            try
            {
                hex = hex.TrimStart('#');
                if (hex.Length == 6)
                    return Color.FromArgb(255, Convert.ToInt32(hex.Substring(0, 2), 16), Convert.ToInt32(hex.Substring(2, 2), 16), Convert.ToInt32(hex.Substring(4, 2), 16));
            }
            catch { }
            return fallback;
        }

        private static Color Blend(Color a, Color b, float t)
        {
            return Color.FromArgb(
                (int)(a.A + (b.A - a.A) * t),
                (int)(a.R + (b.R - a.R) * t),
                (int)(a.G + (b.G - a.G) * t),
                (int)(a.B + (b.B - a.B) * t));
        }

        private static GraphicsPath Round(RectangleF r, float radius)
        {
            GraphicsPath p = new GraphicsPath();
            float d = radius * 2;
            if (radius <= 0.5f) { p.AddRectangle(r); return p; }
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }

        private void FillRound(Graphics g, Brush b, RectangleF r, float rad)
        {
            using (GraphicsPath p = Round(r, rad)) g.FillPath(b, p);
        }

        private void DrawRound(Graphics g, Pen pen, RectangleF r, float rad)
        {
            using (GraphicsPath p = Round(r, rad)) g.DrawPath(pen, p);
        }

        // ---------- painting ----------

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.ScaleTransform(dpi, dpi);

            DrawCover(g);

            if (page == 1) DrawInstalling(g);
            else if (page == 2) DrawFinish(g);
            else DrawWelcome(g);

            DrawWindowChrome(g);
        }

        private void DrawCover(Graphics g)
        {
            g.Clear(Color.FromArgb(9, 10, 13));
            if (cover != null)
            {
                float scale = Math.Max((float)W / cover.Width, (float)ClientSize.Height / dpi / cover.Height);
                float dw = cover.Width * scale, dh = cover.Height * scale;
                g.DrawImage(cover, (W - dw) / 2f, (ClientSize.Height / dpi - dh) / 2f, dw, dh);
            }

            float dim = (float)cfg.D("coverDim", 0.22);
            if (dim > 0) using (SolidBrush b = new SolidBrush(Color.FromArgb((int)(dim * 255), 0, 0, 0))) g.FillRectangle(b, 0, 0, W, ClientSize.Height / dpi);

            using (LinearGradientBrush lb = new LinearGradientBrush(new RectangleF(0, 0, 720, 600), Color.FromArgb(188, 3, 5, 8), Color.FromArgb(0, 3, 5, 8), LinearGradientMode.Horizontal))
                g.FillRectangle(lb, 0, 0, 720, 600);
            using (LinearGradientBrush bb = new LinearGradientBrush(new RectangleF(0, 210, W, 300), Color.FromArgb(0, 3, 4, 6), Color.FromArgb(190, 3, 4, 6), LinearGradientMode.Vertical))
                g.FillRectangle(bb, 0, 210, W, 300);
        }

        private void DrawWindowChrome(Graphics g)
        {
            if (logo != null)
            {
                g.DrawImage(logo, new RectangleF(30, 24, logoSize, logoSize));
            }
            else
            {
                using (SolidBrush b = new SolidBrush(Accent)) FillRound(g, b, new RectangleF(30, 24, logoSize, logoSize), 3);
                using (SolidBrush b = new SolidBrush(Color.FromArgb(18, 16, 12)))
                    DrawText(g, product.Substring(0, 1), fButton, b, new RectangleF(30, 24, logoSize, logoSize), StringAlignment.Center, StringAlignment.Center);
            }

            Color iconColor = Color.FromArgb(215, 219, 226);
            if (hoverMin) using (SolidBrush b = new SolidBrush(Color.FromArgb(36, 255, 255, 255))) FillRound(g, b, new RectangleF(986, 18, 40, 40), 6);
            if (hoverClose) using (SolidBrush b = new SolidBrush(Color.FromArgb(180, 190, 70, 70))) FillRound(g, b, new RectangleF(1030, 18, 40, 40), 6);
            using (Pen pen = new Pen(iconColor, 1.4f))
            {
                g.DrawLine(pen, 998, 38, 1012, 38);
                g.DrawLine(pen, 1043, 30, 1057, 44);
                g.DrawLine(pen, 1057, 30, 1043, 44);
            }
        }

        private void DrawWelcome(Graphics g)
        {
            // Publisher + title
            using (SolidBrush accentBrush = new SolidBrush(Accent))
            {
                using (SolidBrush rule = new SolidBrush(Color.FromArgb(160, accentBrush.Color))) g.FillRectangle(rule, 64, 230, 26, 2);
                DrawSpaced(g, (publisher.Length > 0 ? publisher : "INSTALLER").ToUpperInvariant(), fTiny, accentBrush, 64, 248, 560, 20, 2.4f);
            }
            using (SolidBrush b = new SolidBrush(TextColor)) DrawText(g, product, fTitle, b, new RectangleF(62, 274, 640, 82), StringAlignment.Near, StringAlignment.Near);
            using (SolidBrush b = new SolidBrush(Color.FromArgb(200, TextColor))) DrawText(g, cfg.S("tagline", ""), fTagline, b, new RectangleF(64, 360, 600, 26), StringAlignment.Near, StringAlignment.Near);

            // Bottom panel
            using (SolidBrush pb = new SolidBrush(panelColor)) g.FillRectangle(pb, 0, PANEL_TOP, W, ClientSize.Height / dpi - PANEL_TOP);
            using (Pen line = new Pen(Color.FromArgb(28, 255, 255, 255), 1)) g.DrawLine(line, 0, PANEL_TOP, W, PANEL_TOP);

            // Primary button
            Color accent = Accent;
            RectangleF btn = new RectangleF(280, 402, 520, 60);
            if (hoverInstall) accent = Blend(accent, Color.White, 0.16f);
            using (SolidBrush shadow = new SolidBrush(Color.FromArgb(90, 0, 0, 0))) FillRound(g, shadow, new RectangleF(btn.X, btn.Y + 7, btn.Width, btn.Height), buttonRadius);
            using (LinearGradientBrush bg = new LinearGradientBrush(btn, Blend(accent, Color.White, 0.10f), Blend(accent, Color.Black, 0.10f), LinearGradientMode.Vertical))
                FillRound(g, bg, btn, buttonRadius);
            using (SolidBrush tb = new SolidBrush(Color.FromArgb(32, 25, 14)))
                DrawText(g, cfg.S("buttonText", "立即安装"), fButton, tb, btn, StringAlignment.Center, StringAlignment.Center);

            // Path row
            using (SolidBrush lb = new SolidBrush(Color.FromArgb(225, TextColor))) DrawText(g, cfg.S("pathLabel", "安装路径："), fBody, lb, new RectangleF(64, 499, 104, 30), StringAlignment.Near, StringAlignment.Center);
            bool showPath = cfg.B("showPath", true);
            RectangleF box = new RectangleF(166, 493, 762, 40);
            using (SolidBrush b = new SolidBrush(Color.FromArgb(24, 26, 31))) FillRound(g, b, box, 3);
            using (Pen p = new Pen(Color.FromArgb(46, 50, 58), 1)) DrawRound(g, p, box, 3);
            using (SolidBrush b = new SolidBrush(Color.FromArgb(216, 220, 228)))
                DrawText(g, installDir, fSmall, b, new RectangleF(182, 493, 712, 40), StringAlignment.Near, StringAlignment.Center, true);
            if (showPath)
            {
                RectangleF folder = new RectangleF(936, 493, 42, 40);
                using (SolidBrush b = new SolidBrush(hoverFolder ? Blend(accent, Color.White, 0.15f) : accent)) FillRound(g, b, folder, 3);
                DrawFolder(g, 948, 505, Color.FromArgb(38, 29, 16));
            }

            // Disk space
            long required = Math.Max(1, cfg.I("requiredMB", 100));
            long freeMb = GetFreeMb(installDir);
            using (SolidBrush b = new SolidBrush(Muted))
                DrawText(g, "所需磁盘空间：", fSmall, b, new RectangleF(166, 540, 98, 22), StringAlignment.Near, StringAlignment.Center);
            using (SolidBrush b = new SolidBrush(freeMb >= required ? Green : Color.FromArgb(236, 116, 104)))
                DrawText(g, FormatMb(required) + " / " + FormatMb(freeMb) + " 可用", fSmall, b, new RectangleF(264, 540, 300, 22), StringAlignment.Near, StringAlignment.Center);

            // Main option checkboxes (desktop / quick launch)
            float optY = 572;
            DrawCheckRow(g, 64, optY, optState[0], optLabels[0], fBody);
            DrawCheckRow(g, 316, optY, optState[1], optLabels[1], fBody);

            // License row
            if (licenseEnabled)
            {
                float ly = 614;
                DrawCheckRow(g, 64, ly, licenseAccepted, "", fBody);
                float x = 92;
                using (SolidBrush b = new SolidBrush(Color.FromArgb(205, TextColor)))
                    DrawText(g, cfg.S("licensePrefix", "我已阅读并认可"), fSmall, b, new RectangleF(x, ly - 6, 110, 30), StringAlignment.Near, StringAlignment.Center);
                using (SolidBrush b = new SolidBrush(Accent))
                    DrawText(g, "《" + cfg.S("licenseTitle", "用户协议与隐私政策") + "》", fSmall, b, new RectangleF(x + 96, ly - 6, 360, 30), StringAlignment.Near, StringAlignment.Center);
            }

            // Custom toggle
            if (customPanel)
            {
                float ty = licenseEnabled ? 616 : 582;
                using (SolidBrush b = new SolidBrush(Color.FromArgb(190, TextColor)))
                    DrawText(g, expanded ? "收起自定义" : "自定义安装", fSmall, b, new RectangleF(896, ty - 4, 118, 26), StringAlignment.Near, StringAlignment.Center, false);
                DrawChevron(g, 1016, ty + 9, expanded, Color.FromArgb(190, TextColor));
            }

            // Version
            if (showVersion)
            {
                using (SolidBrush b = new SolidBrush(Color.FromArgb(130, TextColor)))
                    DrawText(g, "版本号 " + version, fTiny, b, new RectangleF(830, 660, 186, 20), StringAlignment.Far, StringAlignment.Center);
            }

            // Toast
            if (toast.Length > 0)
            {
                using (SolidBrush b = new SolidBrush(Color.FromArgb(238, 120, 106)))
                    DrawText(g, toast, fSmall, b, new RectangleF(64, 650, 520, 20), StringAlignment.Near, StringAlignment.Center);
            }

            if (expanded) DrawExpanded(g);
        }

        private void DrawExpanded(Graphics g)
        {
            float top = 690;
            using (Pen line = new Pen(Color.FromArgb(26, 255, 255, 255), 1)) g.DrawLine(line, 0, top, W, top);
            using (SolidBrush b = new SolidBrush(Muted)) DrawText(g, "附加任务", fSmall, b, new RectangleF(64, 708, 160, 24), StringAlignment.Near, StringAlignment.Center);
            DrawCheckRow(g, 64, 748, extraState[0], extraLabels[0], fBody);
            DrawCheckRow(g, 316, 748, extraState[1], extraLabels[1], fBody);
            using (SolidBrush b = new SolidBrush(Color.FromArgb(110, TextColor)))
                DrawText(g, "以上选项会写入当前用户的系统设置，可在卸载时自动清理。", fTiny, b, new RectangleF(64, 778, 700, 18), StringAlignment.Near, StringAlignment.Center);
        }

        private void DrawInstalling(Graphics g)
        {
            float h = ClientSize.Height / dpi;
            using (SolidBrush b = new SolidBrush(Color.FromArgb(70, 0, 0, 0))) g.FillRectangle(b, 0, 0, W, h);
            using (LinearGradientBrush b = new LinearGradientBrush(new RectangleF(0, h - 220, W, 220), Color.FromArgb(0, 0, 0, 0), Color.FromArgb(225, 0, 0, 0), LinearGradientMode.Vertical))
                g.FillRectangle(b, 0, h - 220, W, 220);
            using (SolidBrush b = new SolidBrush(Color.FromArgb(225, 255, 255, 255)))
                DrawText(g, cfg.S("installingText", "正在安装"), fInstallLabel, b, new RectangleF(56, h - 84, 150, 34), StringAlignment.Near, StringAlignment.Center);
            using (SolidBrush b = new SolidBrush(Accent))
                DrawText(g, progress + "%", fPercent, b, new RectangleF(190, h - 90, 110, 42), StringAlignment.Near, StringAlignment.Center);
            RectangleF track = new RectangleF(310, h - 69, 660, 8);
            using (SolidBrush b = new SolidBrush(Color.FromArgb(46, 255, 255, 255))) FillRound(g, b, track, 4);
            if (progress > 0)
                using (LinearGradientBrush b = new LinearGradientBrush(track, Blend(Accent, Color.White, 0.1f), Accent, LinearGradientMode.Horizontal))
                    FillRound(g, b, new RectangleF(track.X, track.Y, Math.Max(4, track.Width * progress / 100f), track.Height), 4);
            using (SolidBrush b = new SolidBrush(Color.FromArgb(160, 255, 255, 255)))
                DrawText(g, stageText, fSmall, b, new RectangleF(56, h - 48, 860, 22), StringAlignment.Near, StringAlignment.Center);
            using (SolidBrush b = new SolidBrush(hoverCancel ? Color.White : Color.FromArgb(170, 255, 255, 255)))
                DrawText(g, "取消安装", fSmall, b, new RectangleF(958, h - 82, 80, 28), StringAlignment.Far, StringAlignment.Center);
        }

        private void DrawFinish(Graphics g)
        {
            float h = ClientSize.Height / dpi;
            using (SolidBrush b = new SolidBrush(Color.FromArgb(165, 3, 4, 6))) g.FillRectangle(b, 0, 0, W, h);
            float cx = W / 2f;
            RectangleF circle = new RectangleF(cx - 38, 148, 76, 76);
            using (SolidBrush b = new SolidBrush(Accent)) g.FillEllipse(b, circle);
            using (Pen pen = new Pen(Color.FromArgb(32, 25, 14), 4.2f))
            {
                pen.StartCap = pen.EndCap = LineCap.Round;
                g.DrawLine(pen, cx - 16, 186, cx - 4, 198);
                g.DrawLine(pen, cx - 4, 198, cx + 19, 172);
            }
            using (SolidBrush b = new SolidBrush(TextColor))
                DrawText(g, cfg.S("finishTitle", "安装完成"), fBig, b, new RectangleF(0, 250, W, 60), StringAlignment.Center, StringAlignment.Center);
            using (SolidBrush b = new SolidBrush(Color.FromArgb(205, TextColor)))
                DrawText(g, cfg.S("finishDesc", "感谢使用，祝你使用愉快。"), fFinish, b, new RectangleF(cx - 340, 318, 680, 50), StringAlignment.Center, StringAlignment.Near);
            RectangleF primary = new RectangleF(cx - 240, 400, 220, 56);
            RectangleF secondary = new RectangleF(cx + 20, 400, 220, 56);
            Color accent = hoverFinishPrimary ? Blend(Accent, Color.White, 0.15f) : Accent;
            using (LinearGradientBrush b = new LinearGradientBrush(primary, Blend(accent, Color.White, 0.08f), Blend(accent, Color.Black, 0.10f), LinearGradientMode.Vertical))
                FillRound(g, b, primary, buttonRadius);
            using (SolidBrush b = new SolidBrush(Color.FromArgb(32, 25, 14)))
                DrawText(g, cfg.S("finishPrimary", "立即启动"), fButton, b, primary, StringAlignment.Center, StringAlignment.Center);
            using (SolidBrush b = new SolidBrush(Color.FromArgb(hoverFinishSecondary ? 42 : 20, 255, 255, 255))) FillRound(g, b, secondary, buttonRadius);
            using (Pen p = new Pen(Color.FromArgb(80, 255, 255, 255), 1)) DrawRound(g, p, secondary, buttonRadius);
            using (SolidBrush b = new SolidBrush(Color.FromArgb(225, TextColor)))
                DrawText(g, cfg.S("finishSecondary", "打开安装目录"), fBody, b, secondary, StringAlignment.Center, StringAlignment.Center);
            using (SolidBrush b = new SolidBrush(Color.FromArgb(140, TextColor)))
                DrawText(g, "版本 " + version + (publisher.Length > 0 ? "  ·  " + publisher : ""), fTiny, b, new RectangleF(0, 500, W, 24), StringAlignment.Center, StringAlignment.Center);
        }

        private void DrawCheckRow(Graphics g, float x, float y, bool on, string label, Font font)
        {
            float top = y;
            RectangleF box = new RectangleF(x, top, 18, 18);
            if (on)
            {
                using (SolidBrush b = new SolidBrush(Accent)) g.FillEllipse(b, box);
                using (Pen p = new Pen(Color.FromArgb(30, 24, 14), 2.1f))
                {
                    p.StartCap = p.EndCap = LineCap.Round;
                    g.DrawLine(p, x + 4.6f, top + 9.2f, x + 7.8f, top + 12.4f);
                    g.DrawLine(p, x + 7.8f, top + 12.4f, x + 13.4f, top + 5.4f);
                }
            }
            else
            {
                using (Pen p = new Pen(Color.FromArgb(110, 255, 255, 255), 1.3f)) g.DrawEllipse(p, box);
            }
            if (label.Length > 0)
            {
                using (SolidBrush b = new SolidBrush(Color.FromArgb(228, TextColor)))
                    DrawText(g, label, font, b, new RectangleF(x + 28, top - 7, 360, 32), StringAlignment.Near, StringAlignment.Center);
            }
        }

        private void DrawFolder(Graphics g, float x, float y, Color color)
        {
            using (SolidBrush b = new SolidBrush(color))
            {
                g.FillRectangle(b, x, y + 3, 17, 12);
                g.FillRectangle(b, x + 1, y + 1, 7, 4);
            }
            using (Pen p = new Pen(color, 1.4f)) g.DrawRectangle(p, x, y + 3, 17, 12);
        }

        private void DrawChevron(Graphics g, float x, float y, bool up, Color color)
        {
            using (Pen p = new Pen(color, 1.5f))
            {
                p.StartCap = p.EndCap = LineCap.Round;
                if (up) { g.DrawLine(p, x - 5, y + 2, x, y - 3); g.DrawLine(p, x, y - 3, x + 5, y + 2); }
                else { g.DrawLine(p, x - 5, y - 3, x, y + 2); g.DrawLine(p, x, y + 2, x + 5, y - 3); }
            }
        }

        private void DrawText(Graphics g, string text, Font font, Brush brush, RectangleF rect, StringAlignment hAlign, StringAlignment vAlign)
        {
            DrawText(g, text, font, brush, rect, hAlign, vAlign, false);
        }

        private void DrawText(Graphics g, string text, Font font, Brush brush, RectangleF rect, StringAlignment hAlign, StringAlignment vAlign, bool ellipse)
        {
            using (StringFormat f = new StringFormat())
            {
                f.Alignment = hAlign;
                f.LineAlignment = vAlign;
                f.Trimming = ellipse ? StringTrimming.EllipsisPath : StringTrimming.EllipsisCharacter;
                f.FormatFlags = StringFormatFlags.NoWrap;
                g.DrawString(text ?? "", font, brush, rect, f);
            }
        }

        private void DrawSpaced(Graphics g, string text, Font font, Brush brush, float x, float y, float w, float h, float spacing)
        {
            float cx = x;
            foreach (char ch in text)
            {
                string s = ch.ToString();
                SizeF sz = g.MeasureString(s, font);
                g.DrawString(s, font, brush, new PointF(cx, y));
                cx += sz.Width - 1 + spacing;
                if (cx > x + w) break;
            }
        }

        private static string FormatMb(long mb)
        {
            if (mb >= 1024) return Math.Round(mb / 1024.0, 1) + " GB";
            return mb + " MB";
        }

        private static long GetFreeMb(string dir)
        {
            try
            {
                string root = Path.GetPathRoot(Path.GetFullPath(dir));
                if (string.IsNullOrEmpty(root)) return 0;
                DriveInfo d = new DriveInfo(root);
                return (long)(d.AvailableFreeSpace / (1024.0 * 1024.0));
            }
            catch { return 0; }
        }

        // ---------- interaction ----------

        private PointF P(MouseEventArgs e) { return new PointF(e.X / dpi, e.Y / dpi); }

        private static bool In(RectangleF r, PointF p)
        {
            return p.X >= r.X && p.X <= r.Right && p.Y >= r.Y && p.Y <= r.Bottom;
        }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            base.OnMouseMove(e);
            mouse = P(e);
            PointF p = mouse;
            bool hi = page == 0 && In(new RectangleF(280, 402, 520, 60), p);
            bool fo = page == 0 && cfg.B("showPath", true) && In(new RectangleF(936, 493, 42, 40), p);
            bool cl = In(new RectangleF(1030, 18, 40, 40), p);
            bool mi = In(new RectangleF(986, 18, 40, 40), p);
            bool cu = page == 0 && customPanel && In(new RectangleF(880, licenseEnabled ? 604 : 570, 160, 38), p);
            bool ca = page == 1 && In(new RectangleF(930, ClientSize.Height / dpi - 100, 110, 44), p);
            bool fp = page == 2 && In(new RectangleF(W / 2f - 240, 400, 220, 56), p);
            bool fs = page == 2 && In(new RectangleF(W / 2f + 20, 400, 220, 56), p);
            if (hi != hoverInstall || fo != hoverFolder || cl != hoverClose || mi != hoverMin || cu != hoverCustom || ca != hoverCancel || fp != hoverFinishPrimary || fs != hoverFinishSecondary)
            {
                hoverInstall = hi; hoverFolder = fo; hoverClose = cl; hoverMin = mi; hoverCustom = cu; hoverCancel = ca; hoverFinishPrimary = fp; hoverFinishSecondary = fs;
                Cursor = (hi || fo || cl || mi || cu || ca || fp || fs) ? Cursors.Hand : Cursors.Default;
                Invalidate();
            }
        }

        protected override void OnMouseLeave(EventArgs e)
        {
            base.OnMouseLeave(e);
            hoverInstall = hoverFolder = hoverClose = hoverMin = hoverCustom = hoverCancel = hoverFinishPrimary = hoverFinishSecondary = false;
            Cursor = Cursors.Default;
            Invalidate();
        }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            PointF p = P(e);

            if (In(new RectangleF(1030, 18, 40, 40), p)) { Close(); return; }
            if (In(new RectangleF(986, 18, 40, 40), p)) { WindowState = FormWindowState.Minimized; return; }

            if (page == 1)
            {
                if (In(new RectangleF(930, ClientSize.Height / dpi - 100, 110, 44), p)) CancelInstall();
                return;
            }
            if (page == 2)
            {
                if (In(new RectangleF(W / 2f - 240, 400, 220, 56), p)) LaunchApp();
                else if (In(new RectangleF(W / 2f + 20, 400, 220, 56), p)) OpenDir();
                return;
            }

            if (In(new RectangleF(1030, 18, 40, 40), p)) return;
            if (p.Y < 70 && !In(new RectangleF(280, 402, 520, 60), p))
            {
                ReleaseCapture();
                SendMessage(Handle, 0xA1, 0x2, 0);
                return;
            }

            if (In(new RectangleF(280, 402, 520, 60), p)) { StartInstall(); return; }
            if (cfg.B("showPath", true) && In(new RectangleF(936, 493, 42, 40), p)) { Browse(); return; }
            if (cfg.B("showPath", true) && In(new RectangleF(166, 493, 810, 40), p)) { Browse(); return; }
            if (In(new RectangleF(64, 562, 230, 36), p)) { optState[0] = !optState[0]; Invalidate(); return; }
            if (In(new RectangleF(316, 562, 230, 36), p)) { optState[1] = !optState[1]; Invalidate(); return; }
            if (licenseEnabled && In(new RectangleF(64, 604, 18, 36), p)) { licenseAccepted = !licenseAccepted; Invalidate(); return; }
            if (licenseEnabled && In(new RectangleF(88, 604, 420, 36), p))
            {
                if (In(new RectangleF(184, 604, 340, 36), p)) { ShowLicense(); }
                else { licenseAccepted = !licenseAccepted; Invalidate(); }
                return;
            }
            float toggleY = licenseEnabled ? 604 : 570;
            if (customPanel && In(new RectangleF(880, toggleY, 160, 38), p)) { ToggleExpanded(); return; }
            if (expanded)
            {
                if (In(new RectangleF(64, 738, 230, 36), p)) { extraState[0] = !extraState[0]; Invalidate(); return; }
                if (In(new RectangleF(316, 738, 230, 36), p)) { extraState[1] = !extraState[1]; Invalidate(); return; }
            }
        }

        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Escape && page == 1) CancelInstall();
            base.OnKeyDown(e);
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            if (installing && e.CloseReason == CloseReason.UserClosing)
            {
                if (MessageBox.Show("安装正在进行，确定要退出吗？", "安装程序", MessageBoxButtons.YesNo, MessageBoxIcon.Warning) != DialogResult.Yes)
                {
                    e.Cancel = true;
                    return;
                }
                cancelRequested = true;
            }
            base.OnFormClosing(e);
        }

        private void ToggleExpanded()
        {
            expanded = !expanded;
            int newH = expanded ? H_EXPANDED : H;
            ClientSize = new Size(S(W), S(newH));
            Rectangle wa = Screen.FromControl(this).WorkingArea;
            Left = wa.Left + (wa.Width - Width) / 2;
            Top = wa.Top + (wa.Height - Height) / 2;
            UpdateRegion();
            Invalidate();
        }

        private void ShowToast(string text)
        {
            toast = text;
            toastUntil = Environment.TickCount + 2600;
            toastTimer.Start();
            Invalidate();
        }

        private void Browse()
        {
            using (FolderBrowserDialog dlg = new FolderBrowserDialog())
            {
                dlg.Description = "选择 " + product + " 的安装位置";
                dlg.SelectedPath = installDir;
                dlg.ShowNewFolderButton = true;
                if (dlg.ShowDialog(this) == DialogResult.OK)
                {
                    installDir = dlg.SelectedPath;
                    Invalidate();
                }
            }
        }

        private void ShowLicense()
        {
            using (LicenseForm form = new LicenseForm(product, cfg.S("licenseTitle", "用户协议与隐私政策"), cfg.S("licenseText", ""), Accent))
            {
                if (form.ShowDialog(this) == DialogResult.OK)
                {
                    licenseAccepted = true;
                    Invalidate();
                }
            }
        }

        private void StartInstall()
        {
            if (!cfg.B("showPath", true)) { }
            if (licenseEnabled && !licenseAccepted)
            {
                ShowToast("请先阅读并同意用户协议与隐私政策");
                return;
            }
            if (cfg.B("showPath", true))
            {
                long required = Math.Max(1, cfg.I("requiredMB", 100));
                long free = GetFreeMb(installDir);
                if (free > 0 && free < required)
                {
                    ShowToast("目标磁盘空间不足，请更换安装位置");
                    return;
                }
            }
            installing = true;
            cancelRequested = false;
            progress = 0;
            stageText = "正在准备安装…";
            page = 1;
            Invalidate();
            Thread t = new Thread(InstallWorker);
            t.IsBackground = true;
            t.Start();
        }

        private void CancelInstall()
        {
            if (!installing) return;
            if (MessageBox.Show("确定要取消安装吗？已写入的文件将被保留。", "取消安装", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes)
            {
                cancelRequested = true;
                stageText = "正在取消…";
                Invalidate();
            }
        }

        private void SetProgress(int value, string stage)
        {
            if (InvokeRequired)
            {
                try { BeginInvoke(new Action<int, string>(SetProgress), value, stage); } catch { }
                return;
            }
            progress = Math.Max(0, Math.Min(100, value));
            if (!string.IsNullOrEmpty(stage)) stageText = stage;
            Invalidate();
        }

        private void InstallWorker()
        {
            try
            {
                InstallCore(installDir, delegate (int p, string s) { SetProgress(p, s); }, delegate { return cancelRequested; });
                SetProgress(100, "安装完成");
                Thread.Sleep(320);
                if (InvokeRequired) BeginInvoke(new Action(delegate { page = 2; installing = false; Invalidate(); }));
                else { page = 2; installing = false; Invalidate(); }
            }
            catch (OperationCanceledException)
            {
                if (InvokeRequired) BeginInvoke(new Action(delegate { page = 0; installing = false; progress = 0; stageText = ""; Invalidate(); }));
            }
            catch (Exception ex)
            {
                if (InvokeRequired) BeginInvoke(new Action(delegate
                {
                    installing = false; page = 0; progress = 0;
                    MessageBox.Show(this, "安装失败：" + ex.Message, "安装程序", MessageBoxButtons.OK, MessageBoxIcon.Error);
                    Invalidate();
                }));
            }
        }

        public static void InstallSilent(Config cfg, string overrideDir)
        {
            string dir = overrideDir ?? cfg.S("installDir", Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "App"));
            dir = Environment.ExpandEnvironmentVariables(dir);
            InstallCoreStatic(cfg, dir, null, null);
        }

        private static void InstallCoreStatic(Config cfg, string dir, Action<int, string> report, Func<bool> cancelled)
        {
            InstallCoreImpl(cfg, dir, report, cancelled, null);
        }

        private void InstallCore(string dir, Action<int, string> report, Func<bool> cancelled)
        {
            InstallCoreImpl(cfg, dir, report, cancelled, this);
        }

        private static Stream OpenPayload(Config cfg)
        {
            if (cfg.B("payloadExternal", false))
            {
                string baseDir = AppDomain.CurrentDomain.BaseDirectory;
                string baseName = Path.GetFileNameWithoutExtension(Application.ExecutablePath);
                int expected = cfg.I("payloadParts", 0);
                List<string> paths = new List<string>();
                if (expected > 0)
                {
                    for (int i = 1; i <= expected; i++)
                    {
                        string p = Path.Combine(baseDir, baseName + ".payload." + i.ToString("000"));
                        if (!File.Exists(p)) { paths.Clear(); break; }
                        paths.Add(p);
                    }
                }
                if (paths.Count == 0)
                {
                    string[] found = Directory.GetFiles(baseDir, baseName + ".payload.*");
                    Array.Sort(found, StringComparer.OrdinalIgnoreCase);
                    paths.AddRange(found);
                }
                if (paths.Count == 0)
                {
                    string[] any = Directory.GetFiles(baseDir, "*.payload.*");
                    Array.Sort(any, StringComparer.OrdinalIgnoreCase);
                    paths.AddRange(any);
                }
                if (paths.Count == 0) throw new Exception("未找到外置载荷分卷，请确认 setup.exe 与 .payload.001 等文件在同一目录。");
                return new ConcatStream(paths.ToArray());
            }
            Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip");
            if (s == null) throw new Exception("安装包内置载荷缺失。");
            return s;
        }

        private static void InstallCoreImpl(Config cfg, string dir, Action<int, string> report, Func<bool> cancelled, InstallerForm owner)
        {
            string productName = cfg.S("product", "应用程序");
            string exe = cfg.S("exeName", "app.exe");
            Action<int, string> r = report ?? delegate { };
            Func<bool> c = cancelled ?? delegate { return false; };

            r(2, "正在创建安装目录…");
            Directory.CreateDirectory(dir);
            if (c()) throw new OperationCanceledException();

            long total = 0;
            long done = 0;
            int lastPct = -1;
            using (Stream ps = OpenPayload(cfg))
            using (ZipArchive zip = new ZipArchive(ps, ZipArchiveMode.Read))
            {
                foreach (ZipArchiveEntry e in zip.Entries) if (e.Name.Length > 0) total += e.Length;
                foreach (ZipArchiveEntry entry in zip.Entries)
                {
                    if (c()) throw new OperationCanceledException();
                    string target = Path.Combine(dir, entry.FullName.Replace('/', Path.DirectorySeparatorChar));
                    if (entry.Name.Length == 0)
                    {
                        Directory.CreateDirectory(target);
                        continue;
                    }
                    Directory.CreateDirectory(Path.GetDirectoryName(target));
                    using (Stream input = entry.Open())
                    using (FileStream output = new FileStream(target, FileMode.Create, FileAccess.Write, FileShare.None))
                    {
                        byte[] buffer = new byte[65536];
                        int read;
                        while ((read = input.Read(buffer, 0, buffer.Length)) > 0)
                        {
                            if (c()) throw new OperationCanceledException();
                            output.Write(buffer, 0, read);
                            done += read;
                            int pct = 3 + (int)(total > 0 ? done * 84 / total : 0);
                            if (pct != lastPct)
                            {
                                lastPct = pct;
                                r(pct, "正在解压文件…");
                            }
                        }
                    }
                }
            }

            r(88, "正在写入卸载程序…");
            using (Stream us = Assembly.GetExecutingAssembly().GetManifestResourceStream("uninstall.exe"))
            using (FileStream fs = new FileStream(Path.Combine(dir, "uninstall.exe"), FileMode.Create, FileAccess.Write))
            {
                us.CopyTo(fs);
            }

            if (cfg.B("updateEnabled", false))
            {
                r(89, "正在写入更新组件…");
                using (Stream up = Assembly.GetExecutingAssembly().GetManifestResourceStream("updater.exe"))
                using (FileStream fs = new FileStream(Path.Combine(dir, "updater.exe"), FileMode.Create, FileAccess.Write))
                {
                    up.CopyTo(fs);
                }
                Dictionary<string, object> info = new Dictionary<string, object>();
                info["product"] = productName;
                info["slug"] = cfg.S("slug", "App");
                info["version"] = cfg.S("version", "1.0.0");
                info["feedUrl"] = cfg.S("updateFeedUrl", "");
                info["channel"] = cfg.S("updateChannel", "stable");
                info["mandatory"] = cfg.B("updateMandatory", false);
                info["appExe"] = exe;
                info["installDir"] = dir;
                info["scope"] = cfg.S("scope", "user");
                string json = new JavaScriptSerializer().Serialize(info);
                File.WriteAllText(Path.Combine(dir, "update.json"), json, new System.Text.UTF8Encoding(false));
            }

            r(91, "正在创建快捷方式…");
            string targetExe = Path.Combine(dir, exe);
            List<string> shortcuts = new List<string>();
            if (cfg.B("optDesktop", true)) shortcuts.Add(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), productName + ".lnk"));
            if (cfg.B("optQuick", false)) shortcuts.Add(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Microsoft", "Internet Explorer", "Quick Launch", productName + ".lnk"));
            if (cfg.B("optStart", true)) shortcuts.Add(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), productName + ".lnk"));
            foreach (string lnk in shortcuts)
            {
                try { CreateShortcut(lnk, targetExe, dir, productName); } catch { }
            }
            if (cfg.B("updateEnabled", false) && cfg.B("optStart", true))
            {
                try
                {
                    CreateShortcut(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), productName + " 检查更新.lnk"),
                        Path.Combine(dir, "updater.exe"), dir, productName + " 检查更新");
                }
                catch { }
            }

            r(95, "正在注册系统信息…");
            bool allUsers = cfg.S("scope", "user") == "all";
            RegistryKey root = allUsers ? Registry.LocalMachine : Registry.CurrentUser;
            try
            {
                using (RegistryKey key = root.CreateSubKey(@"Software\Microsoft\Windows\CurrentVersion\Uninstall\" + cfg.S("slug", "App") + "_" + cfg.S("version", "1.0.0")))
                {
                    key.SetValue("DisplayName", productName);
                    key.SetValue("DisplayVersion", cfg.S("version", "1.0.0"));
                    key.SetValue("Publisher", cfg.S("publisher", ""));
                    key.SetValue("InstallLocation", dir);
                    key.SetValue("DisplayIcon", targetExe + ",0");
                    key.SetValue("UninstallString", "\"" + Path.Combine(dir, "uninstall.exe") + "\"");
                    key.SetValue("QuietUninstallString", "\"" + Path.Combine(dir, "uninstall.exe") + "\" /S");
                    key.SetValue("NoModify", 1, RegistryValueKind.DWord);
                    key.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                    try { key.SetValue("EstimatedSize", (int)Math.Max(1, cfg.I("requiredMB", 100) * 1024), RegistryValueKind.DWord); } catch { }
                }
                using (RegistryKey run = Registry.CurrentUser.CreateSubKey(@"Software\Microsoft\Windows\CurrentVersion\Run"))
                {
                    if (cfg.B("optAuto", false)) run.SetValue(productName, "\"" + targetExe + "\"");
                    else run.DeleteValue(productName, false);
                }
            }
            catch { }

            r(99, "正在完成…");
        }

        private static void CreateShortcut(string lnkPath, string target, string workDir, string description)
        {
            Directory.CreateDirectory(Path.GetDirectoryName(lnkPath));
            Type t = Type.GetTypeFromProgID("WScript.Shell");
            if (t == null) throw new InvalidOperationException("WScript.Shell 不可用");
            dynamic shell = Activator.CreateInstance(t);
            dynamic shortcut = shell.CreateShortcut(lnkPath);
            shortcut.TargetPath = target;
            shortcut.WorkingDirectory = workDir;
            shortcut.IconLocation = target + ",0";
            shortcut.Description = description;
            shortcut.Save();
        }

        private void LaunchApp()
        {
            try
            {
                string exe = Path.Combine(installDir, exeName);
                if (File.Exists(exe)) System.Diagnostics.Process.Start(exe);
                else OpenDir();
            }
            catch { OpenDir(); }
            Close();
        }

        private void OpenDir()
        {
            try { System.Diagnostics.Process.Start("explorer.exe", "\"" + installDir + "\""); } catch { }
        }

        [DllImport("user32.dll")]
        private static extern bool ReleaseCapture();

        [DllImport("user32.dll", CharSet = CharSet.Auto)]
        private static extern IntPtr SendMessage(IntPtr hWnd, int msg, int wParam, int lParam);
    }

    internal sealed class LicenseForm : Form
    {
        private readonly Color accent;

        public LicenseForm(string product, string title, string text, Color accent)
        {
            this.accent = accent;
            Text = title;
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.CenterParent;
            BackColor = Color.FromArgb(17, 18, 22);
            ClientSize = new Size(780, 600);
            AutoScaleMode = AutoScaleMode.Dpi;
            DoubleBuffered = true;

            Label head = new Label();
            head.Text = title;
            head.ForeColor = Color.FromArgb(240, 237, 230);
            head.Font = new Font("Microsoft YaHei UI", 16, FontStyle.Bold);
            head.SetBounds(34, 28, 660, 34);
            head.BackColor = Color.Transparent;
            Controls.Add(head);

            Label sub = new Label();
            sub.Text = product + " · 请阅读以下条款";
            sub.ForeColor = Color.FromArgb(148, 152, 162);
            sub.Font = new Font("Microsoft YaHei UI", 9.5f);
            sub.SetBounds(34, 63, 600, 24);
            sub.BackColor = Color.Transparent;
            Controls.Add(sub);

            Panel body = new Panel();
            body.BackColor = Color.FromArgb(13, 14, 18);
            body.SetBounds(32, 100, 716, 410);
            body.Padding = new Padding(18);
            Controls.Add(body);

            RichTextBox box = new RichTextBox();
            box.Text = text;
            box.ReadOnly = true;
            box.BorderStyle = BorderStyle.None;
            box.BackColor = Color.FromArgb(13, 14, 18);
            box.ForeColor = Color.FromArgb(198, 202, 212);
            box.Font = new Font("Microsoft YaHei UI", 10.5f);
            box.ScrollBars = RichTextBoxScrollBars.Vertical;
            box.Dock = DockStyle.Fill;
            body.Controls.Add(box);

            Button reject = new Button();
            reject.Text = "拒绝";
            reject.Font = new Font("Microsoft YaHei UI", 10.5f);
            reject.BackColor = Color.FromArgb(32, 34, 41);
            reject.ForeColor = Color.FromArgb(220, 223, 230);
            reject.FlatStyle = FlatStyle.Flat;
            reject.FlatAppearance.BorderSize = 0;
            reject.SetBounds(468, 532, 120, 42);
            reject.Click += delegate { DialogResult = DialogResult.Cancel; Close(); };
            Controls.Add(reject);

            Button accept = new Button();
            accept.Text = "同意并继续";
            accept.Font = new Font("Microsoft YaHei UI", 10.5f, FontStyle.Bold);
            accept.BackColor = accent;
            accept.ForeColor = Color.FromArgb(32, 25, 14);
            accept.FlatStyle = FlatStyle.Flat;
            accept.FlatAppearance.BorderSize = 0;
            accept.SetBounds(604, 532, 144, 42);
            accept.Click += delegate { DialogResult = DialogResult.OK; Close(); };
            Controls.Add(accept);

            Button close = new Button();
            close.Text = "✕";
            close.Font = new Font("Microsoft YaHei UI", 10);
            close.BackColor = Color.FromArgb(17, 18, 22);
            close.ForeColor = Color.FromArgb(190, 194, 204);
            close.FlatStyle = FlatStyle.Flat;
            close.FlatAppearance.BorderSize = 0;
            close.SetBounds(724, 20, 36, 36);
            close.Click += delegate { DialogResult = DialogResult.Cancel; Close(); };
            Controls.Add(close);

            Paint += delegate (object s, PaintEventArgs e)
            {
                using (Pen p = new Pen(Color.FromArgb(40, 255, 255, 255), 1)) e.Graphics.DrawRectangle(p, 0, 0, Width - 1, Height - 1);
                using (SolidBrush b = new SolidBrush(Color.FromArgb(accent.R, accent.G, accent.B))) e.Graphics.FillRectangle(b, 34, 96, 40, 2);
            };
            MouseDown += delegate (object s, MouseEventArgs e)
            {
                if (e.Y < 92) { ReleaseCapture(); SendMessage(Handle, 0xA1, 0x2, 0); }
            };
            KeyPreview = true;
            KeyDown += delegate (object s, KeyEventArgs e) { if (e.KeyCode == Keys.Escape) { DialogResult = DialogResult.Cancel; Close(); } };
        }

        [DllImport("user32.dll")]
        private static extern bool ReleaseCapture();

        [DllImport("user32.dll", CharSet = CharSet.Auto)]
        private static extern IntPtr SendMessage(IntPtr hWnd, int msg, int wParam, int lParam);
    }
}
