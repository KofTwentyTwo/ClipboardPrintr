/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using System.Globalization;
using System.Net;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using ClipboardPrintr.Core.Clipboard;


namespace ClipboardPrintr.Core.Formatting;

/// <summary>
/// Renders classified clipboard content into self-contained, print-ready HTML/CSS documents
/// with safe sanitization, dark-mode ink normalization, Markdown rendering, syntax highlighting,
/// JSON pretty-printing, TSV/CSV tables, and image layouts.
/// </summary>
public static partial class PrintDocumentFormatter
{
   /// <summary>Indented JSON serialization options used when pretty-printing clipboard JSON.</summary>
   private static readonly JsonWriterOptions s_prettyJsonOptions = new() { Indented = true };



   /// <summary>Returns whether <paramref name="snapshot"/> should print in landscape orientation.</summary>
   public static bool ShouldUseLandscape(ClipboardSnapshot snapshot, PrintFormattingOptions options)
   {
      ArgumentNullException.ThrowIfNull(snapshot);
      ArgumentNullException.ThrowIfNull(options);
      return options.Orientation switch
      {
         PageOrientationPreference.Landscape => true,
         PageOrientationPreference.Portrait => false,
         _ => snapshot.HasLandscapeImage,
      };
   }



   /// <summary>Formats <paramref name="snapshot"/> into a complete, standalone HTML document.</summary>
   public static string FormatHtmlDocument(ClipboardSnapshot snapshot, PrintFormattingOptions options, DateTimeOffset? printedAt = null)
   {
      ArgumentNullException.ThrowIfNull(snapshot);
      ArgumentNullException.ThrowIfNull(options);

      PrintFormattingOptions safeOptions = options.Clone();
      safeOptions.Sanitize();

      string orientationCss = ShouldUseLandscape(snapshot, safeOptions) ? "landscape" : "portrait";
      string bodyHtml = RenderBodyHtml(snapshot, safeOptions);
      string timestamp = (printedAt ?? DateTimeOffset.Now).ToString("yyyy-MM-dd HH:mm", CultureInfo.InvariantCulture);

      var doc = new StringBuilder(4096);
      doc.AppendLine("<!DOCTYPE html>");
      doc.AppendLine("<html lang=\"en\">");
      doc.AppendLine("<head>");
      doc.AppendLine("<meta charset=\"utf-8\" />");
      doc.Append("<title>").Append(WebUtility.HtmlEncode(snapshot.Title)).AppendLine("</title>");
      AppendDocumentStyles(doc, safeOptions, orientationCss);
      doc.AppendLine("</head>");
      doc.AppendLine("<body>");
      if(safeOptions.ShowHeader && !snapshot.IsEmpty)
      {
         doc.Append("<header class=\"doc-header\"><span class=\"doc-title\">")
            .Append(WebUtility.HtmlEncode(snapshot.Title))
            .Append("</span><span>")
            .Append(WebUtility.HtmlEncode(snapshot.DisplayBadge))
            .Append(" · ")
            .Append(WebUtility.HtmlEncode(timestamp))
            .AppendLine("</span></header>");
      }

      doc.AppendLine(bodyHtml);
      doc.AppendLine("</body>");
      doc.AppendLine("</html>");
      return doc.ToString();
   }



   /// <summary>Pretty-prints valid JSON with 2-space indentation, returning the original text on failure.</summary>
   public static string PrettyPrintJsonIfPossible(string text)
   {
      ArgumentNullException.ThrowIfNull(text);
      try
      {
         using var document = JsonDocument.Parse(text);
         using var stream = new MemoryStream();
         using(var writer = new Utf8JsonWriter(stream, s_prettyJsonOptions))
         {
            document.RootElement.WriteTo(writer);
         }

         return Encoding.UTF8.GetString(stream.ToArray());
      }
      catch(JsonException)
      {
         return text;
      }
   }



   /// <summary>Strips executable scripts, inline event handlers, and unsafe URLs from clipboard HTML.</summary>
   public static string SanitizeClipboardHtml(string rawHtml)
   {
      ArgumentNullException.ThrowIfNull(rawHtml);
      string cleaned = ScriptBlockRegex().Replace(rawHtml, string.Empty);
      cleaned = IframeBlockRegex().Replace(cleaned, string.Empty);
      cleaned = EventHandlerAttrRegex().Replace(cleaned, string.Empty);
      cleaned = JavascriptHrefRegex().Replace(cleaned, " href=\"#\"");
      return cleaned;
   }



