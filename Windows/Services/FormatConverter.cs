using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO.Compression;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Text;
using System.Xml.Linq;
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
                    if (ConvertWordToPdfFree(src, dest))
                        outputs.Add(dest);
                    else
                        lastError = $"Word 转 PDF 失败：{Path.GetFileName(src)}";
                }
                else if (ext.Equals(".pdf", StringComparison.OrdinalIgnoreCase))
                {
                    if (opt.Format == WinConvertFormat.DOCX)
                    {
                        var dest = FileActions.UniquePath(dir, stem, "docx");
                        if (ConvertPdfToDocxFree(src, dest))
                            outputs.Add(dest);
                        else
                            lastError = $"PDF 转 Word 失败：{Path.GetFileName(src)}";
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

    // =========================================================================
    // FREE Word (.docx) -> PDF (No WPS VIP required!)
    // Priority: 1. LibreOffice -> 2. Microsoft Word -> 3. Built-in native .docx renderer
    // =========================================================================
    private static bool ConvertWordToPdfFree(string src, string dest)
    {
        if (TryConvertViaLibreOffice(src, dest, "pdf")) return true;
        if (ConvertViaMicrosoftWordOnly(src, dest, toPdf: true)) return true;
        if (src.EndsWith(".docx", StringComparison.OrdinalIgnoreCase))
            return ConvertDocxToPdfBuiltIn(src, dest);
        return false;
    }

    // =========================================================================
    // FREE PDF -> Word (.docx) (No WPS VIP required!)
    // Priority: 1. pdf2docx (editable text + images) -> 2. Microsoft Word -> 3. Built-in WinRT lossless-page .docx
    // =========================================================================
    private static bool ConvertPdfToDocxFree(string src, string dest)
    {
        if (TryConvertPdfToDocxViaPython(src, dest)) return true;
        if (ConvertViaMicrosoftWordOnly(src, dest, toPdf: false)) return true;
        return ConvertPdfToDocxBuiltIn(src, dest);
    }

    private static bool TryConvertPdfToDocxViaPython(string src, string dest)
    {
        var pythonCandidates = new[] { "python", "python3", "py" };
        const string script =
            "import sys, fitz\n" +
            "if not hasattr(fitz.Rect, 'get_area'): fitz.Rect.get_area = lambda self: abs(self)\n" +
            "from pdf2docx import Converter\n" +
            "cv = Converter(sys.argv[1])\n" +
            "try: cv.convert(sys.argv[2], start=0, end=None)\n" +
            "finally: cv.close()\n";

        foreach (var py in pythonCandidates)
        {
            try
            {
                var psi = new ProcessStartInfo(py)
                {
                    UseShellExecute = false,
                    CreateNoWindow = true,
                    RedirectStandardOutput = true,
                    RedirectStandardError = true,
                };
                psi.ArgumentList.Add("-c");
                psi.ArgumentList.Add(script);
                psi.ArgumentList.Add(src);
                psi.ArgumentList.Add(dest);

                using var proc = Process.Start(psi);
                if (proc == null) continue;
                proc.WaitForExit(120_000);
                if (proc.ExitCode == 0 && File.Exists(dest) && new FileInfo(dest).Length > 0)
                    return true;
            }
            catch { }
        }
        return false;
    }

    private static bool TryConvertViaLibreOffice(string src, string dest, string targetExt)
    {
        var candidates = new[]
        {
            @"C:\Program Files\LibreOffice\program\soffice.exe",
            @"C:\Program Files (x86)\LibreOffice\program\soffice.exe",
            "soffice.exe"
        };

        foreach (var exe in candidates)
        {
            if (exe.Contains('\\') && !File.Exists(exe)) continue;
            var tempOutDir = Path.Combine(Path.GetTempPath(), $"sr_lo_{Guid.NewGuid():N}");
            try
            {
                Directory.CreateDirectory(tempOutDir);
                var psi = new ProcessStartInfo(exe)
                {
                    UseShellExecute = false,
                    CreateNoWindow = true,
                };
                psi.ArgumentList.Add("--headless");
                psi.ArgumentList.Add("--convert-to");
                psi.ArgumentList.Add(targetExt);
                psi.ArgumentList.Add("--outdir");
                psi.ArgumentList.Add(tempOutDir);
                psi.ArgumentList.Add(src);

                using var proc = Process.Start(psi);
                if (proc == null) continue;
                proc.WaitForExit(90_000);
                var expected = Path.Combine(tempOutDir, Path.GetFileNameWithoutExtension(src) + "." + targetExt);
                if (proc.ExitCode == 0 && File.Exists(expected) && new FileInfo(expected).Length > 0)
                {
                    File.Move(expected, dest, overwrite: false);
                    return File.Exists(dest);
                }
            }
            catch { }
            finally
            {
                try { if (Directory.Exists(tempOutDir)) Directory.Delete(tempOutDir, recursive: true); } catch { }
            }
        }
        return false;
    }

    /// <summary>
    /// Uses ONLY Microsoft Word COM (never WPS, avoiding WPS VIP paywalls).
    /// </summary>
    private static bool ConvertViaMicrosoftWordOnly(string src, string dest, bool toPdf)
    {
        var comType = Type.GetTypeFromProgID("Word.Application");
        if (comType == null) return false;

        dynamic? app = null;
        dynamic? doc = null;
        try
        {
            app = Activator.CreateInstance(comType);
            if (app == null) return false;
            app.Visible = false;
            doc = app.Documents.Open(src, ReadOnly: true, ConfirmConversions: false);
            int formatCode = toPdf ? 17 : 16;
            doc.SaveAs2(dest, formatCode);
            return File.Exists(dest);
        }
        catch
        {
            return false;
        }
        finally
        {
            try { doc?.Close(false); } catch { }
            try { app?.Quit(false); } catch { }
        }
    }

    /// <summary>
    /// 100% Free built-in PDF -> .docx fallback (no WPS VIP, no Python, zero layout/image shift):
    /// Renders every PDF page crisply at 200 DPI via WinRT PdfDocument and packages a valid OpenXML .docx.
    /// </summary>
    private static bool ConvertPdfToDocxBuiltIn(string pdfPath, string destDocx)
    {
        var pageImages = Task.Run(async () =>
        {
            var list = new List<(byte[] png, int pxW, int pxH)>();
            var storageFile = await StorageFile.GetFileFromPathAsync(pdfPath);
            var pdfDoc = await PdfDocument.LoadFromFileAsync(storageFile);
            if (pdfDoc == null || pdfDoc.PageCount == 0) return list;

            const double dpi = 200.0;
            double scale = dpi / 96.0;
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
                using var ms = new MemoryStream();
                await ras.AsStreamForRead().CopyToAsync(ms);
                list.Add((ms.ToArray(), (int)renderOpts.DestinationWidth, (int)renderOpts.DestinationHeight));
            }
            return list;
        }).GetAwaiter().GetResult();

        if (pageImages.Count == 0) return false;

        if (File.Exists(destDocx)) File.Delete(destDocx);
        using var zip = ZipFile.Open(destDocx, ZipArchiveMode.Create);

        WriteZipText(zip, "[Content_Types].xml",
            "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>" +
            "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">" +
            "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>" +
            "<Default Extension=\"xml\" ContentType=\"application/xml\"/>" +
            "<Default Extension=\"png\" ContentType=\"image/png\"/>" +
            "<Override PartName=\"/word/document.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"/>" +
            "</Types>");

        WriteZipText(zip, "_rels/.rels",
            "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>" +
            "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">" +
            "<Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"word/document.xml\"/>" +
            "</Relationships>");

        var rels = new StringBuilder();
        rels.Append("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>");
        rels.Append("<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">");

        var body = new StringBuilder();
        body.Append("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>");
        body.Append("<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\" ");
        body.Append("xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" ");
        body.Append("xmlns:wp=\"http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing\" ");
        body.Append("xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\" ");
        body.Append("xmlns:pic=\"http://schemas.openxmlformats.org/drawingml/2006/picture\"><w:body>");

        // Fit inside A4 content area (~6.5 in = 5943600 EMU wide, ~9.5 in = 8686800 EMU tall)
        const long maxEmuW = 5_943_600;
        const long maxEmuH = 8_686_800;

        for (int i = 0; i < pageImages.Count; i++)
        {
            var (png, pxW, pxH) = pageImages[i];
            string mediaName = $"media/page{i + 1}.png";
            string rId = $"rId{i + 1}";

            var entry = zip.CreateEntry($"word/{mediaName}", CompressionLevel.Fastest);
            using (var es = entry.Open()) es.Write(png, 0, png.Length);

            rels.Append($"<Relationship Id=\"{rId}\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/image\" Target=\"{mediaName}\"/>");

            double scale = Math.Min((double)maxEmuW / pxW, (double)maxEmuH / pxH);
            long cx = Math.Max(1, (long)(pxW * scale));
            long cy = Math.Max(1, (long)(pxH * scale));

            if (i > 0)
                body.Append("<w:p><w:r><w:br w:type=\"page\"/></w:r></w:p>");

            body.Append($"<w:p><w:r><w:drawing><wp:inline><wp:extent cx=\"{cx}\" cy=\"{cy}\"/>");
            body.Append($"<wp:docPr id=\"{i + 1}\" name=\"Page {i + 1}\"/>");
            body.Append("<a:graphic><a:graphicData uri=\"http://schemas.openxmlformats.org/drawingml/2006/picture\">");
            body.Append($"<pic:pic><pic:nvPicPr><pic:cNvPr id=\"{i + 1}\" name=\"page{i + 1}.png\"/><pic:cNvPicPr/></pic:nvPicPr>");
            body.Append($"<pic:blipFill><a:blip r:embed=\"{rId}\"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>");
            body.Append($"<pic:spPr><a:xfrm><a:off x=\"0\" y=\"0\"/><a:ext cx=\"{cx}\" cy=\"{cy}\"/></a:xfrm><a:prstGeom prst=\"rect\"><a:avLst/></a:prstGeom></pic:spPr>");
            body.Append("</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>");
        }

        body.Append("<w:sectPr><w:pgSz w:w=\"11906\" w:h=\"16838\"/><w:pgMar w:top=\"720\" w:right=\"720\" w:bottom=\"720\" w:left=\"720\"/></w:sectPr>");
        body.Append("</w:body></w:document>");
        rels.Append("</Relationships>");

        WriteZipText(zip, "word/_rels/document.xml.rels", rels.ToString());
        WriteZipText(zip, "word/document.xml", body.ToString());

        return File.Exists(destDocx);
    }

    private static void WriteZipText(ZipArchive zip, string path, string content)
    {
        var entry = zip.CreateEntry(path, CompressionLevel.Optimal);
        using var sw = new StreamWriter(entry.Open(), new UTF8Encoding(false));
        sw.Write(content);
    }

    /// <summary>
    /// 100% Free built-in .docx -> PDF fallback (parses word/document.xml text + word/media images into A4 pages).
    /// </summary>
    private static bool ConvertDocxToPdfBuiltIn(string docxPath, string destPdf)
    {
        var paragraphs = new List<string>();
        var embeddedImages = new List<byte[]>();

        using (var zip = ZipFile.OpenRead(docxPath))
        {
            var docEntry = zip.GetEntry("word/document.xml");
            if (docEntry != null)
            {
                using var stream = docEntry.Open();
                var xdoc = XDocument.Load(stream);
                XNamespace w = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
                foreach (var p in xdoc.Descendants(w + "p"))
                {
                    var text = string.Concat(p.Descendants(w + "t").Select(t => t.Value));
                    paragraphs.Add(text);
                }
            }
            foreach (var entry in zip.Entries.Where(e => e.FullName.StartsWith("word/media/", StringComparison.OrdinalIgnoreCase)))
            {
                using var ms = new MemoryStream();
                using var es = entry.Open();
                es.CopyTo(ms);
                embeddedImages.Add(ms.ToArray());
            }
        }

        // Render A4 pages at 150 DPI (1240 x 1754 px)
        const int pageW = 1240;
        const int pageH = 1754;
        const int margin = 100;
        var tempFiles = new List<string>();

        try
        {
            using var font = new Font("Microsoft YaHei UI", 14f, FontStyle.Regular, GraphicsUnit.Point);
            var lineH = (int)Math.Ceiling(font.GetHeight(150f)) + 8;
            var contentRectW = pageW - margin * 2;

            Bitmap? currentBmp = null;
            Graphics? g = null;
            int y = margin;

            void NewPage()
            {
                if (currentBmp != null)
                {
                    g?.Dispose();
                    var tmp = Path.Combine(Path.GetTempPath(), $"sr_docx_p_{Guid.NewGuid():N}.png");
                    currentBmp.Save(tmp, ImageFormat.Png);
                    tempFiles.Add(tmp);
                    currentBmp.Dispose();
                }
                currentBmp = new Bitmap(pageW, pageH, PixelFormat.Format24bppRgb);
                currentBmp.SetResolution(150, 150);
                g = Graphics.FromImage(currentBmp);
                g.Clear(Color.White);
                g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
                y = margin;
            }

            NewPage();

            foreach (var para in paragraphs)
            {
                if (string.IsNullOrWhiteSpace(para))
                {
                    y += lineH / 2;
                    if (y > pageH - margin) NewPage();
                    continue;
                }
                var measured = g!.MeasureString(para, font, contentRectW);
                int h = (int)Math.Ceiling(measured.Height) + 6;
                if (y + h > pageH - margin) NewPage();
                g!.DrawString(para, font, Brushes.Black, new RectangleF(margin, y, contentRectW, h));
                y += h;
            }

            foreach (var imgBytes in embeddedImages)
            {
                try
                {
                    using var ms = new MemoryStream(imgBytes);
                    using var img = Image.FromStream(ms);
                    double ratio = Math.Min((double)contentRectW / img.Width, (double)(pageH - margin * 2) / img.Height);
                    if (ratio > 1.0) ratio = 1.0;
                    int dw = Math.Max(1, (int)(img.Width * ratio));
                    int dh = Math.Max(1, (int)(img.Height * ratio));
                    if (y + dh > pageH - margin) NewPage();
                    g!.DrawImage(img, margin, y, dw, dh);
                    y += dh + 16;
                }
                catch { }
            }

            if (currentBmp != null)
            {
                g?.Dispose();
                var tmp = Path.Combine(Path.GetTempPath(), $"sr_docx_p_{Guid.NewGuid():N}.png");
                currentBmp.Save(tmp, ImageFormat.Png);
                tempFiles.Add(tmp);
                currentBmp.Dispose();
            }

            if (tempFiles.Count == 0) return false;
            ConvertImagesToPdf(tempFiles, destPdf, 150f, 92, 100);
            return File.Exists(destPdf);
        }
        finally
        {
            foreach (var f in tempFiles)
                try { File.Delete(f); } catch { }
        }
    }

    /// <summary>
    /// Native Windows 10/11 WinRT PDF renderer (Windows.Data.Pdf) -> PNG / TIFF (LZW) / JPG at exact DPI.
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
            double scale = Math.Max(72.0, opt.Dpi) / 96.0;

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

        offsets.Add(fs.Position);
        WriteAscii("1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n");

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
