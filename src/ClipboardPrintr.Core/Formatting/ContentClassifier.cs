/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using System.Globalization;
using System.Text.Json;
using System.Text.RegularExpressions;
using ClipboardPrintr.Core.Clipboard;


namespace ClipboardPrintr.Core.Formatting;

/// <summary>
/// Classifies raw clipboard or file text into Markdown, JSON, source code, tables, URLs,
/// or plain prose with behavior aligned to the macOS <c>ContentClassifier</c>.
/// </summary>
public static partial class ContentClassifier
{
   /// <summary>Maximum number of characters inspected to keep classification bounded on untrusted inputs.</summary>
   private const int MaximumInspectionLength = 256 * 1024;



   /// <summary>Result of classifying raw text, pairing the kind with an optional language name.</summary>
   public sealed record ClassificationResult(ClipboardContentKind Kind, string? Language = null);



   /// <summary>Classifies <paramref name="text"/> using optional <paramref name="fileName"/> hints.</summary>
   public static ClassificationResult Classify(string? text, string? fileName = null)
   {
      if(string.IsNullOrWhiteSpace(text))
      {
         return new ClassificationResult(ClipboardContentKind.Empty);
      }

      string bounded = text.Length > MaximumInspectionLength
         ? text[..MaximumInspectionLength]
         : text;
      string trimmed = bounded.Trim();

      // 1. Check file extension hints first when copied from a file.
      if(!string.IsNullOrWhiteSpace(fileName))
      {
         string extension = Path.GetExtension(fileName).TrimStart('.').ToLowerInvariant();
         string? extLanguage = LanguageFromExtension(extension);
         if(extLanguage is not null)
         {
            return string.Equals(extLanguage, "JSON", StringComparison.Ordinal)
               ? new ClassificationResult(ClipboardContentKind.Json, "JSON")
               : new ClassificationResult(ClipboardContentKind.Code, extLanguage);
         }

         if(extension is "md" or "markdown" or "mdown" or "mkd")
         {
            return new ClassificationResult(ClipboardContentKind.Markdown);
         }

         if(extension is "csv" or "tsv")
         {
            return new ClassificationResult(ClipboardContentKind.Tabular);
         }
      }

      // 2. Single-line web or mailto URL.
      if(!trimmed.Contains('\n', StringComparison.Ordinal)
         && !trimmed.Contains('\r', StringComparison.Ordinal)
         && !trimmed.Contains(' ', StringComparison.Ordinal)
         && Uri.TryCreate(trimmed, UriKind.Absolute, out Uri? uri)
         && (uri.Scheme.Equals("http", StringComparison.OrdinalIgnoreCase)
            || uri.Scheme.Equals("https", StringComparison.OrdinalIgnoreCase)
            || uri.Scheme.Equals("mailto", StringComparison.OrdinalIgnoreCase)
            || uri.Scheme.Equals("ftp", StringComparison.OrdinalIgnoreCase))
         && (!string.IsNullOrEmpty(uri.Host) || uri.Scheme.Equals("mailto", StringComparison.OrdinalIgnoreCase)))
      {
         return new ClassificationResult(ClipboardContentKind.Url);
      }

      // 3. Valid JSON object or array.
      if((trimmed.StartsWith('{') && trimmed.EndsWith('}'))
         || (trimmed.StartsWith('[') && trimmed.EndsWith(']')))
      {
         if(IsValidJson(trimmed))
         {
            return new ClassificationResult(ClipboardContentKind.Json, "JSON");
         }
      }

      // 4. Tab-separated tabular data (e.g. copied from Excel, Numbers, or Sheets).
      if(LooksLikeTabular(trimmed))
      {
         return new ClassificationResult(ClipboardContentKind.Tabular);
      }

      // 5. Source code heuristics.
      string? detectedLanguage = DetectCodeLanguage(trimmed);
      if(detectedLanguage is not null)
      {
         return new ClassificationResult(ClipboardContentKind.Code, detectedLanguage);
      }

      // 6. Markdown heuristics.
      if(LooksLikeMarkdown(trimmed))
      {
         return new ClassificationResult(ClipboardContentKind.Markdown);
      }

      return new ClassificationResult(ClipboardContentKind.PlainText);
   }



