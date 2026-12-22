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
      PrintFormattingOptions options = PrintFormattingOptions.CreateDefault();
      options.ShowCodeLineNumbers = true;
      string html = PrintDocumentFormatter.FormatHtmlDocument(snapshot, options);
      Assert.Contains("<span class=\"line-num\"> 1  </span>", html, StringComparison.Ordinal);
      Assert.Contains("<span class=\"line-num\"> 2  </span>", html, StringComparison.Ordinal);
   }



   /// <summary>Markdown headings, lists, blockquotes, tables, and fenced code render to semantic HTML.</summary>
   [Fact]
   public void FormatHtmlRendersMarkdownStructure()
   {
      const string md = "# Title\n\n> Quoted\n\n- **Bold** and `code`\n- [Link](https://kof22.com)\n\n| A | B |\n|---|---|\n| 1 | 2 |\n\n```sql\nSELECT * FROM items -- comment\n```";
      ClipboardSnapshot snapshot = ContentClassifier.CreateTextSnapshot(md);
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
}
