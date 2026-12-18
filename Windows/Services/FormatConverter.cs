using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Text;

namespace SuperRight.Services;

public enum WinConvertFormat { PNG, TIFF, JPG, PDF, DOCX }

public sealed class WinConvertOptions
{
    public WinConvertFormat Format { get; set; } = WinConvertFormat.PNG;
    public float Dpi { get; set; } = 300f;
    public long Quality { get; set; } = 95;
    public bool TiffLzw { get; set; } = true;
    public int ScalePercent { get; set; } = 100;
}

public static class FormatConverter
{
    private static readonly HashSet<string> ImageExts = new(StringComparer.OrdinalIgnoreCase)
        { ".png", ".jpg", ".jpeg", ".tif", ".tiff", ".bmp", ".gif" };
    private static readonly HashSet<string> WordExts = new(StringComparer.OrdinalIgnoreCase)
        { ".docx", ".doc", ".rtf" };

    public static (List<string> outputs, string? error) ConvertFiles(IEnumerable<string> paths, WinConvertOptions opt)
    {
        var outputs = new List<string>();
        string? lastError = null;

        foreach (var src in paths)
        {
            if (!File.Exists(src)) continue;
            var ext = Path.GetExtension(src);
            var dir = Path.GetDirectoryName(src) ?? "";
            var stem = Path.GetFileNameWithoutExtension(src);

            try
            {
                if (WordExts.Contains(ext) && opt.Format == WinConvertFormat.PDF)
                {
                    var dest = FileActions.UniquePath(dir, stem, "pdf");
                    if (ConvertViaOfficeCom(src, dest, toPdf: true))
                        outputs.Add(dest);
                    else
                        lastError = "Word 转 PDF 需要本机已安装 Microsoft Word 或 WPS Office";
                }
                else if (ext.Equals(".pdf", StringComparison.OrdinalIgnoreCase) && opt.Format == WinConvertFormat.DOCX)
                {
                    var dest = FileActions.UniquePath(dir, stem, "docx");
                    if (ConvertViaOfficeCom(src, dest, toPdf: false))
                        outputs.Add(dest);
                    else
                        lastError = "PDF 转 Word 需要本机已安装 Microsoft Word (2013+) 或 WPS Office";
                }
                else if (ImageExts.Contains(ext))
                {
                    if (opt.Format == WinConvertFormat.PDF)
                    {
                        var dest = FileActions.UniquePath(dir, stem, "pdf");
                        ConvertImageToPdf(src, dest, opt.Dpi, opt.Quality, opt.ScalePercent);
                        outputs.Add(dest);
                    }
                    else if (opt.Format is WinConvertFormat.PNG or WinConvertFormat.TIFF or WinConvertFormat.JPG)
                    {
                        var outExt = opt.Format.ToString().ToLowerInvariant();
                        var dest = FileActions.UniquePath(dir, $"{stem}_{(int)opt.Dpi}dpi", outExt);
                        ConvertImage(src, dest, opt);
                        outputs.Add(dest);
                    }
                }
            }
            catch (Exception ex)
            {
                lastError = $"{Path.GetFileName(src)}：{ex.Message}";
            }
        }

        return (outputs, outputs.Count == 0 ? (lastError ?? "未生成输出文件") : null);
    }

