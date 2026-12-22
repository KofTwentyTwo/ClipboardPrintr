/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using Microsoft.Win32;


namespace ClipboardPrintr.Platform;

/// <summary>
/// Manages the per-user Windows sign-in startup entry under <c>HKCU\...\Run</c>, launching
/// ClipboardPrintr with <c>--minimized</c> so it stays ready in the system tray.
/// </summary>
internal static class StartupRegistration
{
   /// <summary>Registry subkey storing per-user startup applications.</summary>
   private const string RunKeyPath = @"Software\Microsoft\Windows\CurrentVersion\Run";



   /// <summary>Enables or removes the per-user Windows startup registry entry for the active channel.</summary>
   internal static bool Apply(bool enabled)
   {
      try
      {
         using RegistryKey? key = Registry.CurrentUser.OpenSubKey(RunKeyPath, writable: true);
         if(key is null)
         {
            return false;
         }

         string valueName = AppIdentity.Info.DisplayName;
         if(!enabled)
         {
            key.DeleteValue(valueName, throwOnMissingValue: false);
            return true;
         }

         string? processPath = Environment.ProcessPath;
         if(string.IsNullOrWhiteSpace(processPath))
         {
            return false;
         }

         key.SetValue(valueName, $"\"{processPath}\" --minimized", RegistryValueKind.String);
         return true;
      }
      catch(Exception ex) when(ex is UnauthorizedAccessException or System.Security.SecurityException or IOException)
      {
         App.Log.Warning($"Could not update Start with Windows setting: {ex.Message}");
         return false;
      }
   }
}
