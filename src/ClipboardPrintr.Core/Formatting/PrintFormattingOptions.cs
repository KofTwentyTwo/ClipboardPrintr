/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using System.Text.Json.Serialization;
using KofTwentyTwo.AppKit.Settings;


namespace ClipboardPrintr.Core.Formatting;

/// <summary>Formatting and layout options applied to clipboard print jobs.</summary>
public sealed class PrintFormattingOptions : ISanitizable
{
   /// <summary>Creates a fresh set of default formatting options.</summary>
   public static PrintFormattingOptions CreateDefault() => new();



   /// <summary>Typography and layout style.</summary>
   public TextFormattingStyle TextStyle { get; set; } = TextFormattingStyle.Auto;



   /// <summary>Base font size preset.</summary>
   public FontSizePreset FontSize { get; set; } = FontSizePreset.Medium;



   /// <summary>Page margin preset.</summary>
   public MarginPreset Margins { get; set; } = MarginPreset.Standard;



   /// <summary>Image scaling mode for screenshots and photos.</summary>
   public ImageScalingMode ImageScaling { get; set; } = ImageScalingMode.Fit;



   /// <summary>Page orientation preference.</summary>
   public PageOrientationPreference Orientation { get; set; } = PageOrientationPreference.Auto;



   /// <summary>Whether to render a subtle document header with title and timestamp.</summary>
   public bool ShowHeader { get; set; } = true;



   /// <summary>Whether to include page numbers in the print footer.</summary>
   public bool ShowPageNumbers { get; set; } = true;



   /// <summary>Whether to render Markdown headings, tables, lists, and code blocks.</summary>
   public bool RenderMarkdown { get; set; } = true;



   /// <summary>Whether to pretty-print valid JSON objects and arrays.</summary>
   public bool PrettyPrintJson { get; set; } = true;



   /// <summary>Whether to convert light-on-dark HTML/rich text into readable dark ink.</summary>
   public bool NormalizeDarkColors { get; set; } = true;



   /// <summary>Whether to prefix source code and JSON output with line numbers.</summary>
   public bool ShowCodeLineNumbers { get; set; }



   /// <summary>Whether to draw a thin border around printed images.</summary>
   public bool ImageBorder { get; set; }



   /// <summary>Returns the margin size in inches for the configured <see cref="Margins"/>.</summary>
   [JsonIgnore]
   public double MarginInches => Margins switch
   {
      MarginPreset.Narrow => 0.5,
      MarginPreset.Wide => 1.0,
      _ => 0.75,
   };



   /// <summary>Returns the margin size in typographic points (72 pt = 1 inch).</summary>
   [JsonIgnore]
   public double MarginPoints => MarginInches * 72.0;



   /// <summary>Returns the base body font size in points.</summary>
   [JsonIgnore]
   public double BodyPointSize => FontSize switch
   {
      FontSizePreset.Small => 10.0,
      FontSizePreset.Large => 13.5,
      FontSizePreset.ExtraLarge => 16.0,
      _ => 11.5,
   };



   /// <summary>Returns the monospace code font size in points.</summary>
   [JsonIgnore]
   public double CodePointSize => FontSize switch
   {
      FontSizePreset.Small => 8.5,
      FontSizePreset.Large => 11.0,
      FontSizePreset.ExtraLarge => 13.0,
      _ => 9.5,
   };



   /// <summary>Creates a deep value copy of these options.</summary>
   public PrintFormattingOptions Clone() => new()
   {
      TextStyle = TextStyle,
      FontSize = FontSize,
      Margins = Margins,
      ImageScaling = ImageScaling,
      Orientation = Orientation,
      ShowHeader = ShowHeader,
      ShowPageNumbers = ShowPageNumbers,
      RenderMarkdown = RenderMarkdown,
      PrettyPrintJson = PrettyPrintJson,
      NormalizeDarkColors = NormalizeDarkColors,
      ShowCodeLineNumbers = ShowCodeLineNumbers,
      ImageBorder = ImageBorder,
   };



   /// <summary>Clamps any out-of-range enum values back to safe defaults.</summary>
   public void Sanitize()
   {
      if(!Enum.IsDefined(TextStyle))
      {
         TextStyle = TextFormattingStyle.Auto;
      }

      if(!Enum.IsDefined(FontSize))
      {
         FontSize = FontSizePreset.Medium;
      }

      if(!Enum.IsDefined(Margins))
      {
         Margins = MarginPreset.Standard;
      }

      if(!Enum.IsDefined(ImageScaling))
      {
         ImageScaling = ImageScalingMode.Fit;
      }

      if(!Enum.IsDefined(Orientation))
      {
         Orientation = PageOrientationPreference.Auto;
      }
   }
}
