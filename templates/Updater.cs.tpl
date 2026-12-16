using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;

namespace InstallerStudioRuntime
{
    internal static class Program
    {
        [STAThread]
        private static void Main(string[] args)
        {
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            bool silent = false;
            bool relocated = false;
            string configPath = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "update.json");
            for (int i = 0; i < args.Length; i++)
            {
                string a = args[i];
                if (string.Equals(a, "/S", StringComparison.OrdinalIgnoreCase) || string.Equals(a, "--silent", StringComparison.OrdinalIgnoreCase)) silent = true;
                if (string.Equals(a, "--relocated", StringComparison.OrdinalIgnoreCase)) relocated = true;
                if (string.Equals(a, "--config", StringComparison.OrdinalIgnoreCase) && i + 1 < args.Length) configPath = args[++i];
            }
            if (!relocated)
            {
                try
                {
                    string tempExe = Path.Combine(Path.GetTempPath(), "installer-studio-updater-" + Guid.NewGuid().ToString("N") + ".exe");
                    File.Copy(Application.ExecutablePath, tempExe, true);
                    string childArgs = "--relocated --config \"" + configPath + "\"" + (silent ? " /S" : "");
                    Process.Start(new ProcessStartInfo(tempExe, childArgs) { UseShellExecute = false });
                    return;
                }
                catch (Exception ex)
                {
                    UpdateEngine.Log("relocate failed, continue in place: " + ex.Message);
                }
            }
            Config cfg = Config.Load();
            UpdateInfo info;
            try
            {
                info = UpdateInfo.Load(configPath);
            }
            catch (Exception ex)
            {
                if (!silent) MessageBox.Show("未找到更新配置：\n" + ex.Message, "检查更新", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                Environment.Exit(1);
                return;
            }
            if (silent)
            {
                try
                {
                    Dictionary<string, object> feed = UpdateEngine.Check(info, delegate { });
                    if (feed != null) UpdateEngine.Apply(info, feed, delegate { }, false);
                    Environment.Exit(0);
                }
                catch (Exception ex)
                {
                    UpdateEngine.Log("silent update failed: " + ex);
                    Environment.Exit(1);
                }
                return;
            }
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new UpdaterForm(cfg, info));
        }
    }

    internal sealed class Config
    {
        private Dictionary<string, object> d;
        public static Config Load()
        {
            Config c = new Config();
            using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream("installer.json"))
            using (StreamReader r = new StreamReader(s, Encoding.UTF8))
                c.d = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(r.ReadToEnd());
            return c;
        }
        public string S(string key, string fallback)
        {
            object v;
            if (d.TryGetValue(key, out v) && v != null) return Convert.ToString(v);
            return fallback;
        }
    }

    internal sealed class UpdateInfo
    {
        public string product, slug, version, feedUrl, channel, appExe, installDir, scope;

        public static UpdateInfo Load(string path)
        {
            if (!File.Exists(path)) throw new FileNotFoundException("update.json", path);
            Dictionary<string, object> d = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(File.ReadAllText(path, Encoding.UTF8));
            UpdateInfo i = new UpdateInfo();
            i.product = Str(d, "product", "应用程序");
            i.slug = Str(d, "slug", "App");
            i.version = Str(d, "version", "1.0.0");
            i.feedUrl = Str(d, "feedUrl", "");
            i.channel = Str(d, "channel", "stable");
            i.appExe = Str(d, "appExe", "");
            i.installDir = Str(d, "installDir", AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\'));
            i.scope = Str(d, "scope", "user");
            return i;
        }

        public static string Str(Dictionary<string, object> d, string key, string fallback)
        {
            object v;
            if (d != null && d.TryGetValue(key, out v) && v != null) return Convert.ToString(v);
            return fallback;
        }
    }

    internal static class UpdateEngine
    {
        public static void Log(string message)
        {
            try
            {
                File.AppendAllText(Path.Combine(Path.GetTempPath(), "installer-studio-update.log"),
                    DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "  " + message + Environment.NewLine, Encoding.UTF8);
            }
            catch { }
        }

        public static Dictionary<string, object> Check(UpdateInfo info, Action<string> status)
        {
            if (string.IsNullOrWhiteSpace(info.feedUrl)) throw new Exception("尚未配置更新地址。");
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            status("正在检查更新…");
            Log("check " + info.feedUrl);
            using (WebClient wc = new WebClient())
            {
                wc.Encoding = Encoding.UTF8;
                wc.Headers[HttpRequestHeader.UserAgent] = "InstallerStudio-Updater/1.0";
                string json = wc.DownloadString(info.feedUrl);
                Dictionary<string, object> feed = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(json);
                string remote = UpdateInfo.Str(feed, "version", "0.0.0");
                string remoteChannel = UpdateInfo.Str(feed, "channel", info.channel);
                if (!string.IsNullOrEmpty(info.channel) && !string.Equals(remoteChannel, info.channel, StringComparison.OrdinalIgnoreCase)) return null;
                if (!IsNewer(remote, info.version)) return null;
                return feed;
            }
        }

        public static bool IsNewer(string remote, string current)
        {
            try { return new Version(remote) > new Version(current); }
            catch { return string.Compare(remote, current, StringComparison.OrdinalIgnoreCase) > 0; }
        }

        public static string Apply(UpdateInfo info, Dictionary<string, object> feed, Action<int, string> report, bool restart)
        {
            string version = UpdateInfo.Str(feed, "version", info.version);
            string notes = UpdateInfo.Str(feed, "notes", "");
            report(1, "准备下载 " + version + "…");
            Log("apply " + info.version + " -> " + version);

            Dictionary<string, object> patch = AsDict(feed, "patch");
            bool usePatch = patch != null && string.Equals(UpdateInfo.Str(patch, "fromVersion", ""), info.version, StringComparison.OrdinalIgnoreCase);
            string temp = Path.Combine(Path.GetTempPath(), "installer-studio-update-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(temp);
            try
            {
                if (usePatch)
                {
                    string patchName = UpdateInfo.Str(patch, "name", "patch.zip");
                    string patchFile = Path.Combine(temp, patchName);
                    Download(info.feedUrl, patchName, patchFile, delegate (int p, string s) { report(2 + p * 48 / 100, s); });
                    Verify(patchFile, UpdateInfo.Str(patch, "sha256", ""));
                    report(52, "请关闭 " + info.product + "…");
                    WaitForExit(info);
                    report(58, "正在应用增量更新…");
                    ApplyPatch(info, patchFile, version);
                    report(98, "更新完成");
                    if (restart) StartApp(info);
                    return version;
                }

                Dictionary<string, object> setup = AsDict(feed, "setup");
                if (setup == null) throw new Exception("更新清单缺少 setup 信息。");
                string setupName = UpdateInfo.Str(setup, "name", "setup.exe");
                string setupFile = Path.Combine(temp, setupName);
                Download(info.feedUrl, setupName, setupFile, delegate (int p, string s) { report(2 + p * 40 / 100, s); });
                Verify(setupFile, UpdateInfo.Str(setup, "sha256", ""));

                IList parts = AsList(feed, "parts");
                if (parts != null)
                {
                    for (int i = 0; i < parts.Count; i++)
                    {
                        Dictionary<string, object> part = parts[i] as Dictionary<string, object>;
                        if (part == null) continue;
                        string name = UpdateInfo.Str(part, "name", "");
                        string target = Path.Combine(temp, name);
                        Download(info.feedUrl, name, target, delegate (int p, string s) { });
                        Verify(target, UpdateInfo.Str(part, "sha256", ""));
                        report(42 + (i + 1) * 30 / Math.Max(1, parts.Count), "下载分卷 " + (i + 1) + "/" + parts.Count + "…");
                    }
                }
                report(76, "请关闭 " + info.product + "…");
                WaitForExit(info);
                report(82, "正在运行安装程序…");
                ProcessStartInfo psi = new ProcessStartInfo(setupFile, "/S /D=\"" + info.installDir + "\"");
                psi.UseShellExecute = false;
                psi.CreateNoWindow = true;
                psi.WorkingDirectory = Path.GetDirectoryName(setupFile);
                using (Process p = Process.Start(psi))
                {
                    p.WaitForExit();
                    if (p.ExitCode != 0) throw new Exception("安装程序返回错误码 " + p.ExitCode);
                }
                report(98, "更新完成");
                if (restart) StartApp(info);
                return version;
            }
            finally
            {
                try { Directory.Delete(temp, true); } catch { }
            }
        }

        private static void ApplyPatch(UpdateInfo info, string patchFile, string toVersion)
        {
            string root = Path.GetFullPath(info.installDir).TrimEnd('\\') + "\\";
            string patchJson = null;
            using (ZipArchive zip = ZipFile.OpenRead(patchFile))
            {
                ZipArchiveEntry meta = zip.GetEntry("_patch.json");
                if (meta == null) throw new Exception("增量包缺少 _patch.json。");
                using (StreamReader r = new StreamReader(meta.Open(), Encoding.UTF8)) patchJson = r.ReadToEnd();
            }
            Dictionary<string, object> metaObj = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(patchJson);
            IList delete = AsList(metaObj, "delete");
            if (delete != null)
            {
                foreach (object o in delete)
                {
                    string rel = Convert.ToString(o);
                    if (string.IsNullOrEmpty(rel)) continue;
                    string target = Path.GetFullPath(Path.Combine(root, rel.Replace('/', Path.DirectorySeparatorChar)));
                    if (!target.StartsWith(root, StringComparison.OrdinalIgnoreCase)) continue;
                    try { if (File.Exists(target)) File.Delete(target); } catch { }
                }
            }
            using (ZipArchive zip = ZipFile.OpenRead(patchFile))
            {
                foreach (ZipArchiveEntry e in zip.Entries)
                {
                    if (e.FullName == "_patch.json" || e.Name.Length == 0) continue;
                    string target = Path.GetFullPath(Path.Combine(root, e.FullName.Replace('/', Path.DirectorySeparatorChar)));
                    if (!target.StartsWith(root, StringComparison.OrdinalIgnoreCase)) throw new Exception("增量包包含非法路径。");
                    Directory.CreateDirectory(Path.GetDirectoryName(target));
                    e.ExtractToFile(target, true);
                }
            }
            string updatePath = Path.Combine(info.installDir, "update.json");
            if (File.Exists(updatePath))
            {
                Dictionary<string, object> d = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(File.ReadAllText(updatePath, Encoding.UTF8));
                d["version"] = toVersion;
                File.WriteAllText(updatePath, new JavaScriptSerializer().Serialize(d), new UTF8Encoding(false));
            }
        }

        private static void WaitForExit(UpdateInfo info)
        {
            if (string.IsNullOrEmpty(info.appExe)) return;
            string proc = Path.GetFileNameWithoutExtension(info.appExe);
            for (int i = 0; i < 120; i++)
            {
                Process[] ps = Process.GetProcessesByName(proc);
                if (ps.Length == 0) return;
                Thread.Sleep(250);
            }
            throw new Exception("应用仍在运行，请关闭后重试。");
        }

        private static void StartApp(UpdateInfo info)
        {
            try
            {
                string exe = Path.Combine(info.installDir, info.appExe);
                if (File.Exists(exe)) Process.Start(new ProcessStartInfo(exe) { WorkingDirectory = info.installDir, UseShellExecute = true });
            }
            catch { }
        }

        private static void Download(string feedUrl, string name, string target, Action<int, string> progress)
        {
            Uri baseUri = new Uri(feedUrl);
            Uri uri;
            if (!Uri.TryCreate(name, UriKind.Absolute, out uri)) uri = new Uri(baseUri, name);
            using (WebClient wc = new WebClient())
            {
                wc.Encoding = Encoding.UTF8;
                wc.Headers[HttpRequestHeader.UserAgent] = "InstallerStudio-Updater/1.0";
                wc.DownloadProgressChanged += delegate (object s, DownloadProgressChangedEventArgs e)
                {
                    progress(e.ProgressPercentage, "正在下载 " + Path.GetFileName(target) + "…");
                };
                wc.DownloadFile(uri, target);
            }
        }

        private static void Verify(string file, string expected)
        {
            if (string.IsNullOrEmpty(expected)) return;
            using (SHA256 sha = SHA256.Create())
            using (FileStream fs = File.OpenRead(file))
            {
                byte[] hash = sha.ComputeHash(fs);
                StringBuilder sb = new StringBuilder();
                foreach (byte b in hash) sb.Append(b.ToString("x2"));
                if (!string.Equals(sb.ToString(), expected, StringComparison.OrdinalIgnoreCase))
                    throw new Exception("下载文件校验失败：" + Path.GetFileName(file));
            }
        }

        public static Dictionary<string, object> AsDict(Dictionary<string, object> d, string key)
        {
            object v;
            if (d != null && d.TryGetValue(key, out v)) return v as Dictionary<string, object>;
            return null;
        }

        public static IList AsList(Dictionary<string, object> d, string key)
        {
            object v;
            if (d != null && d.TryGetValue(key, out v)) return v as IList;
            return null;
        }
    }

    internal sealed class UpdaterForm : Form
    {
        private readonly Config cfg;
        private readonly UpdateInfo info;
        private readonly Color accent;
        private readonly Label status;
        private readonly Label notes;
        private readonly Button primary;
        private readonly Button secondary;
        private int progress;
        private bool busy;
        private Dictionary<string, object> feed;
        private Point drag;

        public UpdaterForm(Config cfg, UpdateInfo info)
        {
            this.cfg = cfg;
            this.info = info;
            accent = ParseColor(cfg.S("accent", "#D9B878"));
            Text = info.product + " 更新";
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.FromArgb(15, 16, 20);
            ClientSize = new Size(620, 360);
            DoubleBuffered = true;
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

            Label head = new Label();
            head.Text = "检查更新";
            head.ForeColor = Color.FromArgb(242, 238, 230);
            head.Font = new Font("Microsoft YaHei UI", 19, FontStyle.Bold);
            head.SetBounds(34, 26, 400, 36);
            Controls.Add(head);

            Label sub = new Label();
            sub.Text = info.product + "  ·  当前版本 " + info.version;
            sub.ForeColor = Color.FromArgb(150, 154, 164);
            sub.Font = new Font("Microsoft YaHei UI", 9.5f);
            sub.SetBounds(36, 68, 480, 24);
            Controls.Add(sub);

            status = new Label();
            status.Text = "正在准备…";
            status.ForeColor = Color.FromArgb(220, 224, 232);
            status.Font = new Font("Microsoft YaHei UI", 11f);
            status.SetBounds(36, 116, 548, 26);
            Controls.Add(status);

            notes = new Label();
            notes.Text = "";
            notes.ForeColor = Color.FromArgb(150, 155, 166);
            notes.Font = new Font("Microsoft YaHei UI", 9f);
            notes.SetBounds(36, 148, 548, 72);
            Controls.Add(notes);

            Button close = new Button();
            close.Text = "×";
            close.Font = new Font("Microsoft YaHei UI", 14f);
            close.ForeColor = Color.FromArgb(170, 174, 182);
            close.BackColor = Color.Transparent;
            close.FlatStyle = FlatStyle.Flat;
            close.FlatAppearance.BorderSize = 0;
            close.SetBounds(574, 16, 34, 34);
            close.Click += delegate { Close(); };
            Controls.Add(close);

            primary = new Button();
            primary.Text = "立即更新";
            primary.Font = new Font("Microsoft YaHei UI", 10.5f, FontStyle.Bold);
            primary.BackColor = accent;
            primary.ForeColor = Color.FromArgb(22, 20, 16);
            primary.FlatStyle = FlatStyle.Flat;
            primary.FlatAppearance.BorderSize = 0;
            primary.SetBounds(330, 292, 140, 42);
            primary.Enabled = false;
            primary.Click += delegate { StartApply(); };
            Controls.Add(primary);

            secondary = new Button();
            secondary.Text = "稍后";
            secondary.Font = new Font("Microsoft YaHei UI", 10.5f);
            secondary.BackColor = Color.FromArgb(32, 34, 41);
            secondary.ForeColor = Color.FromArgb(220, 223, 230);
            secondary.FlatStyle = FlatStyle.Flat;
            secondary.FlatAppearance.BorderSize = 0;
            secondary.SetBounds(480, 292, 104, 42);
            secondary.Click += delegate { Close(); };
            Controls.Add(secondary);

            Shown += delegate { CheckAsync(); };
            MouseDown += delegate (object s, MouseEventArgs e) { if (e.Button == MouseButtons.Left) drag = e.Location; };
            MouseMove += delegate (object s, MouseEventArgs e)
            {
                if (e.Button == MouseButtons.Left)
                {
                    Left += e.X - drag.X;
                    Top += e.Y - drag.Y;
                }
            };
        }

        private void CheckAsync()
        {
            if (busy) return;
            busy = true;
            primary.Enabled = false;
            status.Text = "正在检查更新…";
            Task.Run(delegate
            {
                try
                {
                    Dictionary<string, object> f = UpdateEngine.Check(info, delegate (string s) { Ui(delegate { status.Text = s; }); });
                    Ui(delegate
                    {
                        busy = false;
                        feed = f;
                        if (f == null)
                        {
                            status.Text = "已是最新版本";
                            notes.Text = "当前版本 " + info.version + " 已是最新。";
                            primary.Visible = false;
                            secondary.Text = "关闭";
                        }
                        else
                        {
                            string v = UpdateInfo.Str(f, "version", "");
                            string n = UpdateInfo.Str(f, "notes", "");
                            status.Text = "发现新版本 " + v;
                            notes.Text = string.IsNullOrEmpty(n) ? "建议更新到最新版本。" : n;
                            object mv;
                            bool mandatory = f.TryGetValue("mandatory", out mv) && mv != null && Convert.ToBoolean(mv);
                            secondary.Visible = !mandatory;
                            primary.Text = mandatory ? "立即更新（必需）" : "立即更新";
                            primary.Enabled = true;
                            if (!mandatory) secondary.Text = "稍后";
                        }
                    });
                }
                catch (Exception ex)
                {
                    Ui(delegate
                    {
                        busy = false;
                        status.Text = "检查更新失败";
                        notes.Text = ex.Message;
                        primary.Visible = false;
                        secondary.Text = "关闭";
                    });
                }
            });
        }

        private void StartApply()
        {
            if (busy || feed == null) return;
            busy = true;
            primary.Enabled = false;
            secondary.Enabled = false;
            Task.Run(delegate
            {
                try
                {
                    string v = UpdateEngine.Apply(info, feed, delegate (int p, string s)
                    {
                        Ui(delegate { progress = p; status.Text = s; Invalidate(); });
                    }, true);
                    Ui(delegate
                    {
                        busy = false;
                        progress = 100;
                        status.Text = "已更新到 " + v;
                        notes.Text = "更新完成，应用已重新启动。";
                        primary.Visible = false;
                        secondary.Text = "关闭";
                        secondary.Enabled = true;
                        Invalidate();
                    });
                }
                catch (Exception ex)
                {
                    Ui(delegate
                    {
                        busy = false;
                        status.Text = "更新失败";
                        notes.Text = ex.Message;
                        primary.Text = "重试";
                        primary.Enabled = true;
                        secondary.Text = "关闭";
                        secondary.Enabled = true;
                        Invalidate();
                    });
                }
            });
        }

        private void Ui(Action action)
        {
            if (IsDisposed) return;
            try { BeginInvoke(action); } catch { }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            using (LinearGradientBrush bg = new LinearGradientBrush(ClientRectangle, Color.FromArgb(15, 16, 20), Color.FromArgb(23, 24, 29), 90f))
                g.FillRectangle(bg, ClientRectangle);
            using (SolidBrush glow = new SolidBrush(Color.FromArgb(16, accent)))
                g.FillEllipse(glow, 430, -150, 360, 360);
            using (Pen p = new Pen(Color.FromArgb(38, accent), 1))
                g.DrawLine(p, 34, 98, 586, 98);
            using (SolidBrush b = new SolidBrush(Color.FromArgb(28, 30, 36)))
                g.FillRectangle(b, 34, 262, 552, 4);
            using (SolidBrush b = new SolidBrush(accent))
                g.FillRectangle(b, 34, 262, Math.Max(0, Math.Min(552, 552 * progress / 100)), 4);
        }

        private static Color ParseColor(string hex)
        {
            try { return ColorTranslator.FromHtml(hex); }
            catch { return Color.FromArgb(217, 184, 120); }
        }
    }
}
