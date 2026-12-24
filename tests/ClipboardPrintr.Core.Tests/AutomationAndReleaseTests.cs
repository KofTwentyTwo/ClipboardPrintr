/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using ClipboardPrintr.Core.Automation;
using ClipboardPrintr.Core.Formatting;
using ClipboardPrintr.Core.Updates;


namespace ClipboardPrintr.Core.Tests;

/// <summary>Verifies URL command parsing, settings sanitization, and two-channel release validation.</summary>
public sealed class AutomationAndReleaseTests
{
   /// <summary>Default print URI parses cleanly without overrides.</summary>
   [Fact]
   public void ParseDefaultPrintCommand()
   {
      UrlCommand? command = UrlCommandParser.Parse("clipboardprintr://print");
      Assert.NotNull(command);
      Assert.Equal(UrlCommandAction.PrintClipboard, command.Action);
      Assert.False(command.Direct);
      Assert.False(command.Overrides.HasOverrides);
   }



   /// <summary>Print URI with inline text and formatting overrides applies all fields.</summary>
   [Fact]
   public void ParsePrintTextWithOverrides()
   {
      UrlCommand? command = UrlCommandParser.Parse(
         "clipboardprintr://print?direct=true&style=code&margins=narrow&fontsize=large&linenumbers=true&header=false&pagenumbers=false&text=Hello%20World&title=Note");
      Assert.NotNull(command);
      Assert.Equal(UrlCommandAction.PrintText, command.Action);
      Assert.True(command.Direct);
      Assert.Equal("Hello World", command.Text);
      Assert.Equal("Note", command.Title);

      PrintFormattingOptions merged = command.Overrides.ApplyTo(PrintFormattingOptions.CreateDefault());
      Assert.Equal(TextFormattingStyle.Code, merged.TextStyle);
      Assert.Equal(MarginPreset.Narrow, merged.Margins);
      Assert.Equal(FontSizePreset.Large, merged.FontSize);
      Assert.True(merged.ShowCodeLineNumbers);
      Assert.False(merged.ShowHeader);
      Assert.False(merged.ShowPageNumbers);
   }



   /// <summary>Unknown URL schemes and unknown actions fail closed.</summary>
   [Theory]
   [InlineData("https://example.com/print")]
   [InlineData("clipboardprintr://unknown")]
   [InlineData("")]
   public void ParseRejectsUnsupportedUrls(string input)
   {
      Assert.Null(UrlCommandParser.Parse(input));
   }



   /// <summary>Settings sanitization clamps invalid enum and hotkey values to defaults.</summary>
   [Fact]
   public void AppSettingsSanitizeRepairsInvalidValues()
   {
      var settings = new AppSettings
      {
         HotkeyModifiers = 0,
         HotkeyVirtualKey = 0,
         Formatting = new PrintFormattingOptions
         {
            TextStyle = (TextFormattingStyle)99,
            Margins = (MarginPreset)99,
         },
      };
      settings.Sanitize();
      Assert.Equal(AppSettings.DefaultHotkeyModifiers, settings.HotkeyModifiers);
      Assert.Equal(AppSettings.DefaultHotkeyVirtualKey, settings.HotkeyVirtualKey);
      Assert.Equal(TextFormattingStyle.Auto, settings.Formatting.TextStyle);
      Assert.Equal(MarginPreset.Standard, settings.Formatting.Margins);
   }



   /// <summary>ReleaseChannel supports only dev and stable channels and rejects nightly/staging.</summary>
   [Fact]
   public void ReleaseChannelEnforcesTwoChannelPolicy()
   {
      var stable = ReleaseChannel.ParseTag("v2.0.0");
      Assert.Equal("stable", stable.Channel);
      Assert.Equal("clipboardprintr", stable.AppId);
      Assert.False(stable.IsPrerelease);

      var dev = ReleaseChannel.ParseTag("v2.0.0-alpha.1");
      Assert.Equal("dev", dev.Channel);
      Assert.Equal("clipboardprintr-dev", dev.AppId);
      Assert.True(dev.IsPrerelease);

      Assert.Throws<FormatException>(() => ReleaseChannel.ParseTag("v2.0.0-nightly.20261222"));
      Assert.Throws<FormatException>(() => ReleaseChannel.ParseTag("v2.0.0-staging.1"));
      Assert.Throws<FormatException>(() => ReleaseChannel.ParseTag("2.0.0"));
   }



