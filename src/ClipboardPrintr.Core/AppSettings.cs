/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using ClipboardPrintr.Core.Formatting;
using KofTwentyTwo.AppKit.Settings;


namespace ClipboardPrintr.Core;

/// <summary>
/// Persisted application preferences: AppKit shell settings (theme, splash, update checks)
/// plus ClipboardPrintr formatting defaults, global shortcut, tray, and startup behavior.
/// </summary>
public sealed class AppSettings : ShellSettings
{
   /// <summary>Default Win32 virtual-key code for the global print shortcut (<c>P</c> = 0x50).</summary>
   public const uint DefaultHotkeyVirtualKey = 0x50;



   /// <summary>Default Win32 modifier mask for the global print shortcut (<c>Ctrl+Shift</c> = 0x06).</summary>
   public const uint DefaultHotkeyModifiers = 0x06;



   /// <summary>Formatting and layout options used for clipboard and file printing.</summary>
   public PrintFormattingOptions Formatting { get; set; } = PrintFormattingOptions.CreateDefault();



   /// <summary>Whether the global keyboard shortcut is registered while running.</summary>
   public bool HotkeyEnabled { get; set; } = true;



   /// <summary>Win32 modifier flags (<c>MOD_ALT=1, MOD_CONTROL=2, MOD_SHIFT=4, MOD_WIN=8</c>).</summary>
   public uint HotkeyModifiers { get; set; } = DefaultHotkeyModifiers;



   /// <summary>Win32 virtual-key code for the global print shortcut.</summary>
   public uint HotkeyVirtualKey { get; set; } = DefaultHotkeyVirtualKey;



   /// <summary>Whether closing the main window hides ClipboardPrintr to the system tray.</summary>
   public bool CloseToTray { get; set; } = true;



   /// <summary>Whether ClipboardPrintr starts minimized to the tray when signing in to Windows.</summary>
   public bool StartWithWindows { get; set; }



   /// <summary>Whether formatting changes made before printing persist as new defaults.</summary>
   public bool RememberFormattingChanges { get; set; } = true;



   /// <summary>Repairs shell settings and normalizes ClipboardPrintr values.</summary>
   public override void Sanitize()
   {
      base.Sanitize();
      Formatting ??= PrintFormattingOptions.CreateDefault();
      Formatting.Sanitize();
      HotkeyModifiers &= 0x0F;
      if(HotkeyModifiers == 0)
      {
         HotkeyModifiers = DefaultHotkeyModifiers;
      }

      if(HotkeyVirtualKey is < 0x20 or > 0xDF)
      {
         HotkeyVirtualKey = DefaultHotkeyVirtualKey;
      }
   }
}
