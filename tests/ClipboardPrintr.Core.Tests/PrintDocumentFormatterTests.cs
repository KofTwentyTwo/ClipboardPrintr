/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using ClipboardPrintr.Core.Clipboard;
using ClipboardPrintr.Core.Formatting;


namespace ClipboardPrintr.Core.Tests;

/// <summary>Verifies HTML rendering, syntax highlighting, JSON pretty-printing, and HTML sanitization.</summary>
public sealed class PrintDocumentFormatterTests
{
   /// <summary>Minified JSON is pretty-printed and highlighted with JSON key spans.</summary>
   [Fact]
   public void FormatHtmlPrettyPrintsJsonAndHighlightsKeys()
   {
      ClipboardSnapshot snapshot = ContentClassifier.CreateTextSnapshot("{\"b\":2,\"a\":true}");
      string html = PrintDocumentFormatter.FormatHtmlDocument(snapshot, PrintFormattingOptions.CreateDefault());
      Assert.Contains("tok-key", html, StringComparison.Ordinal);
      Assert.Contains("&quot;a&quot;", html, StringComparison.Ordinal);
      Assert.Contains("\n", PrintDocumentFormatter.PrettyPrintJsonIfPossible("{\"a\":1}"), StringComparison.Ordinal);
   }



   /// <summary>Code line numbers prefix every line when enabled.</summary>
   [Fact]
   public void FormatHtmlIncludesLineNumbersWhenEnabled()
   {
      ClipboardSnapshot snapshot = ContentClassifier.CreateTextSnapshot("let x = 1\nlet y = 2", "sample.swift");
      var options = PrintFormattingOptions.CreateDefault();
      options.ShowCodeLineNumbers = true;
      string html = PrintDocumentFormatter.FormatHtmlDocument(snapshot, options);
      Assert.Contains("<span class=\"line-num\"> 1  </span>", html, StringComparison.Ordinal);
      Assert.Contains("<span class=\"line-num\"> 2  </span>", html, StringComparison.Ordinal);
   }



   /// <summary>Markdown headings, lists, blockquotes, tables, and fenced code render to semantic HTML.</summary>
   [Fact]
   public void FormatHtmlRendersMarkdownStructure()
   {
      const string Md = "# Title\n\n> Quoted\n\n- **Bold** and `code`\n- [Link](https://kof22.com)\n\n| A | B |\n|---|---|\n| 1 | 2 |\n\n```sql\nSELECT * FROM items -- comment\n```";
      ClipboardSnapshot snapshot = ContentClassifier.CreateTextSnapshot(Md);
      string html = PrintDocumentFormatter.FormatHtmlDocument(snapshot, PrintFormattingOptions.CreateDefault());
      Assert.Contains("<h1>Title</h1>", html, StringComparison.Ordinal);
      Assert.Contains("<blockquote>Quoted</blockquote>", html, StringComparison.Ordinal);
      Assert.Contains("<strong>Bold</strong>", html, StringComparison.Ordinal);
      Assert.Contains("<table class=\"data-table\">", html, StringComparison.Ordinal);
      Assert.Contains("tok-keyword", html, StringComparison.Ordinal);
      Assert.Contains("tok-comment", html, StringComparison.Ordinal);
   }



   /// <summary>Clipboard HTML strips scripts, iframes, and inline event handlers while applying ink normalization.</summary>
   [Fact]
   public void FormatHtmlSanitizesUntrustedClipboardHtmlAndNormalizesInk()
   {
      var snapshot = new ClipboardSnapshot(
         ClipboardContentKind.Html,
         "Web Clip",
         "HTML",
         RawHtml: "<div style=\"background:#000;color:#fff\" onclick=\"evil()\"><script>alert(1)</script><iframe src=\"https://bad.example\"></iframe><a href=\"javascript:alert(1)\">Hi</a></div>");
      string html = PrintDocumentFormatter.FormatHtmlDocument(snapshot, PrintFormattingOptions.CreateDefault());
      Assert.Contains("class=\"ink-normalized\"", html, StringComparison.Ordinal);
      Assert.DoesNotContain("<script", html, StringComparison.OrdinalIgnoreCase);
      Assert.DoesNotContain("<iframe", html, StringComparison.OrdinalIgnoreCase);
      Assert.DoesNotContain("onclick=", html, StringComparison.OrdinalIgnoreCase);
      Assert.DoesNotContain("javascript:", html, StringComparison.OrdinalIgnoreCase);
   }



