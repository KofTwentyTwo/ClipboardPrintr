/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using System.Text;
using ClipboardPrintr.Core.Automation;
using ClipboardPrintr.Core.Clipboard;
using ClipboardPrintr.Core.Formatting;
using ClipboardPrintr.Core.Updates;


namespace ClipboardPrintr.Core.Tests;

/// <summary>
/// Deterministic parser fuzz suite (K22-TEST-25): exercises 3,000 generated inputs across
/// untrusted clipboard text/HTML, URI commands, and SHA256SUMS manifests to guarantee
/// bounded execution and fail-closed behavior with zero unhandled exceptions.
/// </summary>
public sealed class ParserFuzzTests
{
   /// <summary>Alphabet covering punctuation, HTML tags, Markdown cues, and control characters.</summary>
   private const string Alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 \t\r\n<>\"'`#*-_|[]{}:;/?=&%\\!@";



   /// <summary>Fuzzes classifier, HTML formatter, URL parser, and checksum parser with 3,000 deterministic inputs.</summary>
   [Fact]
   [Trait("Category", "Fuzz")]
   public void UntrustedParsersHandleThreeThousandGeneratedInputsSafely()
   {
      var random = new Random(20261222);
      PrintFormattingOptions options = PrintFormattingOptions.CreateDefault();

      for(int iteration = 0; iteration < 3000; iteration++)
      {
         string payload = NextString(random, random.Next(0, 240));
         ClipboardSnapshot snapshot = ContentClassifier.CreateTextSnapshot(payload);
         string html = PrintDocumentFormatter.FormatHtmlDocument(snapshot, options);
         Assert.Contains("<!DOCTYPE html>", html, StringComparison.Ordinal);

         string sanitized = PrintDocumentFormatter.SanitizeClipboardHtml(payload);
         Assert.DoesNotContain("<script>", sanitized, StringComparison.OrdinalIgnoreCase);

         _ = UrlCommandParser.Parse($"clipboardprintr://print?{payload}");

         try
         {
            _ = ReleaseChannel.ParseChecksums(payload);
         }
         catch(InvalidDataException)
         {
            // Expected fail-closed rejection on malformed checksum manifests.
         }
      }
   }



   /// <summary>Generates a deterministic pseudo-random string of <paramref name="length"/> characters.</summary>
   private static string NextString(Random random, int length)
   {
      var builder = new StringBuilder(length);
      for(int index = 0; index < length; index++)
      {
         builder.Append(Alphabet[random.Next(Alphabet.Length)]);
      }

      return builder.ToString();
   }
}