   /// <summary>Creates a classified <see cref="ClipboardSnapshot"/> from plain text.</summary>
   public static ClipboardSnapshot CreateTextSnapshot(string? text, string? sourceFileName = null)
   {
      if(string.IsNullOrWhiteSpace(text))
      {
         return ClipboardSnapshot.Empty;
      }

      ClassificationResult classification = Classify(text, sourceFileName);
      string[] lines = text.Replace("\r\n", "\n", StringComparison.Ordinal).Replace('\r', '\n').Split('\n');
      string firstNonEmpty = lines.FirstOrDefault(line => !string.IsNullOrWhiteSpace(line))?.Trim() ?? "Clipboard Text";
      string title = !string.IsNullOrWhiteSpace(sourceFileName)
         ? sourceFileName
         : firstNonEmpty.Length > 64 ? string.Concat(firstNonEmpty.AsSpan(0, 61), "...") : firstNonEmpty;
      string subtitle = string.Create(
         CultureInfo.InvariantCulture,
         $"{lines.Length} {(lines.Length == 1 ? "line" : "lines")} · {text.Length:N0} characters");
      return new ClipboardSnapshot(
         classification.Kind,
         title,
         subtitle,
         Language: classification.Language,
         Text: text,
         SourceFileName: sourceFileName);
   }



   /// <summary>Builds a machine-readable inspection report for CLI and diagnostic use.</summary>
   public static ClipboardInspectionReport InspectText(string? text, string? sourceFileName = null)
   {
      ClipboardSnapshot snapshot = CreateTextSnapshot(text, sourceFileName);
      int lineCount = string.IsNullOrEmpty(text)
         ? 0
         : text.Replace("\r\n", "\n", StringComparison.Ordinal).Replace('\r', '\n').Split('\n').Length;
      return new ClipboardInspectionReport(
         snapshot.Kind,
         snapshot.DisplayBadge,
         snapshot.Language,
         lineCount,
         text?.Length ?? 0,
         sourceFileName);
   }



   /// <summary>Maps a lowercase file extension without a leading dot to a language display name.</summary>
   public static string? LanguageFromExtension(string extension) => extension.ToLowerInvariant() switch
   {
      "swift" => "Swift",
      "py" => "Python",
      "js" or "mjs" or "cjs" or "jsx" => "JavaScript",
      "ts" or "tsx" => "TypeScript",
      "json" => "JSON",
      "sh" or "zsh" or "bash" or "ps1" or "psm1" => "Shell",
      "sql" => "SQL",
      "rs" => "Rust",
      "go" => "Go",
      "rb" => "Ruby",
      "java" => "Java",
      "kt" or "kts" => "Kotlin",
      "c" or "h" => "C",
      "cpp" or "cc" or "cxx" or "hpp" => "C++",
      "m" or "mm" => "Objective-C",
      "cs" => "C#",
      "php" => "PHP",
      "yaml" or "yml" => "YAML",
      "toml" => "TOML",
      "xml" or "plist" or "xaml" or "csproj" => "XML",
      "css" or "scss" => "CSS",
      "html" or "htm" => "HTML",
      _ => null,
   };



   /// <summary>Checks whether <paramref name="trimmed"/> parses as a valid JSON document.</summary>
   private static bool IsValidJson(string trimmed)
   {
      try
      {
         using JsonDocument document = JsonDocument.Parse(trimmed);
         return document.RootElement.ValueKind is JsonValueKind.Object or JsonValueKind.Array;
      }
      catch(JsonException)
      {
         return false;
      }
   }



