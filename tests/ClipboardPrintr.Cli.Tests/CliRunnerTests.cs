/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

namespace ClipboardPrintr.Cli.Tests;

/// <summary>Verifies every command, option, and error path in <see cref="CliRunner"/>.</summary>
public sealed class CliRunnerTests
{
   /// <summary>Help and version flags succeed with expected output.</summary>
   [Fact]
   public void HelpAndVersionSucceed()
   {
      using var stdout = new StringWriter();
      using var stderr = new StringWriter();
      Assert.Equal(0, CliRunner.Run(["--help"], TextReader.Null, stdout, stderr));
      Assert.Contains("ClipboardPrintr CLI", stdout.ToString(), StringComparison.Ordinal);

      using var verOut = new StringWriter();
      Assert.Equal(0, CliRunner.Run(["--version"], TextReader.Null, verOut, stderr));
      Assert.Contains("ClipboardPrintr", verOut.ToString(), StringComparison.Ordinal);
   }



   /// <summary>Inspect supports plain and JSON output from stdin and files.</summary>
   [Fact]
   public void InspectClassifiesStdinAndFiles()
   {
      using var stdin = new StringReader("{\"ok\":true}");
      using var stdout = new StringWriter();
      using var stderr = new StringWriter();
      Assert.Equal(0, CliRunner.Run(["inspect", "--json"], stdin, stdout, stderr));
      Assert.Contains("\"Badge\": \"JSON\"", stdout.ToString(), StringComparison.Ordinal);

      string temp = Path.GetTempFileName();
      try
      {
         File.WriteAllText(temp, "Hello from file");
         using var fileOut = new StringWriter();
         Assert.Equal(0, CliRunner.Run(["inspect", temp], TextReader.Null, fileOut, stderr));
         Assert.Contains("Plain Text", fileOut.ToString(), StringComparison.Ordinal);
      }
      finally
      {
         File.Delete(temp);
      }
   }



   /// <summary>Format renders styled HTML to stdout or a destination file.</summary>
   [Fact]
   public void FormatWritesHtmlWithFlags()
   {
      string outputFile = Path.Combine(Path.GetTempPath(), $"cp-cli-{Guid.NewGuid():N}.html");
      try
      {
         using var stdin = new StringReader("let x = 1\nlet y = 2");
         using var stdout = new StringWriter();
         using var stderr = new StringWriter();
         int exitCode = CliRunner.Run(
            ["format", "--style", "code", "--margins", "narrow", "--fontsize", "large", "--linenumbers", "--no-header", "--no-page-numbers", "--out", outputFile],
            stdin,
            stdout,
            stderr);
         Assert.Equal(0, exitCode);
         string html = File.ReadAllText(outputFile);
         Assert.Contains("line-num", html, StringComparison.Ordinal);
         Assert.Contains("margin: 0.5in", html, StringComparison.Ordinal);
      }
      finally
      {
         if(File.Exists(outputFile))
         {
            File.Delete(outputFile);
         }
      }
   }



   /// <summary>Parse-url reports valid commands and fails closed on invalid URIs.</summary>
   [Fact]
   public void ParseUrlValidatesCommands()
   {
      using var stdout = new StringWriter();
      using var stderr = new StringWriter();
      Assert.Equal(0, CliRunner.Run(["parse-url", "clipboardprintr://print?direct=true&style=code"], TextReader.Null, stdout, stderr));
      Assert.Contains("action=PrintClipboard direct=True overrides=True", stdout.ToString(), StringComparison.Ordinal);

      Assert.Equal(1, CliRunner.Run(["parse-url"], TextReader.Null, stdout, stderr));
      Assert.Equal(1, CliRunner.Run(["parse-url", "https://example.com"], TextReader.Null, stdout, stderr));
      Assert.Equal(1, CliRunner.Run(["unknown"], TextReader.Null, stdout, stderr));
   }



   /// <summary>Inspect and format cover stdout rendering, positional files, and every invalid option path.</summary>
   [Fact]
   public void InspectAndFormatCoverStdoutAndErrorPaths()
   {
      using var stdout = new StringWriter();
      using var stderr = new StringWriter();
      string missingFile = Path.Combine(Path.GetTempPath(), $"cp-missing-{Guid.NewGuid():N}.txt");

      Assert.Equal(0, CliRunner.Run([], TextReader.Null, stdout, stderr));
      Assert.Equal(1, CliRunner.Run(["inspect", "--bogus"], TextReader.Null, stdout, stderr));
      Assert.Equal(1, CliRunner.Run(["inspect", missingFile], TextReader.Null, stdout, stderr));

      Assert.Equal(1, CliRunner.Run(["format", "--style"], TextReader.Null, stdout, stderr));
      Assert.Equal(1, CliRunner.Run(["format", "--style", "invalid"], TextReader.Null, stdout, stderr));
      Assert.Equal(1, CliRunner.Run(["format", "--margins", "invalid"], TextReader.Null, stdout, stderr));
      Assert.Equal(1, CliRunner.Run(["format", "--fontsize", "invalid"], TextReader.Null, stdout, stderr));
      Assert.Equal(1, CliRunner.Run(["format", "--out"], TextReader.Null, stdout, stderr));
      Assert.Equal(1, CliRunner.Run(["format", "--unknown"], TextReader.Null, stdout, stderr));
      Assert.Equal(1, CliRunner.Run(["format", missingFile], TextReader.Null, stdout, stderr));

      string temp = Path.GetTempFileName();
      try
      {
         File.WriteAllText(temp, "Hello stdout");
         using var htmlOut = new StringWriter();
         Assert.Equal(0, CliRunner.Run(["format", temp], TextReader.Null, htmlOut, stderr));
         Assert.Contains("<!DOCTYPE html>", htmlOut.ToString(), StringComparison.Ordinal);
      }
      finally
      {
         File.Delete(temp);
      }
   }
}