   /// <summary>Wide images automatically switch page orientation to landscape when Orientation is Auto.</summary>
   [Fact]
   public void FormatHtmlSelectsLandscapeForWideImages()
   {
      var snapshot = new ClipboardSnapshot(
         ClipboardContentKind.Image,
         "Screenshot",
         "1920x1080",
         ImageDataUris: ["data:image/png;base64,AAAA"],
         HasLandscapeImage: true);
      string html = PrintDocumentFormatter.FormatHtmlDocument(snapshot, PrintFormattingOptions.CreateDefault());
      Assert.Contains("size: landscape;", html, StringComparison.Ordinal);
      Assert.Contains("class=\"image-fit\"", html, StringComparison.Ordinal);
   }



   /// <summary>Orientation, styles, empty, file-list, raw HTML, URL, and tabular formatting paths render cleanly.</summary>
   [Fact]
   public void FormatHtmlCoversAllContentKindsAndStyleModes()
   {
      var options = PrintFormattingOptions.CreateDefault();
      options.Orientation = PageOrientationPreference.Landscape;
      Assert.True(PrintDocumentFormatter.ShouldUseLandscape(ClipboardSnapshot.Empty, options));
      options.Orientation = PageOrientationPreference.Portrait;
      Assert.False(PrintDocumentFormatter.ShouldUseLandscape(ClipboardSnapshot.Empty, options));
      Assert.Equal("{bad", PrintDocumentFormatter.PrettyPrintJsonIfPossible("{bad"));

      options.TextStyle = TextFormattingStyle.Editorial;
      options.ShowPageNumbers = false;
      Assert.Contains("Clipboard is empty.", PrintDocumentFormatter.FormatHtmlDocument(ClipboardSnapshot.Empty, options), StringComparison.Ordinal);

      options.TextStyle = TextFormattingStyle.Compact;
      var files = new ClipboardSnapshot(ClipboardContentKind.FileList, "Files", "1 File", FilePaths: ["C:\\temp\\a.txt"]);
      Assert.Contains("<li>C:\\temp\\a.txt</li>", PrintDocumentFormatter.FormatHtmlDocument(files, options), StringComparison.Ordinal);

      var htmlSnap = new ClipboardSnapshot(ClipboardContentKind.Html, "Web", "HTML", Text: "<b>raw</b>", RawHtml: "<p>Hi</p>");
      options.NormalizeDarkColors = false;
      Assert.Contains("class=\"html-raw\"", PrintDocumentFormatter.FormatHtmlDocument(htmlSnap, options), StringComparison.Ordinal);
      options.TextStyle = TextFormattingStyle.Code;
      Assert.Contains("code-block", PrintDocumentFormatter.FormatHtmlDocument(htmlSnap, options), StringComparison.Ordinal);
   }



