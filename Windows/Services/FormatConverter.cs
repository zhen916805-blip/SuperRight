using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Text;
using Windows.Data.Pdf;
using Windows.Storage;
using Windows.Storage.Streams;

namespace SuperRight.Services;

public enum WinConvertFormat { PNG, TIFF, JPG, PDF, DOCX }

public sealed class WinConvertOptions
{
    public WinConvertFormat Format { get; set; } = WinConvertFormat.PNG;
    public float Dpi { get; set; } = 300f;
    public long Quality { get; set; } = 95;
    public bool TiffLzw { get; set; } = true;
    public int ScalePercent { get; set; } = 100;
    public bool MergeImagesToSinglePdf { get; set; } = true;
}

public static class FormatConverter
{
    private static readonly HashSet<string> ImageExts = new(StringComparer.OrdinalIgnoreCase)
        { ".png", ".jpg", ".jpeg", ".tif", ".tiff", ".bmp", ".gif" };
    private static readonly HashSet<string> WordExts = new(StringComparer.OrdinalIgnoreCase)
        { ".docx", ".doc", ".rtf" };

    public static (List<string> outputs, string? error) ConvertFiles(IEnumerable<string> paths, WinConvertOptions opt)
    {
        var list = paths.Where(File.Exists).ToList();
        var outputs = new List<string>();
        string? lastError = null;

        if (list.Count == 0)
            return (outputs, "未找到可转换的文件");

        // Multi-image -> single multi-page PDF
        if (opt.Format == WinConvertFormat.PDF && opt.MergeImagesToSinglePdf && list.Count > 1 &&
            list.All(p => ImageExts.Contains(Path.GetExtension(p))))
        {
            try
            {
                var dir = Path.GetDirectoryName(list[0]) ?? "";
                var stem = Path.GetFileNameWithoutExtension(list[0]) + "_合并";
                var dest = FileActions.UniquePath(dir, stem, "pdf");
                ConvertImagesToPdf(list, dest, opt.Dpi, opt.Quality, opt.ScalePercent);
                return ([dest], null);
            }
            catch (Exception ex)
            {
                return ([], $"合并 PDF 失败：{ex.Message}");
            }
        }

        foreach (var src in list)
        {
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
                else if (ext.Equals(".pdf", StringComparison.OrdinalIgnoreCase))
                {
                    if (opt.Format == WinConvertFormat.DOCX)
                    {
                        var dest = FileActions.UniquePath(dir, stem, "docx");
                        if (ConvertViaOfficeCom(src, dest, toPdf: false))
                            outputs.Add(dest);
                        else
                            lastError = "PDF 转 Word 需要本机已安装 Microsoft Word (2013+) 或 WPS Office";
                    }
                    else if (opt.Format is WinConvertFormat.PNG or WinConvertFormat.TIFF or WinConvertFormat.JPG)
                    {
                        var rendered = RenderPdfToImages(src, dir, stem, opt);
                        if (rendered.Count > 0)
                            outputs.AddRange(rendered);
                        else
                            lastError = $"PDF 渲染失败：{Path.GetFileName(src)}";
                    }
                }
                else if (ImageExts.Contains(ext))
                {
                    if (opt.Format == WinConvertFormat.PDF)
                    {
                        var dest = FileActions.UniquePath(dir, stem, "pdf");
                        ConvertImagesToPdf([src], dest, opt.Dpi, opt.Quality, opt.ScalePercent);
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

    /// <summary>
    /// Native Windows 10/11 WinRT PDF renderer (Windows.Data.Pdf) -> PNG / TIFF (LZW) / JPG at exact DPI.
    /// Zero external dependencies, zero extra bundle bloat.
    /// </summary>
    private static List<string> RenderPdfToImages(string pdfPath, string dir, string stem, WinConvertOptions opt)
    {
        return Task.Run(async () =>
        {
            var results = new List<string>();
            var storageFile = await StorageFile.GetFileFromPathAsync(pdfPath);
            var pdfDoc = await PdfDocument.LoadFromFileAsync(storageFile);
            if (pdfDoc == null || pdfDoc.PageCount == 0) return results;

            var outExt = opt.Format.ToString().ToLowerInvariant();
            double scale = Math.Max(72.0, opt.Dpi) / 96.0; // WinRT PDF page size is in 96-DPI DIPs

            for (uint i = 0; i < pdfDoc.PageCount; i++)
            {
                using var page = pdfDoc.GetPage(i);
                var renderOpts = new PdfPageRenderOptions
                {
                    DestinationWidth = Math.Max(1u, (uint)Math.Round(page.Size.Width * scale)),
                    DestinationHeight = Math.Max(1u, (uint)Math.Round(page.Size.Height * scale)),
                    BackgroundColor = Windows.UI.Color.FromArgb(255, 255, 255, 255),
                };

                using var ras = new InMemoryRandomAccessStream();
                await page.RenderToStreamAsync(ras, renderOpts);
                ras.Seek(0);

                using var netStream = ras.AsStreamForRead();
                using var rawBmp = new Bitmap(netStream);
                using var finalBmp = new Bitmap(rawBmp.Width, rawBmp.Height, PixelFormat.Format32bppArgb);
                finalBmp.SetResolution(opt.Dpi, opt.Dpi);
                using (var g = Graphics.FromImage(finalBmp))
                {
                    g.Clear(Color.White);
                    g.DrawImage(rawBmp, 0, 0, rawBmp.Width, rawBmp.Height);
                }

                var pageSuffix = pdfDoc.PageCount > 1 ? $"_p{i + 1}" : "";
                var dest = FileActions.UniquePath(dir, $"{stem}{pageSuffix}_{(int)opt.Dpi}dpi", outExt);
                SaveBitmapWithOptions(finalBmp, dest, opt);
                results.Add(dest);
            }
            return results;
        }).GetAwaiter().GetResult();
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

        SaveBitmapWithOptions(bmp, dest, opt);
    }

    private static void SaveBitmapWithOptions(Bitmap bmp, string dest, WinConvertOptions opt)
    {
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
    /// Zero-dependency pure C# single or multi-page PDF writer honoring exact physical DPI dimensions.
    /// </summary>
    private static void ConvertImagesToPdf(List<string> sources, string dest, float dpi, long quality, int scalePercent)
    {
        var pages = new List<(int w, int h, double pageW, double pageH, byte[] jpeg)>();
        var scale = Math.Clamp(scalePercent, 25, 200) / 100.0;
        double safeDpi = Math.Max(72.0, dpi);
        var jpgCodec = GetEncoder(ImageFormat.Jpeg)!;

        foreach (var src in sources)
        {
            using var original = Image.FromFile(src);
            var w = Math.Max(1, (int)Math.Round(original.Width * scale));
            var h = Math.Max(1, (int)Math.Round(original.Height * scale));
            using var bmp = new Bitmap(w, h, PixelFormat.Format24bppRgb);
            using (var g = Graphics.FromImage(bmp))
            {
                g.Clear(Color.White);
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                g.DrawImage(original, 0, 0, w, h);
            }
            using var ms = new MemoryStream();
            using (var ep = new EncoderParameters(1))
            {
                ep.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, Math.Clamp(quality, 60, 100));
                bmp.Save(ms, jpgCodec, ep);
            }
            pages.Add((w, h, w / safeDpi * 72.0, h / safeDpi * 72.0, ms.ToArray()));
        }

        if (pages.Count == 0) return;

        using var fs = File.Create(dest);
        var offsets = new List<long>();
        void WriteAscii(string s) => fs.Write(Encoding.ASCII.GetBytes(s));

        WriteAscii("%PDF-1.4\n");

        // Obj 1: Catalog
        offsets.Add(fs.Position);
        WriteAscii("1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n");

        // Obj 2: Pages (kids are 3, 6, 9, ...)
        var kidRefs = string.Join(" ", Enumerable.Range(0, pages.Count).Select(i => $"{3 + i * 3} 0 R"));
        offsets.Add(fs.Position);
        WriteAscii($"2 0 obj\n<< /Type /Pages /Kids [{kidRefs}] /Count {pages.Count} >>\nendobj\n");

        for (int i = 0; i < pages.Count; i++)
        {
            var p = pages[i];
            int pageObj = 3 + i * 3;
            int imgObj = pageObj + 1;
            int contentObj = pageObj + 2;

            offsets.Add(fs.Position);
            WriteAscii($"{pageObj} 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {p.pageW:F2} {p.pageH:F2}] /Resources << /XObject << /Im0 {imgObj} 0 R >> >> /Contents {contentObj} 0 R >>\nendobj\n");

            offsets.Add(fs.Position);
            WriteAscii($"{imgObj} 0 obj\n<< /Type /XObject /Subtype /Image /Width {p.w} /Height {p.h} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length {p.jpeg.Length} >>\nstream\n");
            fs.Write(p.jpeg);
            WriteAscii("\nendstream\nendobj\n");

            var content = $"q\n{p.pageW:F2} 0 0 {p.pageH:F2} 0 0 cm\n/Im0 Do\nQ\n";
            offsets.Add(fs.Position);
            WriteAscii($"{contentObj} 0 obj\n<< /Length {content.Length} >>\nstream\n{content}endstream\nendobj\n");
        }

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