   /// <summary>SHA256SUMS parser accepts valid lines and rejects malformed or traversal entries.</summary>
   [Fact]
   public void ReleaseChannelChecksumsFailClosedOnTampering()
   {
      string hash = new('a', 64);
      IReadOnlyDictionary<string, string> valid = ReleaseChannel.ParseChecksums($"{hash}  clipboardprintr-stable-Setup.exe\r\n\r\n");
      Assert.Equal(hash, valid["clipboardprintr-stable-Setup.exe"]);

      Assert.Throws<InvalidDataException>(() => ReleaseChannel.ParseChecksums($"{hash}  ../escape.exe\n"));
      Assert.Throws<InvalidDataException>(() => ReleaseChannel.ParseChecksums($"{hash}  a.exe\n{hash}  a.exe\n"));
      Assert.Throws<InvalidDataException>(() => ReleaseChannel.ParseChecksums("short  file.exe\n"));
      Assert.Throws<InvalidDataException>(() => ReleaseChannel.ParseChecksums(new string('a', ReleaseChannel.MaximumManifestBytes + 1)));
      Assert.Throws<InvalidDataException>(() => ReleaseChannel.ParseChecksums(string.Empty));
   }



   /// <summary>AppIdentity, AppSettings, PrintFormattingOptions, and ReleaseChannel properties behave as specified.</summary>
   [Fact]
   public void IdentitySettingsFormattingAndChannelPropertiesCoverAllBranches()
   {
      Assert.Equal("clipboardprintr", AppIdentity.CreateInfo(false).Id);
      Assert.Equal("clipboardprintr-dev", AppIdentity.CreateInfo(true).Id);
      Assert.NotNull(AppIdentity.Info);
      Assert.NotNull(AppIdentity.Paths);
      Assert.NotNull(AppIdentity.SettingsStore);
      Assert.NotNull(AppIdentity.CreateLog());

      var settings = new AppSettings { StartWithWindows = true, HotkeyVirtualKey = 0xFF, Formatting = null! };
      Assert.True(settings.StartWithWindows);
      settings.Sanitize();
      Assert.Equal(AppSettings.DefaultHotkeyVirtualKey, settings.HotkeyVirtualKey);

      var opts = new PrintFormattingOptions
      {
         Margins = MarginPreset.Wide,
         FontSize = FontSizePreset.ExtraLarge,
      };
      Assert.Equal(72.0, opts.MarginPoints);
      Assert.Equal(16.0, opts.BodyPointSize);
      Assert.Equal(13.0, opts.CodePointSize);
      opts.Margins = MarginPreset.Narrow;
      Assert.Equal(0.5, opts.MarginInches);
      opts.FontSize = FontSizePreset.Large;
      Assert.Equal(13.5, opts.BodyPointSize);
      Assert.Equal(11.0, opts.CodePointSize);
      opts.FontSize = FontSizePreset.Small;
      Assert.Equal(10.0, opts.BodyPointSize);
      Assert.Equal(8.5, opts.CodePointSize);
      opts.FontSize = (FontSizePreset)99;
      opts.ImageScaling = (ImageScalingMode)99;
      opts.Orientation = (PageOrientationPreference)99;
      opts.Sanitize();
      Assert.Equal(FontSizePreset.Medium, opts.FontSize);

      var dev = ReleaseChannel.ParseTag("v1.2.3-rc.1");
      Assert.Equal("ClipboardPrintr Dev", dev.DisplayName);
      Assert.Equal("1.2.3-rc.1", dev.Version);
      Assert.Equal(1, dev.Major);
      Assert.Equal(2, dev.Minor);
      Assert.Equal(3, dev.Patch);
      Assert.Equal("rc.1", dev.Prerelease);
      Assert.Equal("releases.dev.json", dev.FeedFileName);
   }



   /// <summary>UrlCommandParser parses settings URIs, path actions, and every formatting override token.</summary>
   [Fact]
   public void UrlCommandParserCoversAllTokensAndErrorCases()
   {
      Assert.Null(UrlCommandParser.Parse((string?)null));
      Assert.Null(UrlCommandParser.Parse((Uri?)null));
      Assert.Null(UrlCommandParser.Parse("clipboardprintr://" + new string('a', 70000)));
      Assert.Null(UrlCommandParser.Parse("not a uri"));

      Assert.Equal(UrlCommandAction.OpenSettings, UrlCommandParser.Parse("clipboardprintr://settings")?.Action);
      Assert.Equal(UrlCommandAction.OpenSettings, UrlCommandParser.Parse("clipboardprintr:/preferences")?.Action);
      Assert.Equal(UrlCommandAction.PrintClipboard, UrlCommandParser.Parse("clipboardprintr://")?.Action);

      string[] combos =
      [
         "clipboardprintr://print?&&noval&style=auto&fontsize=small&margins=standard&imagescaling=fit&orientation=auto&direct=yes",
         "clipboardprintr://print?style=document&fontsize=medium&margins=wide&imagescaling=fill&orientation=portrait&direct=no",
         "clipboardprintr://print?style=editorial&fontsize=extralarge&imagescaling=actualsize&orientation=landscape&direct=maybe",
         "clipboardprintr://print?style=compact",
      ];
      foreach(string uri in combos)
      {
         UrlCommand? parsed = UrlCommandParser.Parse(uri);
         Assert.NotNull(parsed);
         Assert.True(parsed.Overrides.HasOverrides);
         Assert.NotNull(parsed.Overrides.ApplyTo(PrintFormattingOptions.CreateDefault()));
      }
   }
}