   /// <summary>Appends the embedded print stylesheet matching the active formatting options.</summary>
   private static void AppendDocumentStyles(StringBuilder doc, PrintFormattingOptions safeOptions, string orientationCss)
   {
      string fontFamily = safeOptions.TextStyle switch
      {
         TextFormattingStyle.Editorial => "'Georgia', 'Cambria', 'Times New Roman', serif",
         TextFormattingStyle.Code => "'Cascadia Mono', 'Consolas', 'Courier New', monospace",
         _ => "'Segoe UI Variable Text', 'Segoe UI', system-ui, sans-serif",
      };
      double bodyPt = safeOptions.TextStyle == TextFormattingStyle.Compact
         ? Math.Max(9.0, safeOptions.BodyPointSize - 1.5)
         : safeOptions.BodyPointSize;
      double codePt = safeOptions.TextStyle == TextFormattingStyle.Compact
         ? Math.Max(8.0, safeOptions.CodePointSize - 1.0)
         : safeOptions.CodePointSize;
      double lineHeight = safeOptions.TextStyle == TextFormattingStyle.Compact ? 1.22 : 1.45;
      string marginCss = string.Create(CultureInfo.InvariantCulture, $"{safeOptions.MarginInches:0.##}in");
      string footerRule = safeOptions.ShowPageNumbers
         ? "@bottom-right { content: counter(page) \" / \" counter(pages); font-size: 8.5pt; color: #5c6370; }"
         : string.Empty;

      doc.AppendLine("<style>");
      doc.Append("@page { size: ").Append(orientationCss).Append("; margin: ").Append(marginCss).Append(';').Append(footerRule).AppendLine(" }");
      doc.Append("body { margin: 0; color: #191c22; background: #ffffff; font-family: ").Append(fontFamily)
         .Append("; font-size: ").Append(string.Create(CultureInfo.InvariantCulture, $"{bodyPt:0.#}pt"))
         .Append("; line-height: ").Append(string.Create(CultureInfo.InvariantCulture, $"{lineHeight:0.##}")).AppendLine("; }");
      doc.AppendLine(".doc-header { display: flex; justify-content: space-between; align-items: baseline; border-bottom: 1px solid #d5dae2; padding-bottom: 6pt; margin-bottom: 14pt; color: #4c5564; font-size: 8.5pt; }");
      doc.AppendLine(".doc-title { font-weight: 600; color: #1f2530; }");
      doc.AppendLine(".prose { white-space: pre-wrap; overflow-wrap: anywhere; }");
      doc.Append("pre.code-block { background: #f4f6f9; border: 1px solid #dfe4ec; border-radius: 4pt; padding: 10pt; font-family: 'Cascadia Mono', 'Consolas', monospace; font-size: ")
         .Append(string.Create(CultureInfo.InvariantCulture, $"{codePt:0.#}pt"))
         .AppendLine("; line-height: 1.32; white-space: pre-wrap; overflow-wrap: anywhere; }");
      doc.AppendLine(".line-num { color: #8a94a6; user-select: none; }");
      doc.AppendLine(".tok-keyword { color: #8f1f85; font-weight: 600; } .tok-string { color: #b8211f; } .tok-number { color: #144dad; }");
      doc.AppendLine(".tok-comment { color: #5c7061; font-style: italic; } .tok-type { color: #126b78; } .tok-key { color: #1c478f; font-weight: 600; }");
      doc.AppendLine("h1 { font-size: 1.75em; margin: 0 0 8pt 0; } h2 { font-size: 1.42em; margin: 14pt 0 6pt 0; } h3 { font-size: 1.22em; margin: 12pt 0 4pt 0; }");
      doc.AppendLine("blockquote { border-left: 3pt solid #c4ccd8; margin: 8pt 0; padding: 2pt 0 2pt 10pt; color: #475060; }");
      doc.AppendLine("code.inline { background: #f1f3f7; padding: 1pt 3pt; border-radius: 2pt; font-family: 'Cascadia Mono', 'Consolas', monospace; font-size: 0.92em; }");
      doc.AppendLine("table.data-table { border-collapse: collapse; width: 100%; margin: 8pt 0; font-size: 0.95em; }");
      doc.AppendLine("table.data-table th, table.data-table td { border: 1px solid #cfd6e0; padding: 5pt 7pt; text-align: left; vertical-align: top; }");
      doc.AppendLine("table.data-table th { background: #edf1f7; font-weight: 600; }");
      doc.AppendLine(".url-card { border: 1px solid #d5dae2; border-radius: 6pt; padding: 12pt; background: #f8fafe; } .url-link { color: #1d4ed8; font-weight: 600; word-break: break-all; }");
      doc.AppendLine(".image-page { page-break-after: always; text-align: center; } .image-page:last-child { page-break-after: auto; }");
      doc.AppendLine(".image-fit { max-width: 100%; max-height: 92vh; object-fit: contain; } .image-fill { width: 100%; height: 92vh; object-fit: cover; } .image-actual { max-width: none; }");
      doc.AppendLine(".image-border { border: 1px solid #cfd6e0; padding: 2pt; } .ink-normalized, .ink-normalized * { color: #191c22 !important; background-color: transparent !important; }");
      doc.AppendLine("</style>");
   }



