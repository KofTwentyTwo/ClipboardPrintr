/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

namespace ClipboardPrintr.Core.Formatting;

/// <summary>Typography and layout preset applied when formatting clipboard text for printing.</summary>
public enum TextFormattingStyle
{
   /// <summary>Detects Markdown, JSON, source code, tables, URLs, and prose automatically.</summary>
   Auto = 0,



   /// <summary>Modern sans-serif document typography.</summary>
   Document = 1,



   /// <summary>Classic editorial serif typography for reading.</summary>
   Editorial = 2,



   /// <summary>Monospace typography with syntax highlighting.</summary>
   Code = 3,



   /// <summary>Tighter line height and margins to fit more lines per page.</summary>
   Compact = 4,
}