   /// <summary>Detects tab-separated tabular text with consistent column counts.</summary>
   private static bool LooksLikeTabular(string text)
   {
      string[] lines = text.Replace("\r\n", "\n", StringComparison.Ordinal)
         .Split('\n')
         .Where(line => !string.IsNullOrWhiteSpace(line))
         .Take(10)
         .ToArray();
      if(lines.Length < 2)
      {
         return false;
      }

      int firstTabs = lines[0].Count(ch => ch == '\t');
      if(firstTabs < 1)
      {
         return false;
      }

      int matching = lines.Count(line => line.Count(ch => ch == '\t') == firstTabs);
      return (double)matching / lines.Length >= 0.8;
   }



   /// <summary>Scores Markdown structural cues matching the macOS classifier threshold.</summary>
   private static bool LooksLikeMarkdown(string text)
   {
      int score = 0;
      string[] lines = text.Replace("\r\n", "\n", StringComparison.Ordinal).Split('\n');

      if(text.Contains("```", StringComparison.Ordinal))
      {
         score += 3;
      }

      int headingCount = lines.Count(line => AtxHeadingRegex().IsMatch(line.Trim()));
      if(headingCount >= 1)
      {
         score += 2;
      }

      if(headingCount >= 2)
      {
         score += 1;
      }

      if(BoldRegex().IsMatch(text))
      {
         score += 2;
      }

      if(MarkdownLinkRegex().IsMatch(text))
      {
         score += 2;
      }

      if(InlineCodeRegex().IsMatch(text))
      {
         score += 1;
      }

      int listLines = lines.Count(line => ListItemRegex().IsMatch(line.Trim()));
      if(listLines >= 2)
      {
         score += 2;
      }

      if(lines.Any(line => line.TrimStart().StartsWith("> ", StringComparison.Ordinal)))
      {
         score += 1;
      }

      if(lines.Any(line => MarkdownTableSeparatorRegex().IsMatch(line.Trim())))
      {
         score += 2;
      }

      return score >= 3;
   }