   /// <summary>Dispatches HTML body rendering according to content kind and formatting style.</summary>
   private static string RenderBodyHtml(ClipboardSnapshot snapshot, PrintFormattingOptions options)
   {
      if(snapshot.IsEmpty)
      {
         return "<p class=\"prose\">Clipboard is empty.</p>";
      }

      if(snapshot.Kind == ClipboardContentKind.Image && snapshot.ImageDataUris is { Count: > 0 })
      {
         return RenderImagesHtml(snapshot.ImageDataUris, options);
      }

      if(snapshot.Kind == ClipboardContentKind.FileList && snapshot.FilePaths is { Count: > 0 })
      {
         return RenderFileListHtml(snapshot.FilePaths);
      }

      if(snapshot.Kind == ClipboardContentKind.Html && !string.IsNullOrEmpty(snapshot.RawHtml))
      {
         if(options.TextStyle == TextFormattingStyle.Code && !string.IsNullOrEmpty(snapshot.Text))
         {
            return RenderCodeHtml(snapshot.Text, null, options.ShowCodeLineNumbers);
         }

         string safeHtml = SanitizeClipboardHtml(snapshot.RawHtml);
         string wrapperClass = options.NormalizeDarkColors ? "ink-normalized" : "html-raw";
         return $"<div class=\"{wrapperClass}\">{safeHtml}</div>";
      }

      return RenderTextBodyHtml(snapshot, options);
   }



   /// <summary>Renders text-based snapshots according to formatting style and detected kind.</summary>
   private static string RenderTextBodyHtml(ClipboardSnapshot snapshot, PrintFormattingOptions options)
   {
      string text = (snapshot.Text ?? string.Empty)
         .Replace("\r\n", "\n", StringComparison.Ordinal)
         .Replace('\r', '\n');

      if(options.TextStyle == TextFormattingStyle.Code)
      {
         string? lang = snapshot.Kind == ClipboardContentKind.Json ? "JSON" : snapshot.Language;
         string effective = snapshot.Kind == ClipboardContentKind.Json && options.PrettyPrintJson
            ? PrettyPrintJsonIfPossible(text)
            : text;
         return RenderCodeHtml(effective, lang, options.ShowCodeLineNumbers);
      }

      if(options.TextStyle == TextFormattingStyle.Auto)
      {
         return snapshot.Kind switch
         {
            ClipboardContentKind.Json => RenderCodeHtml(
               options.PrettyPrintJson ? PrettyPrintJsonIfPossible(text) : text,
               "JSON",
               options.ShowCodeLineNumbers),
            ClipboardContentKind.Code => RenderCodeHtml(text, snapshot.Language, options.ShowCodeLineNumbers),
            ClipboardContentKind.Markdown when options.RenderMarkdown => RenderMarkdownHtml(text, options.ShowCodeLineNumbers),
            ClipboardContentKind.Tabular => RenderTabularHtml(text),
            ClipboardContentKind.Url => RenderUrlHtml(text.Trim()),
            _ => RenderProseHtml(text),
         };
      }

      return options.RenderMarkdown && snapshot.Kind == ClipboardContentKind.Markdown
         ? RenderMarkdownHtml(text, options.ShowCodeLineNumbers)
         : RenderProseHtml(text);
   }



   /// <summary>Renders plain prose with safe HTML escaping.</summary>
   private static string RenderProseHtml(string text) =>
      $"<div class=\"prose\">{WebUtility.HtmlEncode(text)}</div>";



