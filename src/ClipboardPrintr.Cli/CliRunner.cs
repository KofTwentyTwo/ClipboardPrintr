/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using System.Globalization;
using System.Reflection;
using System.Text.Json;
using ClipboardPrintr.Core.Automation;
using ClipboardPrintr.Core.Clipboard;
using ClipboardPrintr.Core.Formatting;
using KofTwentyTwo.AppKit;


namespace ClipboardPrintr.Cli;

/// <summary>
/// Implements the headless <c>clipboardprintr</c> command-line commands (<c>inspect</c>,
/// <c>format</c>, <c>parse-url</c>, <c>--version</c>, <c>--help</c>) without OS UI coupling.
/// </summary>
public static class CliRunner
{
   /// <summary>Executes a CLI invocation with injectable streams for deterministic testing.</summary>
   public static int Run(string[] args, TextReader stdin, TextWriter stdout, TextWriter stderr)
   {
      ArgumentNullException.ThrowIfNull(args);
      ArgumentNullException.ThrowIfNull(stdin);
      ArgumentNullException.ThrowIfNull(stdout);
      ArgumentNullException.ThrowIfNull(stderr);

      if(args.Length == 0 || args[0] is "-h" or "--help" or "help")
      {
         WriteHelp(stdout);
         return 0;
      }

      if(args[0] is "-v" or "--version" or "version")
      {
         Assembly assembly = Assembly.GetEntryAssembly() ?? typeof(CliRunner).Assembly;
         stdout.WriteLine($"ClipboardPrintr {BuildVersion.Format(assembly)}");
         return 0;
      }

      string command = args[0].ToLowerInvariant();
      return command switch
      {
         "inspect" => RunInspect(args[1..], stdin, stdout, stderr),
         "format" => RunFormat(args[1..], stdin, stdout, stderr),
         "parse-url" => RunParseUrl(args[1..], stdout, stderr),
         _ => Fail(stderr, $"Unknown command '{args[0]}'. Run 'clipboardprintr --help' for usage."),
      };
   }



   /// <summary>Inspects text from a file or stdin and prints its detected kind and metrics.</summary>
   private static int RunInspect(string[] args, TextReader stdin, TextWriter stdout, TextWriter stderr)
   {
      bool asJson = false;
      string? filePath = null;
      foreach(string arg in args)
      {
         if(string.Equals(arg, "--json", StringComparison.OrdinalIgnoreCase))
         {
            asJson = true;
         }
         else if(filePath is null && !arg.StartsWith('-'))
         {
            filePath = arg;
         }
         else
         {
            return Fail(stderr, $"Unexpected argument '{arg}' for inspect.");
         }
      }

      if(!TryReadInput(filePath, stdin, stderr, out string? text, out string? fileName))
      {
         return 1;
      }

      ClipboardInspectionReport report = ContentClassifier.InspectText(text, fileName);
      if(asJson)
      {
         stdout.WriteLine(JsonSerializer.Serialize(report, AppSettingsContext.Default.ClipboardInspectionReport));
      }
      else
      {
         stdout.WriteLine(string.Create(
            CultureInfo.InvariantCulture,
            $"{report.Badge} ({report.LineCount} lines, {report.CharacterCount} chars)"));
      }

      return 0;
   }