    private static void ConvertImage(string src, string dest, WinConvertOptions opt)
    {
        using var original = Image.FromFile(src);
        var scale = Math.Clamp(opt.ScalePercent, 25, 200) / 100.0;
        var w = Math.Max(1, (int)Math.Round(original.Width * scale));
        var h = Math.Max(1, (int)Math.Round(original.Height * scale));

        using var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        bmp.SetResolution(opt.Dpi, opt.Dpi);
        using (var g = Graphics.FromImage(bmp))
        {
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.SmoothingMode = SmoothingMode.HighQuality;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            if (opt.Format == WinConvertFormat.JPG)
                g.Clear(Color.White);
            g.DrawImage(original, 0, 0, w, h);
        }

        switch (opt.Format)
        {
            case WinConvertFormat.PNG:
                bmp.Save(dest, ImageFormat.Png);
                break;

            case WinConvertFormat.JPG:
                var jpgCodec = GetEncoder(ImageFormat.Jpeg)!;
                using (var ep = new EncoderParameters(1))
                {
                    ep.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, Math.Clamp(opt.Quality, 60, 100));
                    bmp.Save(dest, jpgCodec, ep);
                }
                break;

            case WinConvertFormat.TIFF:
                var tiffCodec = GetEncoder(ImageFormat.Tiff)!;
                using (var ep = new EncoderParameters(1))
                {
                    var comp = opt.TiffLzw ? EncoderValue.CompressionLZW : EncoderValue.CompressionNone;
                    ep.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Compression, (long)comp);
                    bmp.Save(dest, tiffCodec, ep);
                }
                break;
        }
    }

    /// <summary>
    /// Zero-dependency pure C# single-image PDF writer honoring exact physical DPI dimensions.
    /// </summary>
    private static void ConvertImageToPdf(string src, string dest, float dpi, long quality, int scalePercent)
    {
        using var original = Image.FromFile(src);
        var scale = Math.Clamp(scalePercent, 25, 200) / 100.0;
        var w = Math.Max(1, (int)Math.Round(original.Width * scale));
        var h = Math.Max(1, (int)Math.Round(original.Height * scale));

        byte[] jpegBytes;
        using (var bmp = new Bitmap(w, h, PixelFormat.Format24bppRgb))
        {
            using (var g = Graphics.FromImage(bmp))
            {
                g.Clear(Color.White);
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                g.DrawImage(original, 0, 0, w, h);
            }
            using var ms = new MemoryStream();
            var jpgCodec = GetEncoder(ImageFormat.Jpeg)!;
            using var ep = new EncoderParameters(1);
            ep.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, Math.Clamp(quality, 60, 100));
            bmp.Save(ms, jpgCodec, ep);
            jpegBytes = ms.ToArray();
        }

        double safeDpi = Math.Max(72.0, dpi);
        double pageW = w / safeDpi * 72.0;
        double pageH = h / safeDpi * 72.0;

        using var fs = File.Create(dest);
        var offsets = new List<long>();
        void WriteAscii(string s) => fs.Write(Encoding.ASCII.GetBytes(s));

        WriteAscii("%PDF-1.4\n");

        offsets.Add(fs.Position);
        WriteAscii("1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n");

        offsets.Add(fs.Position);
        WriteAscii("2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n");

        offsets.Add(fs.Position);
        WriteAscii($"3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {pageW:F2} {pageH:F2}] /Resources << /XObject << /Im0 4 0 R >> >> /Contents 5 0 R >>\nendobj\n");

        offsets.Add(fs.Position);
        WriteAscii($"4 0 obj\n<< /Type /XObject /Subtype /Image /Width {w} /Height {h} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length {jpegBytes.Length} >>\nstream\n");
        fs.Write(jpegBytes);
        WriteAscii("\nendstream\nendobj\n");

        var content = $"q\n{pageW:F2} 0 0 {pageH:F2} 0 0 cm\n/Im0 Do\nQ\n";
        offsets.Add(fs.Position);
        WriteAscii($"5 0 obj\n<< /Length {content.Length} >>\nstream\n{content}endstream\nendobj\n");

        var xrefPos = fs.Position;
        WriteAscii($"xref\n0 {offsets.Count + 1}\n0000000000 65535 f \n");
        foreach (var off in offsets)
            WriteAscii($"{off:D10} 00000 n \n");

        WriteAscii($"trailer\n<< /Size {offsets.Count + 1} /Root 1 0 R >>\nstartxref\n{xrefPos}\n%%EOF\n");
    }

    private static bool ConvertViaOfficeCom(string src, string dest, bool toPdf)
    {
        var progIds = new[] { "Word.Application", "Kwps.Application", "WPS.Application" };
        foreach (var progId in progIds)
        {
            var comType = Type.GetTypeFromProgID(progId);
            if (comType == null) continue;

            dynamic? app = null;
            dynamic? doc = null;
            try
            {
                app = Activator.CreateInstance(comType);
                if (app == null) continue;
                app.Visible = false;
                doc = app.Documents.Open(src, ReadOnly: true, ConfirmConversions: false);
                int formatCode = toPdf ? 17 : 16; // 17 = wdFormatPDF, 16 = wdFormatDocumentDefault (.docx)
                doc.SaveAs2(dest, formatCode);
                return File.Exists(dest);
            }
            catch
            {
                // try next installed office suite
            }
            finally
            {
                try { doc?.Close(false); } catch { }
                try { app?.Quit(false); } catch { }
            }
        }
        return false;
    }

    public static (List<string> outputs, long origBytes, long outBytes) CompressImages(
        IEnumerable<string> paths, int maxDimension, long quality, bool convertPngToJpg)
    {
        var outputs = new List<string>();
        long totalIn = 0;
        long totalOut = 0;

        foreach (var src in paths)
        {
            if (!File.Exists(src) || !ImageExts.Contains(Path.GetExtension(src))) continue;
            var inLen = new FileInfo(src).Length;
            using var original = Image.FromFile(src);

            int w = original.Width;
            int h = original.Height;
            if (maxDimension > 0 && Math.Max(w, h) > maxDimension)
            {
                double ratio = (double)maxDimension / Math.Max(w, h);
                w = Math.Max(1, (int)Math.Round(w * ratio));
                h = Math.Max(1, (int)Math.Round(h * ratio));
            }

            var ext = Path.GetExtension(src).ToLowerInvariant();
            bool useJpg = convertPngToJpg || ext is ".jpg" or ".jpeg";
            var outExt = useJpg ? "jpg" : "png";
            var dir = Path.GetDirectoryName(src) ?? "";
            var stem = Path.GetFileNameWithoutExtension(src);
            var dest = FileActions.UniquePath(dir, $"{stem}_瘦身", outExt);

            using var bmp = new Bitmap(w, h, useJpg ? PixelFormat.Format24bppRgb : PixelFormat.Format32bppArgb);
            bmp.SetResolution(original.HorizontalResolution, original.VerticalResolution);
            using (var g = Graphics.FromImage(bmp))
            {
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                g.SmoothingMode = SmoothingMode.HighQuality;
                if (useJpg) g.Clear(Color.White);
                g.DrawImage(original, 0, 0, w, h);
            }

            if (useJpg)
            {
                var codec = GetEncoder(ImageFormat.Jpeg)!;
                using var ep = new EncoderParameters(1);
                ep.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, Math.Clamp(quality, 50, 95));
                bmp.Save(dest, codec, ep);
            }
            else
            {
                bmp.Save(dest, ImageFormat.Png);
            }

            totalIn += inLen;
            totalOut += new FileInfo(dest).Length;
            outputs.Add(dest);
        }

        return (outputs, totalIn, totalOut);
    }

    private static ImageCodecInfo? GetEncoder(ImageFormat format) =>
        ImageCodecInfo.GetImageEncoders().FirstOrDefault(c => c.FormatID == format.Guid);
}
