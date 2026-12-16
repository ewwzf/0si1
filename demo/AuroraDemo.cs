using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Windows.Forms;

internal static class DemoApp
{
    [STAThread]
    private static void Main()
    {
        Application.EnableVisualStyles();
        Application.Run(new DemoWindow());
    }
}

internal sealed class DemoWindow : Form
{
    private readonly Font title = new Font("Microsoft YaHei UI", 34, FontStyle.Bold, GraphicsUnit.Pixel);
    private readonly Font body = new Font("Microsoft YaHei UI", 14, FontStyle.Regular, GraphicsUnit.Pixel);
    private readonly Font small = new Font("Microsoft YaHei UI", 12, FontStyle.Regular, GraphicsUnit.Pixel);
    private readonly Font btnFont = new Font("Microsoft YaHei UI", 13, FontStyle.Bold, GraphicsUnit.Pixel);
    private bool hover;

    public DemoWindow()
    {
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.CenterScreen;
        ClientSize = new Size(760, 440);
        BackColor = Color.FromArgb(11, 12, 16);
        DoubleBuffered = true;
        Text = "云阙·星旅";
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
        using (GraphicsPath p = Round(new RectangleF(0, 0, ClientSize.Width, ClientSize.Height), 12)) Region = new Region(p);
        MouseMove += delegate (object s, MouseEventArgs e)
        {
            bool h = e.X > 600 && e.X < 720 && e.Y > 360 && e.Y < 404;
            if (h != hover) { hover = h; Cursor = h ? Cursors.Hand : Cursors.Default; Invalidate(); }
        };
        MouseDown += delegate (object s, MouseEventArgs e)
        {
            if (e.X > 600 && e.X < 720 && e.Y > 360 && e.Y < 404) { Close(); return; }
            if (e.Y < 70) { ReleaseCapture(); SendMessage(Handle, 0xA1, 0x2, 0); }
        };
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        Graphics g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
        using (LinearGradientBrush bg = new LinearGradientBrush(new RectangleF(0, 0, 760, 440), Color.FromArgb(24, 27, 34), Color.FromArgb(9, 10, 13), 35f))
            g.FillRectangle(bg, 0, 0, 760, 440);
        using (SolidBrush glow = new SolidBrush(Color.FromArgb(34, 217, 184, 120))) g.FillEllipse(glow, 440, -160, 460, 460);
        using (Pen p = new Pen(Color.FromArgb(90, 217, 184, 120), 2)) { g.DrawLine(p, 48, 96, 78, 96); }

        using (SolidBrush b = new SolidBrush(Color.FromArgb(240, 236, 228)))
            g.DrawString("云阙 · 星旅", title, b, new PointF(46, 118));
        using (SolidBrush b = new SolidBrush(Color.FromArgb(172, 177, 189)))
            g.DrawString("山河为卷，星海为途", body, b, new PointF(50, 176));
        using (SolidBrush b = new SolidBrush(Color.FromArgb(120, 216, 184, 120)))
            g.DrawString("DEMO APPLICATION", small, b, new PointF(50, 78));

        RectangleF card = new RectangleF(44, 232, 672, 108);
        using (SolidBrush b = new SolidBrush(Color.FromArgb(26, 28, 34))) { using (GraphicsPath p = Round(card, 6)) g.FillPath(b, p); }
        using (Pen p = new Pen(Color.FromArgb(40, 255, 255, 255))) { using (GraphicsPath path = Round(card, 6)) g.DrawPath(p, path); }
        using (SolidBrush b = new SolidBrush(Color.FromArgb(98, 201, 141))) g.FillEllipse(b, 68, 272, 10, 10);
        using (SolidBrush b = new SolidBrush(Color.FromArgb(220, 224, 232)))
            g.DrawString("安装成功，所有文件已就位。", body, b, new PointF(90, 258));
        using (SolidBrush b = new SolidBrush(Color.FromArgb(148, 153, 164)))
            g.DrawString("这个窗口来自被安装的示例程序 AuroraDemo.exe", small, b, new PointF(90, 292));

        RectangleF button = new RectangleF(600, 360, 120, 44);
        using (SolidBrush b = new SolidBrush(hover ? Color.FromArgb(238, 205, 146) : Color.FromArgb(217, 184, 120))) { using (GraphicsPath p = Round(button, 4)) g.FillPath(b, p); }
        using (StringFormat sf = new StringFormat()) { sf.Alignment = StringAlignment.Center; sf.LineAlignment = StringAlignment.Center; using (SolidBrush b = new SolidBrush(Color.FromArgb(32, 25, 14))) g.DrawString("关闭", btnFont, b, button, sf); }
        using (SolidBrush b = new SolidBrush(Color.FromArgb(110, 255, 255, 255)))
            g.DrawString("v1.9.70 · NOVA Studio", small, b, new PointF(48, 380));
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

    [System.Runtime.InteropServices.DllImport("user32.dll")]
    private static extern bool ReleaseCapture();

    [System.Runtime.InteropServices.DllImport("user32.dll", CharSet = System.Runtime.InteropServices.CharSet.Auto)]
    private static extern IntPtr SendMessage(IntPtr hWnd, int msg, int wParam, int lParam);
}