   /// <summary>Detects a likely source-code language when structural signals exceed threshold.</summary>
   private static string? DetectCodeLanguage(string text)
   {
      string[] lines = text.Replace("\r\n", "\n", StringComparison.Ordinal).Split('\n');
      if(lines.Length > 0 && lines[0].StartsWith("#!", StringComparison.Ordinal))
      {
         if(lines[0].Contains("python", StringComparison.OrdinalIgnoreCase))
         {
            return "Python";
         }

         if(lines[0].Contains("node", StringComparison.OrdinalIgnoreCase))
         {
            return "JavaScript";
         }

         if(lines[0].Contains("ruby", StringComparison.OrdinalIgnoreCase))
         {
            return "Ruby";
         }

         return "Shell";
      }

      bool hasMarkdownHeadings = lines.Any(line => MarkdownUpperHeadingRegex().IsMatch(line));
      if(hasMarkdownHeadings && text.Contains("```", StringComparison.Ordinal))
      {
         return null;
      }

      var scores = new Dictionary<string, int>(StringComparer.Ordinal);
      // Adds points to a candidate language score.
      void AddScore(string language, int points)
      {
         scores[language] = scores.GetValueOrDefault(language) + points;
      }

      if(text.Contains("import Foundation", StringComparison.Ordinal)
         || text.Contains("import SwiftUI", StringComparison.Ordinal)
         || text.Contains("import AppKit", StringComparison.Ordinal))
      {
         AddScore("Swift", 4);
      }

      if(SwiftDeclRegex().IsMatch(text))
      {
         AddScore("Swift", 3);
      }

      if(GuardLetRegex().IsMatch(text))
      {
         AddScore("Swift", 3);
      }

      if(CSharpDeclRegex().IsMatch(text))
      {
         AddScore("C#", 4);
      }

      if(PythonDefRegex().IsMatch(text))
      {
         AddScore("Python", 4);
      }

      if(PythonImportRegex().IsMatch(text))
      {
         AddScore("Python", 3);
      }

      if(text.Contains("if __name__ == \"__main__\":", StringComparison.Ordinal)
         || text.Contains("if __name__ == '__main__':", StringComparison.Ordinal))
      {
         AddScore("Python", 4);
      }

      if(JsVarRegex().IsMatch(text))
      {
         AddScore("JavaScript", 2);
      }

      if(JsFuncRegex().IsMatch(text))
      {
         AddScore("JavaScript", 3);
      }

      if(text.Contains("=> {", StringComparison.Ordinal) || text.Contains("console.log(", StringComparison.Ordinal))
      {
         AddScore("JavaScript", 3);
      }

      if(TsInterfaceRegex().IsMatch(text)
         || text.Contains(": string", StringComparison.Ordinal)
         || text.Contains(": number", StringComparison.Ordinal))
      {
         AddScore("TypeScript", 4);
      }

      if(SqlSelectRegex().IsMatch(text))
      {
         AddScore("SQL", 4);
      }

      if(SqlDmlRegex().IsMatch(text))
      {
         AddScore("SQL", 4);
      }

      if(ShellCommandRegex().IsMatch(text))
      {
         AddScore("Shell", 3);
      }

      if(RustFnRegex().IsMatch(text))
      {
         AddScore("Rust", 4);
      }

      if(GoPackageRegex().IsMatch(text) && text.Contains("func ", StringComparison.Ordinal))
      {
         AddScore("Go", 5);
      }

      if(text.Contains("#include <", StringComparison.Ordinal))
      {
         AddScore("C/C++", 4);
      }

      if(text.StartsWith('<') && ClosingTagRegex().IsMatch(text))
      {
         bool isHtml = text.Contains("<html", StringComparison.OrdinalIgnoreCase)
            || text.Contains("<div", StringComparison.OrdinalIgnoreCase)
            || text.Contains("<body", StringComparison.OrdinalIgnoreCase);
         AddScore(isHtml ? "HTML" : "XML", 4);
      }

      int braceCount = text.Count(ch => ch is '{' or '}');
      int semiLineCount = lines.Count(line => line.TrimEnd().EndsWith(';'));
      if(braceCount >= 4 && semiLineCount >= 2)
      {
         AddScore("Code", 3);
      }

      KeyValuePair<string, int> best = scores.OrderByDescending(pair => pair.Value).FirstOrDefault();
      return best.Value >= 3 ? best.Key : null;
   }



   /// <summary>Matches ATX Markdown headings.</summary>
   [GeneratedRegex(@"^#{1,6}\s+\S", RegexOptions.None, 500)]
   private static partial Regex AtxHeadingRegex();



   /// <summary>Matches Markdown headings starting with an uppercase word.</summary>
   [GeneratedRegex(@"^#{1,4}\s+[A-Z]", RegexOptions.None, 500)]
   private static partial Regex MarkdownUpperHeadingRegex();



   /// <summary>Matches Markdown bold spans.</summary>
   [GeneratedRegex(@"\*\*[^*\n]+\*\*", RegexOptions.None, 500)]
   private static partial Regex BoldRegex();



   /// <summary>Matches Markdown HTTP/HTTPS links.</summary>
   [GeneratedRegex(@"\[[^\]\n]+\]\(https?://[^)\s]+\)", RegexOptions.None, 500)]
   private static partial Regex MarkdownLinkRegex();



   /// <summary>Matches Markdown inline code spans.</summary>
   [GeneratedRegex(@"`[^`\n]+`", RegexOptions.None, 500)]
   private static partial Regex InlineCodeRegex();



   /// <summary>Matches bullet or numbered Markdown list items.</summary>
   [GeneratedRegex(@"^([-*+]|\d+\.)\s+\S", RegexOptions.None, 500)]
   private static partial Regex ListItemRegex();



