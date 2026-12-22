/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using System.Diagnostics.CodeAnalysis;


namespace ClipboardPrintr.Cli;

/// <summary>Thin console entry point forwarding directly to <see cref="CliRunner"/>.</summary>
[ExcludeFromCodeCoverage(Justification = "Thin OS entry point delegating directly to tested CliRunner.Run.")]
internal static class Program
{
   /// <summary>Runs the ClipboardPrintr CLI with standard process streams.</summary>
   private static int Main(string[] args) => CliRunner.Run(args, Console.In, Console.Out, Console.Error);
}