   /// <summary>Renders syntax-highlighted code with optional right-aligned line numbers.</summary>
   private static string RenderCodeHtml(string code, string? language, bool showLineNumbers)
   {
      if(!showLineNumbers)
      {
         return $"<pre class=\"code-block\">{SyntaxHighlighter.HighlightToHtml(code, language)}</pre>";
      }

      string[] lines = code.Split('\n');
      int width = Math.Max(2, lines.Length.ToString(CultureInfo.InvariantCulture).Length);
      var builder = new StringBuilder(code.Length * 2);
      builder.Append("<pre class=\"code-block\">");
      for(int index = 0; index < lines.Length; index++)
      {
         string number = (index + 1).ToString(CultureInfo.InvariantCulture).PadLeft(width);
         builder.Append("<span class=\"line-num\">").Append(number).Append("  </span>");
         builder.Append(SyntaxHighlighter.HighlightToHtml(lines[index], language));
         if(index + 1 < lines.Length)
         {
            builder.Append('\n');
         }
      }

      builder.Append("</pre>");
      return builder.ToString();
   }



   /// <summary>Renders Markdown headings, fenced code, pipe tables, blockquotes, lists, and inline formatting.</summary>
   private static string RenderMarkdownHtml(string markdown, bool showCodeLineNumbers)
   {
      string[] lines = markdown.Split('\n');
      var output = new StringBuilder(markdown.Length * 2);
      int index = 0;

      while(index < lines.Length)
      {
         string trimmed = lines[index].Trim();
         if(trimmed.Length == 0)
         {
            index++;
            continue;
         }

         if(trimmed.StartsWith("```", StringComparison.Ordinal))
         {
            index = AppendFencedCodeBlock(output, lines, index, showCodeLineNumbers);
            continue;
         }

         Match heading = MarkdownHeadingRegex().Match(trimmed);
         if(heading.Success)
         {
            int level = heading.Groups["hashes"].Value.Length;
            output.Append("<h").Append(level).Append('>').Append(RenderInlineMarkdown(heading.Groups["text"].Value)).Append("</h").Append(level).AppendLine(">");
            index++;
            continue;
         }

         if(trimmed.StartsWith("> ", StringComparison.Ordinal))
         {
            index = AppendBlockquote(output, lines, index);
            continue;
         }

         if(index + 1 < lines.Length
            && trimmed.Contains('|', StringComparison.Ordinal)
            && MarkdownPipeSeparatorRegex().IsMatch(lines[index + 1].Trim()))
         {
            index = AppendMarkdownTable(output, lines, index);
            continue;
         }

         if(BulletListRegex().IsMatch(trimmed))
         {
            index = AppendMarkdownList(output, lines, index, BulletListRegex(), "ul");
            continue;
         }

         if(OrderedListRegex().IsMatch(trimmed))
         {
            index = AppendMarkdownList(output, lines, index, OrderedListRegex(), "ol");
            continue;
         }

         output.Append("<p>").Append(RenderInlineMarkdown(trimmed)).AppendLine("</p>");
         index++;
      }

      return output.ToString();
   }



   /// <summary>Appends a fenced Markdown code block and returns the next line index.</summary>
   private static int AppendFencedCodeBlock(StringBuilder output, string[] lines, int index, bool showCodeLineNumbers)
   {
      string trimmed = lines[index].Trim();
      string? lang = trimmed.Length > 3 ? trimmed[3..].Trim() : null;
      index++;
      var codeLines = new List<string>();
      while(index < lines.Length && !lines[index].Trim().StartsWith("```", StringComparison.Ordinal))
      {
         codeLines.Add(lines[index]);
         index++;
      }

      if(index < lines.Length)
      {
         index++;
      }

      output.AppendLine(RenderCodeHtml(string.Join('\n', codeLines), string.IsNullOrEmpty(lang) ? null : lang, showCodeLineNumbers));
      return index;
   }



   /// <summary>Appends consecutive Markdown blockquote lines and returns the next line index.</summary>
   private static int AppendBlockquote(StringBuilder output, string[] lines, int index)
   {
      var quoteLines = new List<string>();
      while(index < lines.Length && lines[index].TrimStart().StartsWith("> ", StringComparison.Ordinal))
      {
         quoteLines.Add(RenderInlineMarkdown(lines[index].TrimStart()[2..]));
         index++;
      }

      output.Append("<blockquote>").Append(string.Join("<br />", quoteLines)).AppendLine("</blockquote>");
      return index;
   }



   /// <summary>Appends a Markdown pipe table and returns the next line index.</summary>
   private static int AppendMarkdownTable(StringBuilder output, string[] lines, int index)
   {
      string[] headers = SplitPipeRow(lines[index].Trim());
      index += 2;
      var rows = new List<string[]>();
      while(index < lines.Length && lines[index].Trim().Contains('|', StringComparison.Ordinal))
      {
         rows.Add(SplitPipeRow(lines[index].Trim()));
         index++;
      }

      output.AppendLine(RenderTableHtml(headers, rows, inlineMarkdown: true));
      return index;
   }



