/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using ClipboardPrintr.Core.Formatting;
using ClipboardPrintr.Platform;
using KofTwentyTwo.AppKit.Settings;
using KofTwentyTwo.AppKit.WinUI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;


namespace ClipboardPrintr;

/// <summary>Formatting sidebar bindings and persisted Settings page handlers for <see cref="MainWindow"/>.</summary>
public sealed partial class MainWindow
{
   /// <summary>Populates Settings page controls from the saved <see cref="AppSettings"/>.</summary>
   private void InitializePreferences()
   {
      _suppressUiEvents = true;
      try
      {
         HotkeyEnabledToggle.IsOn = _settings.HotkeyEnabled;
         RememberFormattingToggle.IsOn = _settings.RememberFormattingChanges;
         StartWithWindowsToggle.IsOn = _settings.StartWithWindows || StartupRegistration.IsEnabled();
         CloseToTrayToggle.IsOn = _settings.CloseToTray;
         SplashToggle.IsOn = _settings.ShowSplashScreen;
         UpdateCheckToggle.IsOn = _settings.CheckForUpdatesOnStartup;

         ThemeBox.SelectedItem = _settings.ThemeKind switch
         {
            AppTheme.Light => ThemeLight,
            AppTheme.Dark => ThemeDark,
            _ => ThemeSystem,
         };

         string channelLabel = AppIdentity.IsDevChannel ? "dev (prerelease)" : "stable (production)";
         ChannelInfoText.Text = $"Update channel: {channelLabel} · Feed: {AppIdentity.Info.RepositoryUrl}";
         ProtocolStatusText.Text = UriProtocolRegistration.IsRegistered()
            ? "Registered for current user."
            : "Not registered yet.";
      }
      finally
      {
         _suppressUiEvents = false;
      }
   }



   /// <summary>Synchronizes the preview formatting sidebar controls with <see cref="_activeFormatting"/>.</summary>
   private void SyncFormattingControls()
   {
      _suppressUiEvents = true;
      try
      {
         SelectComboByTag(TextStyleBox, _activeFormatting.TextStyle.ToString());
         SelectComboByTag(FontSizeBox, _activeFormatting.FontSize.ToString());
         SelectComboByTag(MarginsBox, _activeFormatting.Margins.ToString());
         SelectComboByTag(OrientationBox, _activeFormatting.Orientation.ToString());
         SelectComboByTag(ImageScalingBox, _activeFormatting.ImageScaling.ToString());

         ShowHeaderCheck.IsChecked = _activeFormatting.ShowHeader;
         ShowPageNumbersCheck.IsChecked = _activeFormatting.ShowPageNumbers;
         RenderMarkdownCheck.IsChecked = _activeFormatting.RenderMarkdown;
         PrettyPrintJsonCheck.IsChecked = _activeFormatting.PrettyPrintJson;
         NormalizeDarkColorsCheck.IsChecked = _activeFormatting.NormalizeDarkColors;
         ShowCodeLineNumbersCheck.IsChecked = _activeFormatting.ShowCodeLineNumbers;
         ImageBorderCheck.IsChecked = _activeFormatting.ImageBorder;
      }
      finally
      {
         _suppressUiEvents = false;
      }
   }



   /// <summary>Selects the <see cref="ComboBoxItem"/> whose <c>Tag</c> matches <paramref name="tag"/>.</summary>
   private static void SelectComboByTag(ComboBox comboBox, string tag)
   {
      foreach(object item in comboBox.Items)
      {
         if(item is ComboBoxItem { Tag: string itemTag } && string.Equals(itemTag, tag, StringComparison.Ordinal))
         {
            comboBox.SelectedItem = item;
            return;
         }
      }

      if(comboBox.Items.Count > 0)
      {
         comboBox.SelectedIndex = 0;
      }
   }



