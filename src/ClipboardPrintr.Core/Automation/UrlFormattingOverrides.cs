/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using ClipboardPrintr.Core.Formatting;


namespace ClipboardPrintr.Core.Automation;

/// <summary>Optional formatting overrides parsed from <c>clipboardprintr://</c> query parameters.</summary>
public sealed record UrlFormattingOverrides(
   TextFormattingStyle? TextStyle = null,
   FontSizePreset? FontSize = null,
   MarginPreset? Margins = null,
   ImageScalingMode? ImageScaling = null,
   PageOrientationPreference? Orientation = null,
   bool? ShowHeader = null,
   bool? ShowPageNumbers = null,
   bool? ShowCodeLineNumbers = null)
{
   /// <summary>An empty override set that leaves base options unchanged.</summary>
   public static UrlFormattingOverrides Empty { get; } = new();



   /// <summary>Whether any override property was explicitly supplied.</summary>
   public bool HasOverrides =>
      TextStyle.HasValue
      || FontSize.HasValue
      || Margins.HasValue
      || ImageScaling.HasValue
      || Orientation.HasValue
      || ShowHeader.HasValue
      || ShowPageNumbers.HasValue
      || ShowCodeLineNumbers.HasValue;



   /// <summary>Returns a copy of <paramref name="baseOptions"/> with non-null overrides applied.</summary>
   public PrintFormattingOptions ApplyTo(PrintFormattingOptions baseOptions)
   {
      ArgumentNullException.ThrowIfNull(baseOptions);
      PrintFormattingOptions copy = baseOptions.Clone();
      if(TextStyle.HasValue)
      {
         copy.TextStyle = TextStyle.Value;
      }

      if(FontSize.HasValue)
      {
         copy.FontSize = FontSize.Value;
      }

      if(Margins.HasValue)
      {
         copy.Margins = Margins.Value;
      }

      if(ImageScaling.HasValue)
      {
         copy.ImageScaling = ImageScaling.Value;
      }

      if(Orientation.HasValue)
      {
         copy.Orientation = Orientation.Value;
      }

      if(ShowHeader.HasValue)
      {
         copy.ShowHeader = ShowHeader.Value;
      }

      if(ShowPageNumbers.HasValue)
      {
         copy.ShowPageNumbers = ShowPageNumbers.Value;
      }

      if(ShowCodeLineNumbers.HasValue)
      {
         copy.ShowCodeLineNumbers = ShowCodeLineNumbers.Value;
      }

      copy.Sanitize();
      return copy;
   }
}
