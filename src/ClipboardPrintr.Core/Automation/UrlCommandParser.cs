/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using ClipboardPrintr.Core.Formatting;


namespace ClipboardPrintr.Core.Automation;

/// <summary>
/// Parses <c>clipboardprintr://</c> automation URIs with exact parity to the macOS
/// <c>URLCommandHandler</c>. Unknown schemes or actions return <c>null</c>.
/// </summary>
public static class UrlCommandParser
{
   /// <summary>Maximum URI length accepted from external callers.</summary>
   private const int MaximumUriLength = 65536;



   /// <summary>Parses a raw URI string into a <see cref="UrlCommand"/>, or returns <c>null</c> if invalid.</summary>
   public static UrlCommand? Parse(string? rawUri)
   {
      if(string.IsNullOrWhiteSpace(rawUri) || rawUri.Length > MaximumUriLength)
      {
         return null;
      }

      return Uri.TryCreate(rawUri, UriKind.Absolute, out Uri? uri) ? Parse(uri) : null;
   }



   /// <summary>Parses a <see cref="Uri"/> into a <see cref="UrlCommand"/>, or returns <c>null</c> if invalid.</summary>
   public static UrlCommand? Parse(Uri? uri)
   {
      if(uri is null || !uri.Scheme.Equals("clipboardprintr", StringComparison.OrdinalIgnoreCase))
      {
         return null;
      }

      string action = !string.IsNullOrEmpty(uri.Host)
         ? uri.Host.ToLowerInvariant()
         : uri.AbsolutePath.Trim('/').ToLowerInvariant();
      Dictionary<string, string> query = ParseQuery(uri.Query);

      switch(action)
      {
         case "":
         case "print":
            bool direct = ParseBool(query.GetValueOrDefault("direct")) ?? false;
            UrlFormattingOverrides overrides = ParseOverrides(query);
            if(query.TryGetValue("text", out string? text) && !string.IsNullOrEmpty(text))
            {
               return new UrlCommand(UrlCommandAction.PrintText, direct, overrides, text, query.GetValueOrDefault("title"));
            }

            return new UrlCommand(UrlCommandAction.PrintClipboard, direct, overrides);

         case "settings":
         case "preferences":
            return new UrlCommand(UrlCommandAction.OpenSettings, false, UrlFormattingOverrides.Empty);

         default:
            return null;
      }
   }



   /// <summary>Parses URL-encoded query parameters into a case-insensitive lookup dictionary.</summary>
   private static Dictionary<string, string> ParseQuery(string query)
   {
      var result = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
      if(string.IsNullOrEmpty(query))
      {
         return result;
      }

      ReadOnlySpan<char> span = query.AsSpan();
      if(span[0] == '?')
      {
         span = span[1..];
      }

      foreach(Range part in span.Split('&'))
      {
         ReadOnlySpan<char> segment = span[part];
         if(segment.IsEmpty)
         {
            continue;
         }

         int equals = segment.IndexOf('=');
         if(equals <= 0)
         {
            continue;
         }

         string key = Uri.UnescapeDataString(segment[..equals].ToString().Replace('+', ' '));
         string value = Uri.UnescapeDataString(segment[(equals + 1)..].ToString().Replace('+', ' '));
         result[key.ToLowerInvariant()] = value;
      }

      return result;
   }



   /// <summary>Maps supported formatting override query parameters into a <see cref="UrlFormattingOverrides"/> instance.</summary>
   private static UrlFormattingOverrides ParseOverrides(Dictionary<string, string> query) => new(
      TextStyle: ParseStyle(query.GetValueOrDefault("style")),
      FontSize: ParseFontSize(query.GetValueOrDefault("fontsize")),
      Margins: ParseMargins(query.GetValueOrDefault("margins")),
      ImageScaling: ParseImageScaling(query.GetValueOrDefault("imagescaling")),
      Orientation: ParseOrientation(query.GetValueOrDefault("orientation")),
      ShowHeader: ParseBool(query.GetValueOrDefault("header")),
      ShowPageNumbers: ParseBool(query.GetValueOrDefault("pagenumbers")),
      ShowCodeLineNumbers: ParseBool(query.GetValueOrDefault("linenumbers")));



   /// <summary>Parses a text formatting style token.</summary>
   private static TextFormattingStyle? ParseStyle(string? value) => value?.ToLowerInvariant() switch
   {
      "auto" => TextFormattingStyle.Auto,
      "document" => TextFormattingStyle.Document,
      "editorial" => TextFormattingStyle.Editorial,
      "code" => TextFormattingStyle.Code,
      "compact" => TextFormattingStyle.Compact,
      _ => null,
   };



   /// <summary>Parses a font size preset token.</summary>
   private static FontSizePreset? ParseFontSize(string? value) => value?.ToLowerInvariant() switch
   {
      "small" => FontSizePreset.Small,
      "medium" => FontSizePreset.Medium,
      "large" => FontSizePreset.Large,
      "extralarge" => FontSizePreset.ExtraLarge,
      _ => null,
   };



   /// <summary>Parses a page margin preset token.</summary>
   private static MarginPreset? ParseMargins(string? value) => value?.ToLowerInvariant() switch
   {
      "narrow" => MarginPreset.Narrow,
      "standard" => MarginPreset.Standard,
      "wide" => MarginPreset.Wide,
      _ => null,
   };



   /// <summary>Parses an image scaling mode token.</summary>
   private static ImageScalingMode? ParseImageScaling(string? value) => value?.ToLowerInvariant() switch
   {
      "fit" => ImageScalingMode.Fit,
      "fill" => ImageScalingMode.Fill,
      "actualsize" => ImageScalingMode.ActualSize,
      _ => null,
   };



   /// <summary>Parses a page orientation preference token.</summary>
   private static PageOrientationPreference? ParseOrientation(string? value) => value?.ToLowerInvariant() switch
   {
      "auto" => PageOrientationPreference.Auto,
      "portrait" => PageOrientationPreference.Portrait,
      "landscape" => PageOrientationPreference.Landscape,
      _ => null,
   };



   /// <summary>Parses common boolean query tokens.</summary>
   private static bool? ParseBool(string? value) => value?.ToLowerInvariant() switch
   {
      "1" or "true" or "yes" or "on" => true,
      "0" or "false" or "no" or "off" => false,
      _ => null,
   };
}