   /// <summary>Reads formatting controls into <see cref="_activeFormatting"/> and re-renders the preview.</summary>
   private void UpdateFormattingFromControls()
   {
      if(_suppressUiEvents)
      {
         return;
      }

      if(TextStyleBox.SelectedItem is ComboBoxItem { Tag: string styleTag }
         && Enum.TryParse(styleTag, ignoreCase: true, out TextFormattingStyle style))
      {
         _activeFormatting.TextStyle = style;
      }

      if(FontSizeBox.SelectedItem is ComboBoxItem { Tag: string fontTag }
         && Enum.TryParse(fontTag, ignoreCase: true, out FontSizePreset font))
      {
         _activeFormatting.FontSize = font;
      }

      if(MarginsBox.SelectedItem is ComboBoxItem { Tag: string marginTag }
         && Enum.TryParse(marginTag, ignoreCase: true, out MarginPreset margins))
      {
         _activeFormatting.Margins = margins;
      }

      if(OrientationBox.SelectedItem is ComboBoxItem { Tag: string orientationTag }
         && Enum.TryParse(orientationTag, ignoreCase: true, out PageOrientationPreference orientation))
      {
         _activeFormatting.Orientation = orientation;
      }

      if(ImageScalingBox.SelectedItem is ComboBoxItem { Tag: string scalingTag }
         && Enum.TryParse(scalingTag, ignoreCase: true, out ImageScalingMode scaling))
      {
         _activeFormatting.ImageScaling = scaling;
      }

      _activeFormatting.ShowHeader = ShowHeaderCheck.IsChecked == true;
      _activeFormatting.ShowPageNumbers = ShowPageNumbersCheck.IsChecked == true;
      _activeFormatting.RenderMarkdown = RenderMarkdownCheck.IsChecked == true;
      _activeFormatting.PrettyPrintJson = PrettyPrintJsonCheck.IsChecked == true;
      _activeFormatting.NormalizeDarkColors = NormalizeDarkColorsCheck.IsChecked == true;
      _activeFormatting.ShowCodeLineNumbers = ShowCodeLineNumbersCheck.IsChecked == true;
      _activeFormatting.ImageBorder = ImageBorderCheck.IsChecked == true;

      if(_settings.RememberFormattingChanges)
      {
         _settings.Formatting = _activeFormatting.Clone();
         SaveSettings();
      }

      if(!_currentSnapshot.IsEmpty)
      {
         ApplySnapshot(_currentSnapshot);
      }
   }



   /// <summary>Registers or unregisters the global Win32 hotkey and updates the status footer.</summary>
   private void ApplyHotkeySetting()
   {
      bool ok = _hotKeyManager.Update(_settings.HotkeyEnabled, _settings.HotkeyModifiers, _settings.HotkeyVirtualKey);
      if(!_settings.HotkeyEnabled)
      {
         ShortcutHintText.Text = "Global shortcut: Off";
      }
      else
      {
         ShortcutHintText.Text = ok
            ? "Global shortcut: Ctrl+Shift+P"
            : "Global shortcut: Ctrl+Shift+P unavailable (already in use)";
      }
   }



   /// <summary>Persists <see cref="_settings"/> and updates inline Settings feedback.</summary>
   private void SaveSettings()
   {
      SettingsFeedback.Text = AppIdentity.SettingsStore.Save(_settings)
         ? "Changes are saved automatically."
         : "Could not save settings. Check that your settings folder is writable.";
   }



   /// <summary>Handles combo-box changes in the formatting sidebar.</summary>
   private void Formatting_SelectionChanged(object sender, SelectionChangedEventArgs e) => UpdateFormattingFromControls();



   /// <summary>Handles check-box toggles in the formatting sidebar.</summary>
   private void Formatting_Toggled(object sender, RoutedEventArgs e) => UpdateFormattingFromControls();



   /// <summary>Applies toggle changes on the Settings page.</summary>
   private void Preference_Toggled(object sender, RoutedEventArgs e)
   {
      if(_suppressUiEvents)
      {
         return;
      }

      _settings.HotkeyEnabled = HotkeyEnabledToggle.IsOn;
      _settings.RememberFormattingChanges = RememberFormattingToggle.IsOn;
      _settings.CloseToTray = CloseToTrayToggle.IsOn;
      _settings.ShowSplashScreen = SplashToggle.IsOn;
      _settings.CheckForUpdatesOnStartup = UpdateCheckToggle.IsOn;

      if(_settings.StartWithWindows != StartWithWindowsToggle.IsOn)
      {
         _settings.StartWithWindows = StartWithWindowsToggle.IsOn;
         if(!StartupRegistration.SetEnabled(_settings.StartWithWindows))
         {
            SettingsFeedback.Text = "Could not update Windows startup registration.";
         }
      }

      ApplyHotkeySetting();
      SaveSettings();
   }



   /// <summary>Applies theme selection changes on the Settings page.</summary>
   private void Preference_SelectionChanged(object sender, SelectionChangedEventArgs e)
   {
      if(_suppressUiEvents)
      {
         return;
      }

      AppTheme theme = ReferenceEquals(ThemeBox.SelectedItem, ThemeLight)
         ? AppTheme.Light
         : ReferenceEquals(ThemeBox.SelectedItem, ThemeDark)
            ? AppTheme.Dark
            : AppTheme.System;

      _settings.ThemeKind = theme;
      WinUIShell.ApplyTheme(RootGrid, theme);
      SaveSettings();
   }



   /// <summary>Registers the <c>clipboardprintr://</c> URI scheme under <c>HKCU</c>.</summary>
   private void RegisterProtocol_Click(object sender, RoutedEventArgs e)
   {
      bool ok = UriProtocolRegistration.Register();
      ProtocolStatusText.Text = ok
         ? "Registered clipboardprintr:// for current user."
         : "Failed to register clipboardprintr:// scheme.";
   }
}