   /// <summary>Formats text from a file or stdin into a standalone print-ready HTML document.</summary>
   private static int RunFormat(string[] args, TextReader stdin, TextWriter stdout, TextWriter stderr)
   {
      PrintFormattingOptions options = PrintFormattingOptions.CreateDefault();
      string? inputPath = null;
      string? outputPath = null;

      for(int index = 0; index < args.Length; index++)
      {
         string arg = args[index];
         switch(arg.ToLowerInvariant())
         {
            case "--style":
               if(index + 1 >= args.Length || !Enum.TryParse(args[++index], ignoreCase: true, out TextFormattingStyle style))
               {
                  return Fail(stderr, "Expected --style <auto|document|editorial|code|compact>.");
               }

               options.TextStyle = style;
               break;

            case "--margins":
               if(index + 1 >= args.Length || !Enum.TryParse(args[++index], ignoreCase: true, out MarginPreset margins))
               {
                  return Fail(stderr, "Expected --margins <narrow|standard|wide>.");
               }

               options.Margins = margins;
               break;

            case "--fontsize":
               if(index + 1 >= args.Length || !Enum.TryParse(args[++index], ignoreCase: true, out FontSizePreset fontSize))
               {
                  return Fail(stderr, "Expected --fontsize <small|medium|large|extralarge>.");
               }

               options.FontSize = fontSize;
               break;

            case "--linenumbers":
               options.ShowCodeLineNumbers = true;
               break;

            case "--no-header":
               options.ShowHeader = false;
               break;

            case "--no-page-numbers":
               options.ShowPageNumbers = false;
               break;

            case "--out":
            case "-o":
               if(index + 1 >= args.Length)
               {
                  return Fail(stderr, "Expected an output file path after --out.");
               }

               outputPath = args[++index];
               break;

            default:
               if(inputPath is null && !arg.StartsWith('-'))
               {
                  inputPath = arg;
                  break;
               }

               return Fail(stderr, $"Unexpected argument '{arg}' for format.");
         }
      }

      if(!TryReadInput(inputPath, stdin, stderr, out string? text, out string? fileName))
      {
         return 1;
      }

      ClipboardSnapshot snapshot = ContentClassifier.CreateTextSnapshot(text, fileName);
      string html = PrintDocumentFormatter.FormatHtmlDocument(snapshot, options);
      if(!string.IsNullOrEmpty(outputPath))
      {
         File.WriteAllText(outputPath, html);
      }
      else
      {
         stdout.Write(html);
      }

      return 0;
   }



   /// <summary>Validates and summarizes a <c>clipboardprintr://</c> automation URI.</summary>
   private static int RunParseUrl(string[] args, TextWriter stdout, TextWriter stderr)
   {
      if(args.Length != 1)
      {
         return Fail(stderr, "Expected a single clipboardprintr:// URI argument.");
      }

      UrlCommand? command = UrlCommandParser.Parse(args[0]);
      if(command is null)
      {
         return Fail(stderr, "Invalid or unsupported clipboardprintr:// URI.");
      }

      stdout.WriteLine(string.Create(
         CultureInfo.InvariantCulture,
         $"action={command.Action} direct={command.Direct} overrides={command.Overrides.HasOverrides}"));
      return 0;
   }



   /// <summary>Reads UTF-8 text from <paramref name="filePath"/> or falls back to <paramref name="stdin"/>.</summary>
   private static bool TryReadInput(
      string? filePath,
      TextReader stdin,
      TextWriter stderr,
      out string? text,
      out string? fileName)
   {
      if(string.IsNullOrEmpty(filePath))
      {
         text = stdin.ReadToEnd();
         fileName = null;
         return true;
      }

      if(!File.Exists(filePath))
      {
         stderr.WriteLine($"Input file not found: {filePath}");
         text = null;
         fileName = null;
         return false;
      }

      text = File.ReadAllText(filePath);
      fileName = Path.GetFileName(filePath);
      return true;
   }



   /// <summary>Writes concise usage instructions to <paramref name="stdout"/>.</summary>
   private static void WriteHelp(TextWriter stdout)
   {
      stdout.WriteLine("ClipboardPrintr CLI");
      stdout.WriteLine("Usage:");
      stdout.WriteLine("  clipboardprintr inspect [file] [--json]");
      stdout.WriteLine("  clipboardprintr format [file] [--style <auto|document|editorial|code|compact>] [--margins <narrow|standard|wide>] [--fontsize <small|medium|large|extralarge>] [--linenumbers] [--no-header] [--no-page-numbers] [--out <file.html>]");
      stdout.WriteLine("  clipboardprintr parse-url <clipboardprintr://...>");
      stdout.WriteLine("  clipboardprintr --version");
   }



   /// <summary>Writes an error message to <paramref name="stderr"/> and returns exit code 1.</summary>
   private static int Fail(TextWriter stderr, string message)
   {
      stderr.WriteLine(message);
      return 1;
   }
}
