/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using System.Globalization;


namespace ClipboardPrintr.Core.Clipboard;

/// <summary>Immutable snapshot of classified clipboard or file content ready for formatting.</summary>
public sealed record ClipboardSnapshot(
   ClipboardContentKind Kind,
   string Title,
   string Subtitle,
   string? Language = null,
   string? Text = null,
   string? RawHtml = null,
   string? SourceFileName = null,
   IReadOnlyList<string>? FilePaths = null,
   IReadOnlyList<string>? ImageDataUris = null,
   bool HasLandscapeImage = false)
{
   /// <summary>Represents an empty clipboard with no printable content.</summary>
   public static ClipboardSnapshot Empty { get; } = new(
      ClipboardContentKind.Empty,
      "Clipboard is Empty",
      "Copy text, photos, PDFs, or files to print");



   /// <summary>Whether this snapshot holds no printable content.</summary>
   public bool IsEmpty => Kind == ClipboardContentKind.Empty;



   /// <summary>Human-readable badge matching the macOS app's content badge labels.</summary>
   public string DisplayBadge => Kind switch
   {
      ClipboardContentKind.Empty => "Empty",
      ClipboardContentKind.PlainText => "Plain Text",
      ClipboardContentKind.Markdown => "Markdown",
      ClipboardContentKind.Code => string.IsNullOrWhiteSpace(Language) ? "Source Code" : $"Code ({Language})",
      ClipboardContentKind.Json => "JSON",
      ClipboardContentKind.Tabular => "Table",
      ClipboardContentKind.Url => "Web Link",
      ClipboardContentKind.RichText => "Rich Text",
      ClipboardContentKind.Html => "Web / HTML",
      ClipboardContentKind.Image => ImageDataUris is { Count: > 1 }
         ? string.Create(CultureInfo.InvariantCulture, $"{ImageDataUris.Count} Images")
         : "Image",
      ClipboardContentKind.Pdf => "PDF",
      ClipboardContentKind.FileList => FilePaths is { Count: 1 }
         ? "1 File"
         : string.Create(CultureInfo.InvariantCulture, $"{FilePaths?.Count ?? 0} Files"),
      _ => "Content",
   };
}

