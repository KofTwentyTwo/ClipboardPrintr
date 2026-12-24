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
      const string Tsv = "Name\tPlatform\tStatus\nClipboardPrintr\tmacOS\tReady\nClipboardPrintr\tWindows\tReady";
      ContentClassifier.ClassificationResult result = ContentClassifier.Classify(Tsv);
      Assert.Equal(ClipboardContentKind.Tabular, result.Kind);
   }



   /// <summary>Markdown documents with headings, lists, and bold text classify as Markdown.</summary>
   [Fact]
   public void ClassifyDetectsMarkdown()
   {
      const string Markdown = "# Release Notes\n\n- **Windows** support\n- **macOS** support\n";
      ContentClassifier.ClassificationResult result = ContentClassifier.Classify(Markdown);
      Assert.Equal(ClipboardContentKind.Markdown, result.Kind);
   }



   /// <summary>Source code snippets detect their language accurately.</summary>
   [Fact]
   public void ClassifyDetectsSourceCode()
   {
      const string Python = "#!/usr/bin/env python3\ndef greet(name):\n    return f'hello {name}'\n";
      ContentClassifier.ClassificationResult result = ContentClassifier.Classify(Python);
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



   /// <summary>Every mapped file extension resolves to its expected language name.</summary>
   [Theory]
   [InlineData("swift", "Swift")]
   [InlineData("py", "Python")]
   [InlineData("js", "JavaScript")]
   [InlineData("ts", "TypeScript")]
   [InlineData("json", "JSON")]
   [InlineData("ps1", "Shell")]
   [InlineData("sql", "SQL")]
   [InlineData("rs", "Rust")]
   [InlineData("go", "Go")]
   [InlineData("rb", "Ruby")]
   [InlineData("java", "Java")]
   [InlineData("kt", "Kotlin")]
   [InlineData("c", "C")]
   [InlineData("cpp", "C++")]
   [InlineData("m", "Objective-C")]
   [InlineData("cs", "C#")]
   [InlineData("php", "PHP")]
   [InlineData("yaml", "YAML")]
   [InlineData("toml", "TOML")]
   [InlineData("xml", "XML")]
   [InlineData("css", "CSS")]
   [InlineData("html", "HTML")]
   [InlineData("txt", null)]
   public void LanguageFromExtensionMapsAllSupportedLanguages(string ext, string? expected)
   {
      Assert.Equal(expected, ContentClassifier.LanguageFromExtension(ext));
   }



   /// <summary>Heuristic language detection covers shebangs, application, scripting, and systems languages.</summary>
   [Theory]
   [InlineData("#!/usr/bin/env node\nconsole.log(1)", "JavaScript")]
   [InlineData("#!/usr/bin/env ruby\nputs 1", "Ruby")]
   [InlineData("#!/bin/bash\necho hi", "Shell")]
   [InlineData("import Foundation\nstruct Item {}\nguard let x = y else { return }", "Swift")]
   [InlineData("public sealed class Demo { }", "C#")]
   [InlineData("def compute(x):\n    return x + 1", "Python")]
   [InlineData("from os import path\nif __name__ == \"__main__\":\n    pass", "Python")]
   [InlineData("const value = 1;\nconsole.log(value);", "JavaScript")]
   [InlineData("interface User { name: string }", "TypeScript")]
   [InlineData("SELECT id FROM accounts WHERE active = 1", "SQL")]
   [InlineData("git status\ndocker ps", "Shell")]
   [InlineData("fn main() {\n    println!(\"hi\");\n}", "Rust")]
   [InlineData("package main\nfunc main() {}", "Go")]
   [InlineData("#include <stdio.h>\nint main() { return 0; }", "C/C++")]
   [InlineData("<div><span>Hello</span></div>", "HTML")]
   [InlineData("<root><item>1</item></root>", "XML")]
   [InlineData("{\n a();\n}\n{\n b();\n}", "Code")]
   public void ClassifyDetectsCodeLanguagesByHeuristics(string snippet, string expectedLanguage)
   {
      ContentClassifier.ClassificationResult result = ContentClassifier.Classify(snippet);
      Assert.Equal(ClipboardContentKind.Code, result.Kind);
      Assert.Equal(expectedLanguage, result.Language);
   }



   /// <summary>Markdown scoring, unknown extensions, invalid JSON, long titles, and reports behave consistently.</summary>
   [Fact]
   public void ClassifyAndInspectCoverEdgeCasesAndAllBadges()
   {
      Assert.Equal(ClipboardContentKind.PlainText, ContentClassifier.Classify("{not valid json}", "notes.txt").Kind);
      Assert.Equal(ClipboardContentKind.PlainText, ContentClassifier.Classify(new string('x', 300_000)).Kind);

      const string RichMarkdown = "# Heading One\n## Heading Two\n\n> Quote\n\n[Link](https://kof22.com) and `code`\n\n| A | B |\n|---|---|\n| 1 | 2 |\n\n```\nblock\n```";
      Assert.Equal(ClipboardContentKind.Markdown, ContentClassifier.Classify(RichMarkdown).Kind);

      ClipboardSnapshot longLine = ContentClassifier.CreateTextSnapshot(new string('A', 80));
      Assert.EndsWith("...", longLine.Title, StringComparison.Ordinal);

      ClipboardInspectionReport emptyReport = ContentClassifier.InspectText(null);
      Assert.Equal(0, emptyReport.LineCount);
      Assert.Equal("Empty", emptyReport.Badge);

      ClipboardInspectionReport populated = ContentClassifier.InspectText("one\ntwo", "readme.txt");
      Assert.Equal(ClipboardContentKind.PlainText, populated.Kind);
      Assert.Null(populated.Language);
      Assert.Equal(2, populated.LineCount);
      Assert.Equal(7, populated.CharacterCount);
      Assert.Equal("readme.txt", populated.SourceFileName);
      Assert.Equal("Plain Text", populated.Badge);

      ClipboardSnapshot snapshot = ContentClassifier.CreateTextSnapshot("plain prose", "note.txt");
      Assert.Equal("note.txt", snapshot.SourceFileName);
      Assert.Contains("1 line", snapshot.Subtitle, StringComparison.Ordinal);
   }



   /// <summary>DisplayBadge formats every content kind including multi-image and file counts.</summary>
   [Fact]
   public void SnapshotDisplayBadgeCoversAllKinds()
   {
      Assert.Equal("Empty", ClipboardSnapshot.Empty.DisplayBadge);
      Assert.Equal("Source Code", new ClipboardSnapshot(ClipboardContentKind.Code, "t", "s").DisplayBadge);
      Assert.Equal("Web Link", new ClipboardSnapshot(ClipboardContentKind.Url, "t", "s").DisplayBadge);
      Assert.Equal("Rich Text", new ClipboardSnapshot(ClipboardContentKind.RichText, "t", "s").DisplayBadge);
      Assert.Equal("PDF", new ClipboardSnapshot(ClipboardContentKind.Pdf, "t", "s").DisplayBadge);
      Assert.Equal("2 Images", new ClipboardSnapshot(ClipboardContentKind.Image, "t", "s", ImageDataUris: ["a", "b"]).DisplayBadge);
      Assert.Equal("1 File", new ClipboardSnapshot(ClipboardContentKind.FileList, "t", "s", FilePaths: ["a.txt"]).DisplayBadge);
      Assert.Equal("2 Files", new ClipboardSnapshot(ClipboardContentKind.FileList, "t", "s", FilePaths: ["a.txt", "b.txt"]).DisplayBadge);
      Assert.Equal("0 Files", new ClipboardSnapshot(ClipboardContentKind.FileList, "t", "s").DisplayBadge);
      Assert.Equal("Content", new ClipboardSnapshot((ClipboardContentKind)99, "t", "s").DisplayBadge);
   }
}
