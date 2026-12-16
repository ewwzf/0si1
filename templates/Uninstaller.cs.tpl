using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.IO;
using System.Reflection;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Win32;

namespace InstallerStudioUninstaller
{
    internal static class Program
    {
        [STAThread]
        private static void Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Config cfg = Config.Load();
            bool silent = false;
            bool cleanup = false;
            string cleanupDir = null;
            foreach (string a in args)
            {
                if (string.Equals(a, "/S", StringComparison.OrdinalIgnoreCase)) silent = true;
                if (string.Equals(a, "/CLEANUP", StringComparison.OrdinalIgnoreCase)) cleanup = true;
                if (cleanupDir == null && a.Length > 2 && a[0] == '"' && a[a.Length - 1] == '"') cleanupDir = a.Trim('"');
                else if (cleanupDir == null && Directory.Exists(a)) cleanupDir = a;
            }

            if (cleanup)
            {
                string target = cleanupDir ?? AppDomain.CurrentDomain.BaseDirectory;
                try { Environment.CurrentDirectory = Path.GetTempPath(); } catch { }
                try { UninstallCore(cfg, target, null); } catch { }
                for (int i = 0; i < 6 && Directory.Exists(target); i++)
                {
                    try { Directory.Delete(target, true); } catch { }
                    Thread.Sleep(180);
                }
                SelfDelete();
                return;
            }

            if (silent)
            {
                try
                {
                    string temp = Path.Combine(Path.GetTempPath(), "uninstall_" + cfg.S("slug", "app") + ".exe");
                    File.Copy(Application.ExecutablePath, temp, true);
                    Process.Start(temp, "/CLEANUP \"" + AppDomain.CurrentDomain.BaseDirectory + "\"");
                    Environment.Exit(0);
                }
                catch { Environment.Exit(1); }
            }

            Application.Run(new UninstallForm(cfg));
        }

        internal static void SelfDelete()
        {
            try
            {
                Process.Start(new ProcessStartInfo
                {
                    FileName = "cmd.exe",
                    Arguments = "/c ping -n 3 127.0.0.1 >nul & del /f /q \"" + Application.ExecutablePath + "\"",
                    WindowStyle = ProcessWindowStyle.Hidden,
                    CreateNoWindow = true
                });
            }
            catch { }
        }

