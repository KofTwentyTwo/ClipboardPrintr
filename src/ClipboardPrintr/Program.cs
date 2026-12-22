/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using System.Security.Cryptography;
using System.Text;
using Microsoft.UI.Dispatching;
using Microsoft.Windows.AppLifecycle;
using Velopack;


namespace ClipboardPrintr;

/// <summary>
/// Custom entry point (<c>DISABLE_XAML_GENERATED_MAIN</c>) so Velopack handles install, update,
/// and uninstall hooks before XAML starts, followed by single-instance activation and URI dispatch.
/// </summary>
public static class Program
{
   /// <summary>Whether the app was launched minimized to the system tray (e.g. at Windows sign-in).</summary>
   internal static bool StartMinimized { get; private set; }



   /// <summary>Optional <c>clipboardprintr://</c> URI passed on launch.</summary>
   internal static string? LaunchUri { get; private set; }



   /// <summary>Runs Velopack hooks, enforces single-instance activation per channel, then starts WinUI.</summary>
   [STAThread]
   private static void Main(string[] args)
   {
      VelopackApp.Build().Run();
      StartMinimized = args.Any(arg => string.Equals(arg, "--minimized", StringComparison.OrdinalIgnoreCase));
      LaunchUri = args.FirstOrDefault(arg => arg.StartsWith("clipboardprintr:", StringComparison.OrdinalIgnoreCase));

      WinRT.ComWrappersSupport.InitializeComWrappers();
      if(TryRedirectToRunningInstance())
      {
         return;
      }

      Microsoft.UI.Xaml.Application.Start(callbackParams =>
      {
         _ = callbackParams;
         SynchronizationContext.SetSynchronizationContext(new DispatcherQueueSynchronizationContext(DispatcherQueue.GetForCurrentThread()));
         _ = new App();
      });
   }



   /// <summary>Registers a per-channel single-instance key and forwards duplicate launches to the active instance.</summary>
   private static bool TryRedirectToRunningInstance()
   {
      try
      {
         string key = BuildInstanceKey();
         AppInstance instance = AppInstance.FindOrRegisterForKey(key);
         if(!instance.IsCurrent)
         {
            AppActivationArguments args = AppInstance.GetCurrent().GetActivatedEventArgs();
            instance.RedirectActivationToAsync(args).AsTask().GetAwaiter().GetResult();
            return true;
         }

         instance.Activated += (_, activationArgs) => App.HandleRedirectedActivation(activationArgs);
         return false;
      }
      catch(Exception)
      {
         return false;
      }
   }



   /// <summary>Derives a stable single-instance key scoped to the active channel data folder.</summary>
   private static string BuildInstanceKey()
   {
      byte[] hash = SHA256.HashData(Encoding.UTF8.GetBytes(AppIdentity.Paths.DataRoot.ToUpperInvariant()));
      return $"{AppIdentity.Info.Id}-{Convert.ToHexString(hash.AsSpan(0, 6))}";
   }
}
