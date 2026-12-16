using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;

internal static class MakeAssets
{
    private static void Main(string[] args)
    {
        string root = args[0];
        string assets = Path.Combine(root, "assets");

        using (Image cover = Image.FromFile(Path.Combine(assets, "demo-cover.png")))
        using (Bitmap resized = Resize(cover, 1920, 1080))
        {
            ImageCodecInfo jpg = GetEncoder(ImageFormat.Jpeg);
            EncoderParameters p = new EncoderParameters(1);
            p.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 90L);
            resized.Save(Path.Combine(assets, "demo-cover.jpg"), jpg, p);
        }

        using (Image raw = Image.FromFile(Path.Combine(assets, "demo-logo-raw.png")))
        using (Bitmap small = Resize(raw, 512, 512))
        {
            Bitmap keyed = new Bitmap(small.Width, small.Height, PixelFormat.Format32bppArgb);
            int minX = small.Width, minY = small.Height, maxX = 0, maxY = 0;
            for (int y = 0; y < small.Height; y++)
            {
                for (int x = 0; x < small.Width; x++)
                {
                    Color c = small.GetPixel(x, y);
                    int min = Math.Min(c.R, Math.Min(c.G, c.B));
                    int a = Math.Max(0, Math.Min(255, (int)((250 - min) * 1.65)));
                    if (a < 8) a = 0;
                    if (a > 0)
                    {
                        if (x < minX) minX = x;
                        if (y < minY) minY = y;
                        if (x > maxX) maxX = x;
                        if (y > maxY) maxY = y;
                    }
                    keyed.SetPixel(x, y, Color.FromArgb(a, c.R, c.G, c.B));
                }
            }
            int pad = 16;
            Rectangle crop = Rectangle.FromLTRB(Math.Max(0, minX - pad), Math.Max(0, minY - pad), Math.Min(keyed.Width, maxX + pad + 1), Math.Min(keyed.Height, maxY + pad + 1));
            using (Bitmap mark = keyed.Clone(crop, PixelFormat.Format32bppArgb))
            {
                int side = Math.Max(mark.Width, mark.Height);
                using (Bitmap square = new Bitmap(side, side, PixelFormat.Format32bppArgb))
                using (Graphics g = Graphics.FromImage(square))
                {
                    g.Clear(Color.Transparent);
                    g.DrawImage(mark, (side - mark.Width) / 2, (side - mark.Height) / 2);
                    square.Save(Path.Combine(assets, "demo-logo.png"), ImageFormat.Png);
                }
            }
            keyed.Dispose();
        }

        using (Image logo = Image.FromFile(Path.Combine(assets, "demo-logo.png")))
        {
            List<byte[]> frames = new List<byte[]>();
            int[] sizes = new int[] { 16, 24, 32, 48, 64, 128, 256 };
            foreach (int size in sizes)
            {
                using (Bitmap bmp = MakeIcon(logo, size))
                using (MemoryStream ms = new MemoryStream())
                {
                    bmp.Save(ms, ImageFormat.Png);
                    frames.Add(ms.ToArray());
                }
            }
            WriteIco(Path.Combine(assets, "icon.ico"), sizes, frames);
            using (Bitmap preview = MakeIcon(logo, 256)) preview.Save(Path.Combine(assets, "icon-preview.png"), ImageFormat.Png);
        }

        Console.WriteLine("assets ok");
    }

    private static Bitmap MakeIcon(Image logo, int size)
    {
        Bitmap bmp = new Bitmap(size, size, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(bmp))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.Clear(Color.Transparent);
            float pad = size * 0.035f;
            RectangleF rect = new RectangleF(pad, pad, size - pad * 2, size - pad * 2);
            using (GraphicsPath path = Round(rect, size * 0.18f))
            using (LinearGradientBrush bg = new LinearGradientBrush(rect, Color.FromArgb(28, 30, 37), Color.FromArgb(10, 11, 15), LinearGradientMode.Vertical))
                g.FillPath(bg, path);
            using (GraphicsPath path = Round(rect, size * 0.18f))
            using (Pen border = new Pen(Color.FromArgb(70, 217, 184, 120), Math.Max(1f, size * 0.006f)))
                g.DrawPath(border, path);
            float w = size * 0.58f;
            g.DrawImage(logo, (size - w) / 2, (size - w) / 2, w, w);
        }
        return bmp;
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

    private static void WriteIco(string path, int[] sizes, List<byte[]> frames)
    {
        using (FileStream fs = new FileStream(path, FileMode.Create, FileAccess.Write))
        using (BinaryWriter w = new BinaryWriter(fs))
        {
            w.Write((short)0);
            w.Write((short)1);
            w.Write((short)sizes.Length);
            int offset = 6 + 16 * sizes.Length;
            for (int i = 0; i < sizes.Length; i++)
            {
                w.Write((byte)(sizes[i] >= 256 ? 0 : sizes[i]));
                w.Write((byte)(sizes[i] >= 256 ? 0 : sizes[i]));
                w.Write((byte)0);
                w.Write((byte)0);
                w.Write((short)1);
                w.Write((short)32);
                w.Write(frames[i].Length);
                w.Write(offset);
                offset += frames[i].Length;
            }
            foreach (byte[] frame in frames) w.Write(frame);
        }
    }

    private static Bitmap Resize(Image src, int w, int h)
    {
        Bitmap bmp = new Bitmap(w, h);
        using (Graphics g = Graphics.FromImage(bmp))
        {
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.SmoothingMode = SmoothingMode.HighQuality;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.DrawImage(src, 0, 0, w, h);
        }
        return bmp;
    }

    private static ImageCodecInfo GetEncoder(ImageFormat format)
    {
        foreach (ImageCodecInfo codec in ImageCodecInfo.GetImageDecoders())
            if (codec.FormatID == format.Guid) return codec;
        return null;
    }
}
