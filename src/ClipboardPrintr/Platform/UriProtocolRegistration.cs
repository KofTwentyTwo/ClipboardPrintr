/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using Microsoft.Win32;


namespace ClipboardPrintr.Platform;

/// <summary>
/// Registers the per-user <c>clipboardprintr://</c> URI protocol handler under
/// <c>HKCU\Software\Classes\clipboardprintr</c> without administrator privileges.
/// </summary>
internal static class UriProtocolRegistration
{
   /// <summary>Registers or refreshes the <c>clipboardprintr://</c> shell command.</summary>
   internal static void EnsureRegistered()
   {
      try
      {
         string? processPath = Environment.ProcessPath;
         if(string.IsNullOrWhiteSpace(processPath))
         {
            return;
         }

         using RegistryKey schemeKey = Registry.CurrentUser.CreateSubKey(@"Software\Classes\clipboardprintr");
         schemeKey.SetValue(string.Empty, "URL:ClipboardPrintr Protocol", RegistryValueKind.String);
         schemeKey.SetValue("URL Protocol", string.Empty, RegistryValueKind.String);

         using RegistryKey commandKey = schemeKey.CreateSubKey(@"shell\open\command");
         commandKey.SetValue(string.Empty, $"\"{processPath}\" \"%1\"", RegistryValueKind.String);
      }
      catch(Exception ex) when(ex is UnauthorizedAccessException or System.Security.SecurityException or IOException)
      {
         App.Log.Warning($"Could not register clipboardprintr:// URI protocol: {ex.Message}");
      }
   }
}
