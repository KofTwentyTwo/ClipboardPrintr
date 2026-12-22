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
      ReleaseChannel stable = ReleaseChannel.ParseTag("v2.0.0");
      Assert.Equal("stable", stable.Channel);
      Assert.Equal("clipboardprintr", stable.AppId);
      Assert.False(stable.IsPrerelease);

      ReleaseChannel dev = ReleaseChannel.ParseTag("v2.0.0-alpha.1");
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
      IReadOnlyDictionary<string, string> valid = ReleaseChannel.ParseChecksums($"{hash}  clipboardprintr-stable-Setup.exe\n");
      Assert.Equal(hash, valid["clipboardprintr-stable-Setup.exe"]);

      Assert.Throws<InvalidDataException>(() => ReleaseChannel.ParseChecksums($"{hash}  ../escape.exe\n"));
      Assert.Throws<InvalidDataException>(() => ReleaseChannel.ParseChecksums("short  file.exe\n"));
      Assert.Throws<InvalidDataException>(() => ReleaseChannel.ParseChecksums(string.Empty));
   }
}