        internal static void UninstallCore(Config cfg, string dir, Action<int> report)
        {
            string product = cfg.S("product", "应用程序");
            Action<int> r = report ?? delegate { };
            r(8);
            try
            {
                if (cfg.B("optDesktop", true)) SafeDelete(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), product + ".lnk"));
                if (cfg.B("optQuick", false)) SafeDelete(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Microsoft", "Internet Explorer", "Quick Launch", product + ".lnk"));
                if (cfg.B("optStart", true)) SafeDelete(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), product + ".lnk"));
                if (cfg.B("updateEnabled", false)) SafeDelete(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), product + " 检查更新.lnk"));
            }
            catch { }
            r(32);

            try
            {
                using (RegistryKey run = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Run", true))
                {
                    if (run != null) run.DeleteValue(product, false);
                }
            }
            catch { }

            r(48);
            string key = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\" + cfg.S("slug", "app") + "_" + cfg.S("version", "1.0.0");
            try
            {
                RegistryKey root = cfg.S("scope", "user") == "all" ? Registry.LocalMachine : Registry.CurrentUser;
                root.DeleteSubKeyTree(key, false);
            }
            catch { }

            r(62);
            try
            {
                if (Directory.Exists(dir))
                {
                    foreach (string file in Directory.GetFiles(dir, "*", SearchOption.AllDirectories))
                    {
                        try { File.SetAttributes(file, FileAttributes.Normal); File.Delete(file); } catch { }
                    }
                    r(82);
                    foreach (string sub in Directory.GetDirectories(dir, "*", SearchOption.AllDirectories))
                    {
                        try { Directory.Delete(sub, true); } catch { }
                    }
                    try { Directory.Delete(dir, true); } catch { }
                }
            }
            catch { }
            r(100);
        }

        private static void SafeDelete(string path)
        {
            try { if (File.Exists(path)) File.Delete(path); } catch { }
        }
    }

    internal sealed class Config
    {
        private Dictionary<string, object> d;

        public static Config Load()
        {
            Config c = new Config();
            using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream("installer.json"))
            using (StreamReader r = new StreamReader(s, System.Text.Encoding.UTF8))
            {
                c.d = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(r.ReadToEnd());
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
    }

    internal sealed class UninstallForm : Form
    {
        private readonly Config cfg;
        private readonly string product;
        private readonly string accentHex;
        private readonly float dpi;
        private readonly Font fTitle, fBody, fSmall, fButton;
        private int progress;
        private bool working;
        private string status = "准备卸载";
        private bool hoverClose, hoverCancel, hoverGo;
        private readonly string dir;

        public UninstallForm(Config cfg)
        {
            this.cfg = cfg;
            product = cfg.S("product", "应用程序");
            accentHex = cfg.S("accent", "#D9B878");
            dir = AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\');
            dpi = CreateGraphics().DpiX / 96f;
            FontFamily fam;
            try { fam = new FontFamily(cfg.S("font", "Microsoft YaHei UI")); } catch { fam = new FontFamily("Microsoft YaHei UI"); }
            fTitle = new Font(fam, 24, FontStyle.Bold, GraphicsUnit.Pixel);
            fBody = new Font(fam, 13.5f, FontStyle.Regular, GraphicsUnit.Pixel);
            fSmall = new Font(fam, 11.5f, FontStyle.Regular, GraphicsUnit.Pixel);
            fButton = new Font(fam, 15, FontStyle.Bold, GraphicsUnit.Pixel);

            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.FromArgb(15, 16, 20);
            DoubleBuffered = true;
            ClientSize = new Size(S(600), S(380));
            Text = product + " 卸载程序";
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
            using (GraphicsPath p = Round(new RectangleF(0, 0, ClientSize.Width, ClientSize.Height), S(10))) Region = new Region(p);
        }

        private int S(float v) { return (int)Math.Round(v * dpi); }
        private Color Accent { get { return ParseColor(accentHex); } }

        private static Color ParseColor(string hex)
        {
            try
            {
                hex = hex.TrimStart('#');
                return Color.FromArgb(255, Convert.ToInt32(hex.Substring(0, 2), 16), Convert.ToInt32(hex.Substring(2, 2), 16), Convert.ToInt32(hex.Substring(4, 2), 16));
            }
            catch { return Color.FromArgb(217, 184, 120); }
        }

        private static GraphicsPath Round(RectangleF r, float radius)
        {
            GraphicsPath p = new GraphicsPath();
            float d = radius * 2;
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
            g.ScaleTransform(dpi, dpi);

            using (LinearGradientBrush bg = new LinearGradientBrush(new RectangleF(0, 0, 600, 380), Color.FromArgb(22, 24, 30), Color.FromArgb(12, 13, 17), LinearGradientMode.Vertical))
                g.FillRectangle(bg, 0, 0, 600, 380);
            using (SolidBrush b = new SolidBrush(Color.FromArgb(26, Accent))) g.FillEllipse(b, -120, -180, 420, 420);

            using (SolidBrush b = new SolidBrush(Color.FromArgb(242, 239, 232)))
                g.DrawString("卸载 " + product, fTitle, b, new RectangleF(40, 38, 440, 42));
            using (SolidBrush b = new SolidBrush(Color.FromArgb(150, 154, 164)))
                g.DrawString("此操作将移除程序文件、快捷方式与注册表信息。", fSmall, b, new RectangleF(40, 86, 500, 24));

            RectangleF box = new RectangleF(40, 128, 520, 54);
            using (SolidBrush b = new SolidBrush(Color.FromArgb(20, 22, 27))) { using (GraphicsPath p = Round(box, 4)) g.FillPath(b, p); }
            using (Pen p = new Pen(Color.FromArgb(38, 43, 52))) { using (GraphicsPath path = Round(box, 4)) g.DrawPath(p, path); }
            using (SolidBrush b = new SolidBrush(Color.FromArgb(126, 131, 142)))
                g.DrawString("安装位置", fSmall, b, new PointF(56, 138));
            using (SolidBrush b = new SolidBrush(Color.FromArgb(214, 218, 227)))
                g.DrawString(Shorten(dir, 58), fBody, b, new PointF(56, 157));

            using (SolidBrush b = new SolidBrush(Color.FromArgb(105, 110, 121)))
                g.DrawString("卸载不会删除你在使用过程中创建的个人文件。", fSmall, b, new PointF(40, 202));

            if (working || progress > 0)
            {
                using (SolidBrush b = new SolidBrush(Color.FromArgb(170, 175, 185)))
                    g.DrawString(status, fSmall, b, new PointF(40, 210));
                RectangleF track = new RectangleF(40, 236, 520, 6);
                using (SolidBrush b = new SolidBrush(Color.FromArgb(42, 255, 255, 255))) { using (GraphicsPath p = Round(track, 3)) g.FillPath(b, p); }
                if (progress > 0)
                {
                    RectangleF fill = new RectangleF(track.X, track.Y, Math.Max(4, track.Width * progress / 100f), track.Height);
                    using (SolidBrush b = new SolidBrush(Accent)) { using (GraphicsPath p = Round(fill, 3)) g.FillPath(b, p); }
                }
            }

            if (!working)
            {
                DrawButton(g, "取消", new RectangleF(300, 296, 116, 46), false);
                DrawButton(g, "确认卸载", new RectangleF(432, 296, 128, 46), true);
            }
            else
            {
                using (SolidBrush b = new SolidBrush(Color.FromArgb(150, 154, 164)))
                    g.DrawString(progress + "%", fSmall, b, new PointF(516, 208));
            }

            using (Pen p = new Pen(Color.FromArgb(60, 255, 255, 255), 1.3f))
            {
                g.DrawLine(p, 560, 30, 572, 42);
                g.DrawLine(p, 572, 30, 560, 42);
            }
            using (SolidBrush b = new SolidBrush(Color.FromArgb(90, Accent))) g.FillRectangle(b, 40, 116, 32, 2);
        }

        private void DrawButton(Graphics g, string text, RectangleF r, bool primary)
        {
            bool hover = primary ? hoverGo : hoverCancel;
            Color accent = Accent;
            if (primary)
            {
                using (LinearGradientBrush b = new LinearGradientBrush(r, hover ? Blend(accent, Color.White, 0.15f) : accent, Blend(accent, Color.Black, hover ? 0f : 0.08f), LinearGradientMode.Vertical))
                using (GraphicsPath p = Round(r, 4)) g.FillPath(b, p);
            }
            else
            {
                using (SolidBrush b = new SolidBrush(Color.FromArgb(hover ? 46 : 24, 255, 255, 255)))
                using (GraphicsPath p = Round(r, 4)) g.FillPath(b, p);
                using (Pen p = new Pen(Color.FromArgb(70, 255, 255, 255)))
                using (GraphicsPath path = Round(r, 4)) g.DrawPath(p, path);
            }
            using (StringFormat sf = new StringFormat())
            {
                sf.Alignment = StringAlignment.Center;
                sf.LineAlignment = StringAlignment.Center;
                using (SolidBrush b = new SolidBrush(primary ? Color.FromArgb(32, 25, 14) : Color.FromArgb(230, 233, 239)))
                    g.DrawString(text, fButton, b, r, sf);
            }
        }

        private static Color Blend(Color a, Color b, float t)
        {
            return Color.FromArgb((int)(a.A + (b.A - a.A) * t), (int)(a.R + (b.R - a.R) * t), (int)(a.G + (b.G - a.G) * t), (int)(a.B + (b.B - a.B) * t));
        }

        private static string Shorten(string text, int max)
        {
            if (text.Length <= max) return text;
            return text.Substring(0, 12) + " … " + text.Substring(text.Length - max + 18);
        }

        private PointF P(MouseEventArgs e) { return new PointF(e.X / dpi, e.Y / dpi); }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            PointF p = P(e);
            bool cl = p.X >= 550 && p.X <= 582 && p.Y >= 18 && p.Y <= 50;
            bool gc = !working && p.X >= 432 && p.X <= 560 && p.Y >= 296 && p.Y <= 342;
            bool cc = !working && p.X >= 300 && p.X <= 416 && p.Y >= 296 && p.Y <= 342;
            if (cl != hoverClose || gc != hoverGo || cc != hoverCancel)
            {
                hoverClose = cl; hoverGo = gc; hoverCancel = cc;
                Cursor = (cl || gc || cc) ? Cursors.Hand : Cursors.Default;
                Invalidate();
            }
        }

        protected override void OnMouseLeave(EventArgs e)
        {
            hoverClose = hoverGo = hoverCancel = false;
            Cursor = Cursors.Default;
            Invalidate();
        }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            PointF p = P(e);
            if (p.X >= 550 && p.X <= 582 && p.Y >= 18 && p.Y <= 50) { Close(); return; }
            if (!working && p.X >= 432 && p.X <= 560 && p.Y >= 296 && p.Y <= 342) { StartUninstall(); return; }
            if (!working && p.X >= 300 && p.X <= 416 && p.Y >= 296 && p.Y <= 342) { Close(); return; }
            if (p.Y < 100)
            {
                ReleaseCapture();
                SendMessage(Handle, 0xA1, 0x2, 0);
            }
        }

        private void StartUninstall()
        {
            if (MessageBox.Show("确定要卸载 " + product + " 吗？", "卸载确认", MessageBoxButtons.YesNo, MessageBoxIcon.Warning) != DialogResult.Yes) return;
            working = true;
            progress = 0;
            status = "正在移除快捷方式…";
            Invalidate();
            Thread t = new Thread(delegate ()
            {
                try
                {
                    Program.UninstallCore(cfg, dir, delegate (int v)
                    {
                        if (InvokeRequired) BeginInvoke(new Action<int>(delegate (int x) { progress = x; status = x < 40 ? "正在移除快捷方式…" : x < 65 ? "正在清理注册表…" : "正在删除程序文件…"; Invalidate(); }), v);
                        else { progress = v; Invalidate(); }
                    });
                    status = "卸载完成";
                    progress = 100;
                    if (InvokeRequired) BeginInvoke(new Action(delegate { Invalidate(); Thread.Sleep(400); Close(); }));
                }
                catch (Exception ex)
                {
                    if (InvokeRequired) BeginInvoke(new Action(delegate
                    {
                        working = false;
                        MessageBox.Show(this, "卸载时出现问题：" + ex.Message, "卸载程序", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                        Invalidate();
                    }));
                }
            });
            t.IsBackground = true;
            t.Start();
        }

        [System.Runtime.InteropServices.DllImport("user32.dll")]
        private static extern bool ReleaseCapture();

        [System.Runtime.InteropServices.DllImport("user32.dll", CharSet = System.Runtime.InteropServices.CharSet.Auto)]
        private static extern IntPtr SendMessage(IntPtr hWnd, int msg, int wParam, int lParam);
    }
}
