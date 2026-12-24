/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

namespace ClipboardPrintr.Core.Clipboard;

/// <summary>Machine-readable inspection summary emitted by the CLI <c>inspect --json</c> command.</summary>
public sealed record ClipboardInspectionReport(
   ClipboardContentKind Kind,
   string Badge,
   string? Language,
   int LineCount,
   int CharacterCount,
   string? SourceFileName);
