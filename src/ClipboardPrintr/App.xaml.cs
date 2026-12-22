/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using KofTwentyTwo.AppKit.Logging;
using KofTwentyTwo.AppKit.WinUI;
using Microsoft.UI.Xaml;
using Microsoft.Windows.AppLifecycle;
using Windows.ApplicationModel.Activation;


namespace ClipboardPrintr;

/// <summary>Installs AppKit's crash net and saved theme, then hosts the main window.</summary>
public partial class App : Application
{
   /// <summary>Reference to the single active main window.</summary>
   private static MainWindow? s_mainWindow;



   /// <summary>Initializes XAML resources, crash reporting, and saved appearance.</summary>
   public App()
   {
      InitializeComponent();
      WinUIShell.InstallCrashNet(this, () => Log);
      WinUIShell.ApplyTheme(this, AppIdentity.SettingsStore.Load().ThemeKind);
   }



   /// <summary>Application-wide daily activity log.</summary>
   internal static IActivityLog Log { get; } = AppIdentity.CreateLog();



   /// <summary>Forwards redirected activation or <c>clipboardprintr://</c> URIs to the running window.</summary>
   internal static void HandleRedirectedActivation(AppActivationArguments activationArgs)
   {
      MainWindow? window = s_mainWindow;
      if(window is null)
      {
         return;
      }

      string? uriText = activationArgs.Kind == ExtendedActivationKind.Protocol
         && activationArgs.Data is ProtocolActivatedEventArgs protocolArgs
         ? protocolArgs.Uri?.AbsoluteUri
         : null;

      window.DispatcherQueue.TryEnqueue(() =>
      {
         if(!string.IsNullOrWhiteSpace(uriText))
         {
            window.HandleUriCommand(uriText);
         }
         else
         {
            window.BringToForeground();
         }
      });
   }



   /// <summary>Logs startup, creates the main window, and activates it unless launched minimized.</summary>
   protected override void OnLaunched(Microsoft.UI.Xaml.LaunchActivatedEventArgs args)
   {
      Log.Info($"{AppIdentity.Info.DisplayName} started.");
      var window = new MainWindow();
      s_mainWindow = window;
      if(!Program.StartMinimized)
      {
         window.Activate();
      }

      if(!string.IsNullOrWhiteSpace(Program.LaunchUri))
      {
         window.HandleUriCommand(Program.LaunchUri);
      }
   }
}
