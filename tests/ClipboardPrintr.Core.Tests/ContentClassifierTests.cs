/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using ClipboardPrintr.Core.Clipboard;
using ClipboardPrintr.Core.Formatting;


namespace ClipboardPrintr.Core.Tests;

/// <summary>Verifies content classification parity with the macOS <c>ContentClassifier</c>.</summary>
public sealed class ContentClassifierTests
{
   /// <summary>Empty or whitespace-only text classifies as empty.</summary>
   [Theory]
   [InlineData(null)]
   [InlineData("")]
   [InlineData("   \r\n\t  ")]
   public void ClassifyEmptyInputReturnsEmpty(string? input)
   {
      ContentClassifier.ClassificationResult result = ContentClassifier.Classify(input);
      Assert.Equal(ClipboardContentKind.Empty, result.Kind);
      Assert.Equal(ClipboardSnapshot.Empty, ContentClassifier.CreateTextSnapshot(input));
   }



   /// <summary>File extensions take precedence over heuristics when provided.</summary>
   [Theory]
   [InlineData("main.swift", ClipboardContentKind.Code, "Swift")]
   [InlineData("app.cs", ClipboardContentKind.Code, "C#")]
   [InlineData("data.json", ClipboardContentKind.Json, "JSON")]
   [InlineData("notes.md", ClipboardContentKind.Markdown, null)]
   [InlineData("metrics.csv", ClipboardContentKind.Tabular, null)]
   public void ClassifyUsesFileExtensionHints(string fileName, ClipboardContentKind expectedKind, string? expectedLang)
   {
      ContentClassifier.ClassificationResult result = ContentClassifier.Classify("hello world", fileName);
      Assert.Equal(expectedKind, result.Kind);
      Assert.Equal(expectedLang, result.Language);
   }



   /// <summary>Single-line web URLs classify as Url.</summary>
   [Fact]
   public void ClassifyDetectsSingleLineUrl()
   {
      ContentClassifier.ClassificationResult result = ContentClassifier.Classify("https://git.kof22.com/KofTwentyTwo/ClipboardPrintr");
      Assert.Equal(ClipboardContentKind.Url, result.Kind);
   }



   /// <summary>Valid JSON objects and arrays classify as Json.</summary>
   [Fact]
   public void ClassifyDetectsJson()
   {
      ContentClassifier.ClassificationResult result = ContentClassifier.Classify("{\"name\":\"ClipboardPrintr\",\"version\":2}");
      Assert.Equal(ClipboardContentKind.Json, result.Kind);
      Assert.Equal("JSON", result.Language);
   }



   /// <summary>Tab-separated rows with uniform column counts classify as Tabular.</summary>
   [Fact]
   public void ClassifyDetectsTabularTsv()
   {
      const string tsv = "Name\tPlatform\tStatus\nClipboardPrintr\tmacOS\tReady\nClipboardPrintr\tWindows\tReady";
      ContentClassifier.ClassificationResult result = ContentClassifier.Classify(tsv);
      Assert.Equal(ClipboardContentKind.Tabular, result.Kind);
   }



   /// <summary>Markdown documents with headings, lists, and bold text classify as Markdown.</summary>
   [Fact]
   public void ClassifyDetectsMarkdown()
   {
      const string markdown = "# Release Notes\n\n- **Windows** support\n- **macOS** support\n";
      ContentClassifier.ClassificationResult result = ContentClassifier.Classify(markdown);
      Assert.Equal(ClipboardContentKind.Markdown, result.Kind);
   }



   /// <summary>Source code snippets detect their language accurately.</summary>
   [Fact]
   public void ClassifyDetectsSourceCode()
   {
      const string python = "#!/usr/bin/env python3\ndef greet(name):\n    return f'hello {name}'\n";
      ContentClassifier.ClassificationResult result = ContentClassifier.Classify(python);
      Assert.Equal(ClipboardContentKind.Code, result.Kind);
      Assert.Equal("Python", result.Language);
   }



   /// <summary>Ordinary prose falls back to PlainText.</summary>
   [Fact]
   public void ClassifyFallsBackToPlainText()
   {
      ContentClassifier.ClassificationResult result = ContentClassifier.Classify("Meet at the studio at 3pm tomorrow.");
      Assert.Equal(ClipboardContentKind.PlainText, result.Kind);
   }
}