   /// <summary>Appends an ordered or unordered Markdown list and returns the next line index.</summary>
   private static int AppendMarkdownList(StringBuilder output, string[] lines, int index, Regex markerRegex, string tag)
   {
      output.Append('<').Append(tag).AppendLine(">");
      while(index < lines.Length && markerRegex.IsMatch(lines[index].Trim()))
      {
         string item = markerRegex.Replace(lines[index].Trim(), string.Empty);
         output.Append("<li>").Append(RenderInlineMarkdown(item)).AppendLine("</li>");
         index++;
      }

      output.Append("</").Append(tag).AppendLine(">");
      return index;
   }



   /// <summary>Applies inline bold, italic, inline code, and safe HTTP/HTTPS links to an escaped Markdown line.</summary>
   private static string RenderInlineMarkdown(string text)
   {
      string encoded = WebUtility.HtmlEncode(text);
      encoded = InlineCodeSpanRegex().Replace(encoded, "<code class=\"inline\">${code}</code>");
      encoded = BoldSpanRegex().Replace(encoded, "<strong>${bold}</strong>");
      encoded = ItalicSpanRegex().Replace(encoded, "<em>${italic}</em>");
      encoded = SafeLinkRegex().Replace(encoded, "<a href=\"${url}\">${label}</a>");
      return encoded;
   }



   /// <summary>Splits a Markdown pipe table row into trimmed cell texts.</summary>
   private static string[] SplitPipeRow(string row)
   {
      string trimmed = row.Trim().Trim('|');
      return trimmed.Split('|').Select(cell => cell.Trim()).ToArray();
   }



   /// <summary>Renders TSV or CSV tabular text as a bordered HTML table.</summary>
   private static string RenderTabularHtml(string text)
   {
      string[] lines = text.Split('\n').Where(line => !string.IsNullOrWhiteSpace(line)).ToArray();
      if(lines.Length == 0)
      {
         return string.Empty;
      }

      char delimiter = lines[0].Contains('\t', StringComparison.Ordinal) ? '\t' : ',';
      string[] headers = lines[0].Split(delimiter).Select(cell => cell.Trim()).ToArray();
      var rows = lines.Skip(1).Select(line => line.Split(delimiter).Select(cell => cell.Trim()).ToArray()).ToList();
      return RenderTableHtml(headers, rows, inlineMarkdown: false);
   }



   /// <summary>Builds a styled HTML table from header and body cell rows.</summary>
   private static string RenderTableHtml(string[] headers, List<string[]> rows, bool inlineMarkdown)
   {
      var builder = new StringBuilder(512);
      builder.AppendLine("<table class=\"data-table\"><thead><tr>");
      foreach(string header in headers)
      {
         string cell = inlineMarkdown ? RenderInlineMarkdown(header) : WebUtility.HtmlEncode(header);
         builder.Append("<th>").Append(cell).Append("</th>");
      }

      builder.AppendLine("</tr></thead><tbody>");
      foreach(string[] row in rows)
      {
         builder.Append("<tr>");
         for(int col = 0; col < headers.Length; col++)
         {
            string raw = col < row.Length ? row[col] : string.Empty;
            string cell = inlineMarkdown ? RenderInlineMarkdown(raw) : WebUtility.HtmlEncode(raw);
            builder.Append("<td>").Append(cell).Append("</td>");
         }

         builder.AppendLine("</tr>");
      }

      builder.AppendLine("</tbody></table>");
      return builder.ToString();
   }



   /// <summary>Renders a single clipboard URL as a clean printable reference card.</summary>
   private static string RenderUrlHtml(string url)
   {
      string encoded = WebUtility.HtmlEncode(url);
      return $"<div class=\"url-card\"><div class=\"url-link\">{encoded}</div></div>";
   }



   /// <summary>Renders a list of copied file paths as a clean bulleted manifest.</summary>
   private static string RenderFileListHtml(IReadOnlyList<string> filePaths)
   {
      var builder = new StringBuilder(256);
      builder.AppendLine("<ul>");
      foreach(string path in filePaths)
      {
         builder.Append("<li>").Append(WebUtility.HtmlEncode(path)).AppendLine("</li>");
      }

      builder.AppendLine("</ul>");
      return builder.ToString();
   }