   /// <summary>Matches Markdown pipe table separator lines.</summary>
   [GeneratedRegex(@"^\|?[\s:-]+\|[\s|:-]+$", RegexOptions.None, 500)]
   private static partial Regex MarkdownTableSeparatorRegex();



   /// <summary>Matches Swift declaration keywords.</summary>
   [GeneratedRegex(@"\b(func|struct|enum|protocol|extension)\s+\w+", RegexOptions.None, 500)]
   private static partial Regex SwiftDeclRegex();



   /// <summary>Matches Swift guard-let bindings.</summary>
   [GeneratedRegex(@"\bguard\s+let\b", RegexOptions.None, 500)]
   private static partial Regex GuardLetRegex();



   /// <summary>Matches C# namespace or type declarations.</summary>
   [GeneratedRegex(@"(?m)^\s*(?:namespace\s+[\w.]+|(?:public|internal|private)\s+(?:sealed\s+|static\s+|partial\s+)*(?:class|record|struct|interface)\s+\w+)", RegexOptions.None, 500)]
   private static partial Regex CSharpDeclRegex();



   /// <summary>Matches Python function definitions.</summary>
   [GeneratedRegex(@"(?m)^\s*def\s+\w+\s*\(", RegexOptions.None, 500)]
   private static partial Regex PythonDefRegex();



   /// <summary>Matches Python from-import statements.</summary>
   [GeneratedRegex(@"(?m)^\s*from\s+[\w.]+\s+import\s+", RegexOptions.None, 500)]
   private static partial Regex PythonImportRegex();



   /// <summary>Matches JavaScript or TypeScript variable bindings.</summary>
   [GeneratedRegex(@"\b(const|let|var)\s+\w+\s*(:|=)", RegexOptions.None, 500)]
   private static partial Regex JsVarRegex();



   /// <summary>Matches JavaScript function declarations.</summary>
   [GeneratedRegex(@"\bfunction\s+\w+\s*\(", RegexOptions.None, 500)]
   private static partial Regex JsFuncRegex();



   /// <summary>Matches TypeScript interface declarations.</summary>
   [GeneratedRegex(@"\binterface\s+\w+\s*\{", RegexOptions.None, 500)]
   private static partial Regex TsInterfaceRegex();



   /// <summary>Matches SQL SELECT-FROM statements.</summary>
   [GeneratedRegex(@"\bSELECT\b.+\bFROM\b", RegexOptions.IgnoreCase | RegexOptions.Singleline, 500)]
   private static partial Regex SqlSelectRegex();



   /// <summary>Matches SQL DDL and DML statements.</summary>
   [GeneratedRegex(@"\b(CREATE TABLE|INSERT INTO|UPDATE\s+\w+\s+SET|ALTER TABLE)\b", RegexOptions.IgnoreCase, 500)]
   private static partial Regex SqlDmlRegex();



   /// <summary>Matches common shell commands.</summary>
   [GeneratedRegex(@"(?m)^\s*(export\s+\w+=|curl\s+-|git\s+\w+|brew\s+\w+|docker\s+\w+|npm\s+\w+|sudo\s+)", RegexOptions.None, 500)]
   private static partial Regex ShellCommandRegex();



   /// <summary>Matches Rust function definitions.</summary>
   [GeneratedRegex(@"(?m)^\s*fn\s+\w+\s*\(", RegexOptions.None, 500)]
   private static partial Regex RustFnRegex();



   /// <summary>Matches Go package headers.</summary>
   [GeneratedRegex(@"(?m)^package\s+\w+", RegexOptions.None, 500)]
   private static partial Regex GoPackageRegex();



   /// <summary>Matches XML/HTML closing tags.</summary>
   [GeneratedRegex(@"</[a-zA-Z][\w:-]*>", RegexOptions.None, 500)]
   private static partial Regex ClosingTagRegex();
}
