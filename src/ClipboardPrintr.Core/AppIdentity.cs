/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using System.Reflection;
using KofTwentyTwo.AppKit;
using KofTwentyTwo.AppKit.Logging;
using KofTwentyTwo.AppKit.Settings;


namespace ClipboardPrintr.Core;

/// <summary>
/// Application identity declared once and shared by the desktop app, CLI, and tests.
/// Prerelease builds isolate their settings and logs under <c>clipboardprintr-dev</c>;
/// stable builds use <c>clipboardprintr</c>.
/// </summary>
public static class AppIdentity
{
   /// <summary>Whether the running assembly was built as a prerelease (<c>dev</c>) channel build.</summary>
   public static bool IsDevChannel { get; } = Assembly.GetEntryAssembly() is { } entry && BuildVersion.IsPrerelease(entry);



   /// <summary>Application metadata: id, display name, links, brand, and attributions.</summary>
   public static AppInfo Info { get; } = CreateInfo(IsDevChannel);



   /// <summary>Per-user data locations derived from <see cref="Info"/>.</summary>
   public static AppPaths Paths { get; } = new(Info);



   /// <summary>Loads and saves <see cref="AppSettings"/> at <see cref="AppPaths.SettingsFile"/>.</summary>
   public static SettingsStore<AppSettings> SettingsStore { get; } = new(Paths.SettingsFile, AppSettingsContext.Default.AppSettings);



   /// <summary>Builds channel-specific application metadata for <paramref name="devChannel"/>.</summary>
   public static AppInfo CreateInfo(bool devChannel) => new()
   {
      Id = devChannel ? "clipboardprintr-dev" : "clipboardprintr",
      DisplayName = devChannel ? "ClipboardPrintr Dev" : "ClipboardPrintr",
      Tagline = "Smart-format and print whatever is on your clipboard",
      Description = "Format and print clipboard text, Markdown, source code, JSON, tables, HTML, images, PDFs, or files locally with a single shortcut.",
      RepositoryUrl = new Uri("https://git.kof22.com/KofTwentyTwo/ClipboardPrintr"),
      Author = "James Maes",
      Copyright = "Copyright (c) 2026 James Maes",
      Brand = new AppBrand
      {
         GradientStart = "#1D4ED8",
         GradientEnd = "#1E3A8A",
         IconSvgPath = "Assets/Brand/app-icon.svg",
         IconIcoPath = "Assets/Brand/app.ico",
      },
      Attributions =
      [
         new("KofTwentyTwo.AppKit", "MIT License"),
         new("CommunityToolkit.Mvvm", "MIT License"),
         new("H.NotifyIcon.WinUI", "MIT License"),
         new("Velopack", "MIT License"),
         new("Windows App SDK / WinUI 3", "MIT License, with Microsoft binary components"),
         new(".NET Runtime", "MIT License"),
      ],
   };



   /// <summary>Creates the daily activity log under <see cref="AppPaths.LogsDirectory"/>.</summary>
   public static IActivityLog CreateLog() => FileActivityLog.ForApp(Info, Paths);
}
