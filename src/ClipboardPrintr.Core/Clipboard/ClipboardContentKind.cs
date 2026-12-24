/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

namespace ClipboardPrintr.Core.Clipboard;

/// <summary>Detected category of clipboard or file content for smart print formatting.</summary>
public enum ClipboardContentKind
{
   /// <summary>No printable data on the clipboard.</summary>
   Empty = 0,



   /// <summary>Plain prose text.</summary>
   PlainText = 1,



   /// <summary>Markdown document with headings, lists, links, tables, or fenced code.</summary>
   Markdown = 2,



   /// <summary>Source code in a detected or generic programming language.</summary>
   Code = 3,



   /// <summary>Valid JSON object or array.</summary>
   Json = 4,



   /// <summary>Tab-separated or comma-separated tabular data.</summary>
   Tabular = 5,



   /// <summary>Single web or mailto link.</summary>
   Url = 6,



   /// <summary>Rich text formatted content.</summary>
   RichText = 7,



   /// <summary>HTML fragment or web page selection.</summary>
   Html = 8,



   /// <summary>One or more bitmap images or image files.</summary>
   Image = 9,



   /// <summary>PDF document.</summary>
   Pdf = 10,



   /// <summary>List of copied file paths.</summary>
   FileList = 11,
}
