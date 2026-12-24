/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using System.Drawing;
using CommunityToolkit.Mvvm.Input;
using H.NotifyIcon;
using KofTwentyTwo.AppKit.Logging;
using Microsoft.UI.Xaml.Controls;


namespace ClipboardPrintr.Platform;

/// <summary>
/// Keeps one Windows notification-area tray icon alive independently of main-window visibility,
/// offering quick clipboard print, file print, preview, and clean exit commands.
/// </summary>
internal sealed class TrayIconHost : IDisposable
{
   /// <summary>Notification-area icon registration.</summary>
   private readonly TaskbarIcon _tray;



   /// <summary>Owned Win32 icon handle released on disposal.</summary>
   private readonly Icon _icon;



   /// <summary>Creates the tray icon and binds its menu items to the supplied window actions.</summary>
   internal TrayIconHost(
      string title,
      Action openPreview,
      Action printClipboard,
      Action printFile,
      Action openSettings,
      Action exitApp,
      IActivityLog log)
   {
      ArgumentNullException.ThrowIfNull(title);
      ArgumentNullException.ThrowIfNull(openPreview);
      ArgumentNullException.ThrowIfNull(printClipboard);
      ArgumentNullException.ThrowIfNull(printFile);
      ArgumentNullException.ThrowIfNull(openSettings);
      ArgumentNullException.ThrowIfNull(exitApp);
      ArgumentNullException.ThrowIfNull(log);

      var flyout = new MenuFlyout();
      flyout.Items.Add(new MenuFlyoutItem { Text = "Print Clipboard…", Command = new RelayCommand(printClipboard) });
      flyout.Items.Add(new MenuFlyoutItem { Text = "Print File…", Command = new RelayCommand(printFile) });
      flyout.Items.Add(new MenuFlyoutItem { Text = "Open " + title, Command = new RelayCommand(openPreview) });
      flyout.Items.Add(new MenuFlyoutSeparator());
      flyout.Items.Add(new MenuFlyoutItem { Text = "Settings", Command = new RelayCommand(openSettings) });
      flyout.Items.Add(new MenuFlyoutSeparator());
      flyout.Items.Add(new MenuFlyoutItem { Text = "Exit " + title, Command = new RelayCommand(exitApp) });

      string iconPath = Path.Combine(AppContext.BaseDirectory, "Assets", "Brand", "app.ico");
      _icon = new Icon(iconPath, 32, 32);
      _tray = new TaskbarIcon
      {
         Icon = _icon,
         ToolTipText = title + " · Ready to print clipboard",
         ContextFlyout = flyout,
         LeftClickCommand = new RelayCommand(openPreview),
         DoubleClickCommand = new RelayCommand(printClipboard),
      };

      try
      {
         _tray.ForceCreate(false);
         log.Info("Shell · Tray icon registered.");
      }
      catch(InvalidOperationException error) when(!_tray.IsCreated)
      {
         log.Error("Shell · Tray icon unavailable. Closing will minimize to taskbar.", error);
      }
   }



   /// <summary>Updates the tray hover tooltip text.</summary>
   internal void SetToolTip(string text)
   {
      if(!string.IsNullOrWhiteSpace(text))
      {
         _tray.ToolTipText = text;
      }
   }



   /// <summary>Removes the tray icon and releases native icon handles.</summary>
   public void Dispose()
   {
      _tray.Dispose();
      _icon.Dispose();
   }
}