   /// <summary>Image scaling modes, URL cards, CSV/TSV tables, JSON options, and Markdown lists render accurately.</summary>
   [Fact]
   public void FormatHtmlCoversImagesTablesJsonAndMarkdownBranches()
   {
      var options = PrintFormattingOptions.CreateDefault();
      options.ImageScaling = ImageScalingMode.Fill;
      options.ImageBorder = true;
      var images = new ClipboardSnapshot(ClipboardContentKind.Image, "Pic", "2", ImageDataUris: ["https://skip", "data:image/png;base64,AA"]);
      Assert.Contains("image-fill image-border", PrintDocumentFormatter.FormatHtmlDocument(images, options), StringComparison.Ordinal);

      options.ImageScaling = ImageScalingMode.ActualSize;
      Assert.Contains("image-actual", PrintDocumentFormatter.FormatHtmlDocument(images, options), StringComparison.Ordinal);

      options.TextStyle = TextFormattingStyle.Auto;
      Assert.Contains("class=\"prose\"", PrintDocumentFormatter.FormatHtmlDocument(ContentClassifier.CreateTextSnapshot("Just plain prose"), options), StringComparison.Ordinal);
      Assert.Contains("url-card", PrintDocumentFormatter.FormatHtmlDocument(ContentClassifier.CreateTextSnapshot("https://kof22.com"), options), StringComparison.Ordinal);
      Assert.Contains("data-table", PrintDocumentFormatter.FormatHtmlDocument(new ClipboardSnapshot(ClipboardContentKind.Tabular, "T", "S", Text: "a,b\n1"), options), StringComparison.Ordinal);
      Assert.DoesNotContain("<table class=\"data-table\">", PrintDocumentFormatter.FormatHtmlDocument(new ClipboardSnapshot(ClipboardContentKind.Tabular, "T", "S", Text: "   "), options), StringComparison.Ordinal);

      options.PrettyPrintJson = false;
      ClipboardSnapshot jsonSnap = ContentClassifier.CreateTextSnapshot("{\"k\":1}");
      Assert.Contains("tok-key", PrintDocumentFormatter.FormatHtmlDocument(jsonSnap, options), StringComparison.Ordinal);
      options.TextStyle = TextFormattingStyle.Code;
      Assert.Contains("tok-key", PrintDocumentFormatter.FormatHtmlDocument(jsonSnap, options), StringComparison.Ordinal);
      options.PrettyPrintJson = true;
      Assert.Contains("tok-key", PrintDocumentFormatter.FormatHtmlDocument(jsonSnap, options), StringComparison.Ordinal);
   }



   /// <summary>Markdown lists, unclosed fences, italic text, and syntax highlighter edge cases are covered.</summary>
   [Fact]
   public void FormatHtmlAndSyntaxHighlighterCoverRemainingBranches()
   {
      var options = PrintFormattingOptions.CreateDefault();
      options.TextStyle = TextFormattingStyle.Document;
      ClipboardSnapshot mdSnap = ContentClassifier.CreateTextSnapshot("Paragraph with *italic* text\n\n1. First\n2. Second\n\n```\nunclosed fence", "doc.md");
      string rendered = PrintDocumentFormatter.FormatHtmlDocument(mdSnap, options);
      Assert.Contains("<em>italic</em>", rendered, StringComparison.Ordinal);
      Assert.Contains("<ol>", rendered, StringComparison.Ordinal);
      Assert.Contains("unclosed fence", rendered, StringComparison.Ordinal);

      options.RenderMarkdown = false;
      Assert.Contains("class=\"prose\"", PrintDocumentFormatter.FormatHtmlDocument(mdSnap, options), StringComparison.Ordinal);

      Assert.Equal(string.Empty, SyntaxHighlighter.HighlightToHtml(string.Empty, "C#"));
      string code = "// tail\n/* block */\n/* open\n";
      Assert.Contains("tok-comment", SyntaxHighlighter.HighlightToHtml(code, "C#"), StringComparison.Ordinal);
      Assert.Contains("tok-comment", SyntaxHighlighter.HighlightToHtml("# py comment", "Python"), StringComparison.Ordinal);
      string literals = "MyType x = 'a\\'b';\n'unterminated\n\"eof";
      string highlighted = SyntaxHighlighter.HighlightToHtml(literals, "C#");
      Assert.Contains("tok-type", highlighted, StringComparison.Ordinal);
      Assert.Contains("tok-string", highlighted, StringComparison.Ordinal);
      Assert.Contains("tok-key", SyntaxHighlighter.HighlightToHtml("{ \"k\" \t: 12.5 }", "JSON"), StringComparison.Ordinal);
   }
}