   /// <summary>Renders one or more base64 image data URIs with page breaks and scaling mode.</summary>
   private static string RenderImagesHtml(IReadOnlyList<string> imageDataUris, PrintFormattingOptions options)
   {
      string scaleClass = options.ImageScaling switch
      {
         ImageScalingMode.Fill => "image-fill",
         ImageScalingMode.ActualSize => "image-actual",
         _ => "image-fit",
      };
      string borderClass = options.ImageBorder ? " image-border" : string.Empty;
      var builder = new StringBuilder(512);
      foreach(string dataUri in imageDataUris)
      {
         if(!dataUri.StartsWith("data:image/", StringComparison.OrdinalIgnoreCase))
         {
            continue;
         }

         builder.Append("<div class=\"image-page\"><img class=\"")
            .Append(scaleClass).Append(borderClass)
            .Append("\" src=\"").Append(WebUtility.HtmlEncode(dataUri))
            .AppendLine("\" alt=\"Clipboard image\" /></div>");
      }

      return builder.ToString();
   }



   /// <summary>Matches script elements to strip from untrusted clipboard HTML.</summary>
   [GeneratedRegex(@"<script\b[^>]*>[\s\S]*?</script>", RegexOptions.IgnoreCase | RegexOptions.ExplicitCapture, 500)]
   private static partial Regex ScriptBlockRegex();



   /// <summary>Matches iframe elements to strip from untrusted clipboard HTML.</summary>
   [GeneratedRegex(@"<iframe\b[^>]*>[\s\S]*?</iframe>", RegexOptions.IgnoreCase | RegexOptions.ExplicitCapture, 500)]
   private static partial Regex IframeBlockRegex();



   /// <summary>Matches inline DOM event attributes such as onclick or onerror.</summary>
   [GeneratedRegex(@"\s+on[a-z]+\s*=\s*(?:""[^""]*""|'[^']*'|[^\s>]+)", RegexOptions.IgnoreCase | RegexOptions.ExplicitCapture, 500)]
   private static partial Regex EventHandlerAttrRegex();



   /// <summary>Matches javascript: href targets.</summary>
   [GeneratedRegex(@"\s+href\s*=\s*(?:""\s*javascript:[^""]*""|'\s*javascript:[^']*')", RegexOptions.IgnoreCase | RegexOptions.ExplicitCapture, 500)]
   private static partial Regex JavascriptHrefRegex();



   /// <summary>Matches ATX Markdown headings with named capture groups for level and text.</summary>
   [GeneratedRegex(@"^(?<hashes>#{1,6})\s+(?<text>.+)$", RegexOptions.ExplicitCapture, 500)]
   private static partial Regex MarkdownHeadingRegex();



   /// <summary>Matches Markdown pipe table delimiter rows.</summary>
   [GeneratedRegex(@"^\|?[\s:-]+\|[\s|:-]+$", RegexOptions.ExplicitCapture, 500)]
   private static partial Regex MarkdownPipeSeparatorRegex();



   /// <summary>Matches unordered Markdown list markers.</summary>
   [GeneratedRegex(@"^[-*+]\s+", RegexOptions.ExplicitCapture, 500)]
   private static partial Regex BulletListRegex();



   /// <summary>Matches ordered Markdown list markers.</summary>
   [GeneratedRegex(@"^\d+\.\s+", RegexOptions.ExplicitCapture, 500)]
   private static partial Regex OrderedListRegex();



   /// <summary>Matches inline Markdown code spans.</summary>
   [GeneratedRegex(@"`(?<code>[^`\n]+)`", RegexOptions.ExplicitCapture, 500)]
   private static partial Regex InlineCodeSpanRegex();



   /// <summary>Matches inline Markdown bold spans.</summary>
   [GeneratedRegex(@"\*\*(?<bold>[^*\n]+)\*\*", RegexOptions.ExplicitCapture, 500)]
   private static partial Regex BoldSpanRegex();



   /// <summary>Matches inline Markdown italic spans.</summary>
   [GeneratedRegex(@"\*(?<italic>[^*\n]+)\*", RegexOptions.ExplicitCapture, 500)]
   private static partial Regex ItalicSpanRegex();



   /// <summary>Matches inline Markdown HTTP/HTTPS links.</summary>
   [GeneratedRegex(@"\[(?<label>[^\]\n]+)\]\((?<url>https?://[^)\s]+)\)", RegexOptions.ExplicitCapture, 500)]
   private static partial Regex SafeLinkRegex();
}
