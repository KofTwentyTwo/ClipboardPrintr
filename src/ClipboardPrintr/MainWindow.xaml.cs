/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using System.Globalization;
using ClipboardPrintr.Core.Automation;
using ClipboardPrintr.Core.Clipboard;
using ClipboardPrintr.Core.Formatting;
using ClipboardPrintr.Platform;
using KofTwentyTwo.AppKit;
using KofTwentyTwo.AppKit.Updates;
using KofTwentyTwo.AppKit.WinUI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.Web.WebView2.Core;
using Windows.ApplicationModel.DataTransfer;
using Windows.Storage;
using Windows.Storage.Pickers;
using WinRT.Interop;


namespace ClipboardPrintr;

/// <summary>
/// Thin WinUI 3 shell for ClipboardPrintr on Windows 11. Hosts the WebView2 print preview
/// surface, formatting sidebar, system tray icon, global shortcut, and native print / PDF
/// export bridges while delegating all classification and HTML rendering to
/// <c>ClipboardPrintr.Core</c>.
/// </summary>
public sealed partial class MainWindow : Window, IDisposable
{
   /// <summary>Persisted application settings.</summary>
   private readonly AppSettings _settings = AppIdentity.SettingsStore.Load();



   /// <summary>AppKit update coordinator backed by anonymous Gitea releases.</summary>
   private readonly UpdateCoordinator _updates;



   /// <summary>Win32 global hotkey manager.</summary>
   private readonly GlobalHotKeyManager _hotKeyManager;



   /// <summary>Notification-area tray host.</summary>
   private readonly TrayIconHost _trayHost;



   /// <summary>Current clipboard or file snapshot shown in the preview pane.</summary>
   private ClipboardSnapshot _currentSnapshot = ClipboardSnapshot.Empty;



   /// <summary>Active formatting options for the current preview session.</summary>
   private PrintFormattingOptions _activeFormatting;



   /// <summary>Most recently rendered HTML document for printing or PDF export.</summary>
   private string _renderedHtml = string.Empty;



   /// <summary>Whether WebView2 CoreWebView2 has finished initializing.</summary>
   private bool _webViewReady;



   /// <summary>Guards control change handlers while syncing UI state programmatically.</summary>
   private bool _suppressUiEvents;



   /// <summary>Allows genuine application exit even when close-to-tray is enabled.</summary>
   private bool _allowClose;



   /// <summary>Tracks whether native resources have already been released.</summary>
   private bool _disposed;



   /// <summary>Creates the main window, registers tray and hotkey integrations, and loads the clipboard.</summary>
   public MainWindow()
   {
      _activeFormatting = _settings.Formatting.Clone();

      InitializeComponent();
      ConfigureWindowChrome();

      _updates = new UpdateCoordinator(
         new GiteaUpdateService(AppIdentity.Info.RepositoryUrl!),
         new ContentDialogPrompter(() => Content.XamlRoot),
         AppIdentity.Info.DisplayName,
         App.Log);

      _hotKeyManager = new GlobalHotKeyManager(this, () => DispatcherQueue.TryEnqueue(() => _ = CaptureClipboardAndFocusAsync()));
      ApplyHotkeySetting();

      _trayHost = new TrayIconHost(
         AppIdentity.Info.DisplayName,
         ShowAndFocusMainWindow,
         () => DispatcherQueue.TryEnqueue(() => _ = CaptureClipboardAndFocusAsync()),
         () => DispatcherQueue.TryEnqueue(() => _ = PickAndLoadFileAsync()),
         () => DispatcherQueue.TryEnqueue(() => ShowPage(NavSettingsItem)),
         () => DispatcherQueue.TryEnqueue(ExitApplication),
         App.Log);

      WireLifecycle();
      InitializePreferences();
      SyncFormattingControls();
      SplashOverlay.ShowOver(RootGrid, AppIdentity.Info, _settings);

      _ = InitializeWebViewAndClipboardAsync();
      if(_settings.CheckForUpdatesOnStartup)
      {
         _ = CheckForUpdatesAfterStartupAsync();
      }
   }



   /// <summary>Disposes native tray and hotkey resources and closes any open log window.</summary>
   public void Dispose()
   {
      if(_disposed)
      {
         return;
      }

      _disposed = true;
      _hotKeyManager.Dispose();
      _trayHost.Dispose();
      LogWindow.CloseCurrent();
   }



   /// <summary>Restores and focuses the main window from the system tray or background.</summary>
   internal void BringToForeground() => ShowAndFocusMainWindow();



   /// <summary>Parses and executes a <c>clipboardprintr://</c> automation URI.</summary>
   internal void HandleUriCommand(string uriText)
   {
      if(!Uri.TryCreate(uriText, UriKind.Absolute, out Uri? uri))
      {
         App.Log.Warning($"Ignored invalid URI activation: {uriText}");
         return;
      }

      UrlCommand? command = UrlCommandParser.Parse(uri);
      if(command is null)
      {
         App.Log.Warning($"Ignored unsupported URI command: {uri.AbsoluteUri}");
         return;
      }

      _ = ExecuteUrlCommandAsync(command);
   }



   /// <summary>Configures DPI-aware window dimensions, title, icon, and menu labels.</summary>
   private void ConfigureWindowChrome()
   {
      Title = AppIdentity.Info.DisplayName;
      AboutMenuItem.Text = "About " + AppIdentity.Info.DisplayName;
      this.ResizeForDpi(1140, 780);
      this.SetMinimumSize(780, 560);
      this.SetAppIcon(AppIdentity.Info);
   }



   /// <summary>Wires window close-to-tray behavior and disposal.</summary>
   private void WireLifecycle()
   {
      AppWindow.Closing += (_, args) =>
      {
         if(!_allowClose && _settings.CloseToTray)
         {
            args.Cancel = true;
            AppWindow.Hide();
            StatusText.Text = "Running in system tray. Press Ctrl+Shift+P to print your clipboard.";
         }
      };

      Closed += (_, _) => Dispose();
   }



   /// <summary>Initializes WebView2 and loads the current clipboard snapshot.</summary>
   private async Task InitializeWebViewAndClipboardAsync()
   {
      try
      {
         await PreviewWebView.EnsureCoreWebView2Async();
         CoreWebView2 core = PreviewWebView.CoreWebView2;
         core.Settings.AreDevToolsEnabled = false;
         core.Settings.AreDefaultContextMenusEnabled = false;
         core.Settings.IsScriptEnabled = false;
         _webViewReady = true;
      }
      catch(Exception ex)
      {
         App.Log.Error($"WebView2 initialization failed: {ex.Message}", ex);
         StatusText.Text = "WebView2 Runtime is required for print preview. Install Microsoft Edge WebView2 Runtime.";
      }

      await RefreshClipboardAsync();
   }



   /// <summary>Brings the window forward and refreshes the clipboard preview.</summary>
   private async Task CaptureClipboardAndFocusAsync()
   {
      ShowAndFocusMainWindow();
      MainNavView.SelectedItem = NavPreviewItem;
      await RefreshClipboardAsync();
   }



   /// <summary>Captures the Windows clipboard and updates the live preview.</summary>
   private async Task RefreshClipboardAsync()
   {
      ClipboardSnapshot snapshot = await WindowsClipboardReader.ReadCurrentAsync();
      ApplySnapshot(snapshot);
   }



   /// <summary>Applies a new clipboard or file snapshot and renders the preview HTML.</summary>
   private void ApplySnapshot(ClipboardSnapshot snapshot)
   {
      _currentSnapshot = snapshot;
      bool hasContent = !snapshot.IsEmpty;

      ContentKindBadgeText.Text = hasContent ? snapshot.Title : "Empty Clipboard";
      ContentSubtitleText.Text = snapshot.Subtitle;
      PrintButton.IsEnabled = hasContent && _webViewReady;
      PrintMenuItem.IsEnabled = hasContent && _webViewReady;
      QuickPrintMenuItem.IsEnabled = hasContent && _webViewReady;
      ExportPdfButton.IsEnabled = hasContent && _webViewReady;
      ExportPdfMenuItem.IsEnabled = hasContent && _webViewReady;
      EmptyStatePanel.Visibility = hasContent ? Visibility.Collapsed : Visibility.Visible;
      PreviewWebView.Visibility = hasContent ? Visibility.Visible : Visibility.Collapsed;

      if(!hasContent)
      {
         _renderedHtml = string.Empty;
         StatusText.Text = "Clipboard is empty. Copy something or drop a file to print.";
         return;
      }

      if(snapshot.Kind == ClipboardContentKind.Pdf && snapshot.FilePaths is { Count: 1 })
      {
         RenderPdfPreview(snapshot.FilePaths[0]);
         StatusText.Text = $"Loaded PDF: {snapshot.Title}";
         return;
      }

      _renderedHtml = PrintDocumentFormatter.RenderHtmlDocument(snapshot, _activeFormatting, DateTimeOffset.Now);
      if(_webViewReady)
      {
         PreviewWebView.NavigateToString(_renderedHtml);
      }

      StatusText.Text = string.Create(
         CultureInfo.InvariantCulture,
         $"Ready to print {snapshot.Title} ({snapshot.Kind}).");
      _trayHost.SetToolTip($"{AppIdentity.Info.DisplayName} · {snapshot.Title}");
   }



   /// <summary>Displays a local PDF file directly inside WebView2 for native Chromium PDF printing.</summary>
   private void RenderPdfPreview(string path)
   {
      _renderedHtml = string.Empty;
      if(_webViewReady && File.Exists(path))
      {
         PreviewWebView.CoreWebView2.Navigate(new Uri(path).AbsoluteUri);
      }
   }



   /// <summary>Executes a parsed <c>clipboardprintr://</c> automation command.</summary>
   private async Task ExecuteUrlCommandAsync(UrlCommand command)
   {
      if(command.Action == UrlCommandAction.Settings)
      {
         ShowPage(NavSettingsItem);
         return;
      }

      PrintFormattingOptions options = command.Overrides.ApplyTo(_activeFormatting);
      _activeFormatting = options;
      SyncFormattingControls();

      if(command.Action == UrlCommandAction.PrintText && !string.IsNullOrWhiteSpace(command.Text))
      {
         ClipboardSnapshot snapshot = ContentClassifier.CreateTextSnapshot(command.Text, command.Title);
         ApplySnapshot(snapshot);
      }
      else
      {
         await RefreshClipboardAsync();
      }

      if(command.Direct && _webViewReady && !_currentSnapshot.IsEmpty)
      {
         await PrintDirectlyAsync();
      }
      else
      {
         ShowAndFocusMainWindow();
         MainNavView.SelectedItem = NavPreviewItem;
         if(command.Action != UrlCommandAction.Preview && _webViewReady && !_currentSnapshot.IsEmpty)
         {
            PreviewWebView.CoreWebView2.ShowPrintUI(CoreWebView2PrintDialogKind.System);
         }
      }
   }



   /// <summary>Builds WebView2 print settings reflecting the active margin, orientation, and header preferences.</summary>
   private CoreWebView2PrintSettings CreateWebViewPrintSettings()
   {
      CoreWebView2PrintSettings settings = PreviewWebView.CoreWebView2.Environment.CreatePrintSettings();
      settings.ShouldPrintBackgrounds = true;
      settings.ShouldPrintHeaderAndFooter = _activeFormatting.ShowPageNumbers;
      settings.MarginTop = _activeFormatting.MarginInches;
      settings.MarginBottom = _activeFormatting.MarginInches;
      settings.MarginLeft = _activeFormatting.MarginInches;
      settings.MarginRight = _activeFormatting.MarginInches;
      settings.Orientation = PrintDocumentFormatter.ShouldUseLandscape(_currentSnapshot, _activeFormatting)
         ? CoreWebView2PrintOrientation.Landscape
         : CoreWebView2PrintOrientation.Portrait;
      return settings;
   }



   /// <summary>Prints the rendered preview silently to the default Windows printer.</summary>
   private async Task PrintDirectlyAsync()
   {
      if(!_webViewReady || _currentSnapshot.IsEmpty)
      {
         return;
      }

      try
      {
         CoreWebView2PrintSettings printSettings = CreateWebViewPrintSettings();
         CoreWebView2PrintStatus status = await PreviewWebView.CoreWebView2.PrintAsync(printSettings);
         StatusText.Text = status == CoreWebView2PrintStatus.Succeeded
            ? $"Sent \"{_currentSnapshot.Title}\" to the default printer."
            : $"Print returned status: {status}.";
         App.Log.Info($"Quick print status: {status} ({_currentSnapshot.Title})");
      }
      catch(Exception ex)
      {
         App.Log.Error($"Direct print failed: {ex.Message}", ex);
         StatusText.Text = $"Print failed: {ex.Message}";
      }
   }



   /// <summary>Opens the Windows File Picker to load a text, code, Markdown, image, or PDF file.</summary>
   private async Task PickAndLoadFileAsync()
   {
      ShowAndFocusMainWindow();
      MainNavView.SelectedItem = NavPreviewItem;

      var picker = new FileOpenPicker();
      InitializeWithWindow.Initialize(picker, WindowNative.GetWindowHandle(this));
      picker.FileTypeFilter.Add("*");

      StorageFile? file = await picker.PickSingleFileAsync();
      if(file is null)
      {
         return;
      }

      ClipboardSnapshot snapshot = await WindowsClipboardReader.SnapshotFromStorageItemsAsync([file]);
      ApplySnapshot(snapshot);
   }



   /// <summary>Exports the current formatted preview to a user-selected PDF file.</summary>
   private async Task ExportPdfAsync()
   {
      if(!_webViewReady || _currentSnapshot.IsEmpty)
      {
         return;
      }

      var picker = new FileSavePicker
      {
         SuggestedFileName = "ClipboardPrintr-" + DateTimeOffset.Now.ToString("yyyyMMdd-HHmm", CultureInfo.InvariantCulture),
      };
      picker.FileTypeChoices.Add("PDF Document", [".pdf"]);
      InitializeWithWindow.Initialize(picker, WindowNative.GetWindowHandle(this));

      StorageFile? file = await picker.PickSaveFileAsync();
      if(file is null)
      {
         return;
      }

      try
      {
         CoreWebView2PrintSettings printSettings = CreateWebViewPrintSettings();
         bool ok = await PreviewWebView.CoreWebView2.PrintToPdfAsync(file.Path, printSettings);
         StatusText.Text = ok
            ? $"Exported PDF to {file.Path}"
            : "PDF export did not complete.";
         App.Log.Info($"PDF export {(ok ? "succeeded" : "failed")}: {file.Path}");
      }
      catch(Exception ex)
      {
         App.Log.Error($"PDF export failed: {ex.Message}", ex);
         StatusText.Text = $"PDF export failed: {ex.Message}";
      }
   }



   /// <summary>Navigates to the specified page and focuses the main window.</summary>
   private void ShowPage(NavigationViewItem page)
   {
      MainNavView.SelectedItem = page;
      ShowAndFocusMainWindow();
   }



   /// <summary>Restores the window from the system tray and activates it.</summary>
   private void ShowAndFocusMainWindow()
   {
      AppWindow.Show();
      Activate();
   }



   /// <summary>Exits the application cleanly even when close-to-tray is enabled.</summary>
   private void ExitApplication()
   {
      _allowClose = true;
      Close();
   }



   /// <summary>Waits for the splash screen to finish, then runs a quiet startup update check.</summary>
   private async Task CheckForUpdatesAfterStartupAsync()
   {
      await Task.Delay(_settings.ShowSplashScreen ? _settings.SplashMilliseconds + 500 : 1000);
      await _updates.CheckQuietlyAsync();
   }



   /// <summary>Switches between Preview and Settings views.</summary>
   private void MainNavView_SelectionChanged(NavigationView sender, NavigationViewSelectionChangedEventArgs args)
   {
      string tag = (args.SelectedItemContainer as NavigationViewItem)?.Tag as string ?? "Preview";
      bool showSettings = string.Equals(tag, "Settings", StringComparison.Ordinal);
      PreviewView.Visibility = showSettings ? Visibility.Collapsed : Visibility.Visible;
      SettingsView.Visibility = showSettings ? Visibility.Visible : Visibility.Collapsed;
      StatusBar.Visibility = showSettings ? Visibility.Collapsed : Visibility.Visible;
   }



   /// <summary>Accepts file drops onto the window.</summary>
   private void RootGrid_DragOver(object sender, DragEventArgs e)
   {
      if(e.DataView.Contains(StandardDataFormats.StorageItems))
      {
         e.AcceptedOperation = DataPackageOperation.Copy;
      }
   }



   /// <summary>Loads dropped files directly into the print preview.</summary>
   private async void RootGrid_Drop(object sender, DragEventArgs e)
   {
      if(!e.DataView.Contains(StandardDataFormats.StorageItems))
      {
         return;
      }

      IReadOnlyList<IStorageItem> items = await e.DataView.GetStorageItemsAsync();
      ClipboardSnapshot snapshot = await WindowsClipboardReader.SnapshotFromStorageItemsAsync(items);
      MainNavView.SelectedItem = NavPreviewItem;
      ApplySnapshot(snapshot);
   }



   /// <summary>Refreshes the clipboard snapshot.</summary>
   private async void RefreshClipboard_Click(object sender, RoutedEventArgs e) => await RefreshClipboardAsync();



   /// <summary>Opens a file to preview and print.</summary>
   private async void OpenFile_Click(object sender, RoutedEventArgs e) => await PickAndLoadFileAsync();



   /// <summary>Opens the native Windows system print dialog for the formatted preview.</summary>
   private void Print_Click(object sender, RoutedEventArgs e)
   {
      if(_webViewReady && !_currentSnapshot.IsEmpty)
      {
         PreviewWebView.CoreWebView2.ShowPrintUI(CoreWebView2PrintDialogKind.System);
      }
   }



   /// <summary>Prints directly to the default printer without a confirmation sheet.</summary>
   private async void QuickPrint_Click(object sender, RoutedEventArgs e) => await PrintDirectlyAsync();



   /// <summary>Exports the current preview as a PDF file.</summary>
   private async void ExportPdf_Click(object sender, RoutedEventArgs e) => await ExportPdfAsync();



   /// <summary>Navigates to the Preview page.</summary>
   private void ShowPreview_Click(object sender, RoutedEventArgs e) => MainNavView.SelectedItem = NavPreviewItem;



   /// <summary>Navigates to the Settings page.</summary>
   private void OpenSettings_Click(object sender, RoutedEventArgs e) => MainNavView.SelectedItem = NavSettingsItem;



   /// <summary>Hides the window to the system tray.</summary>
   private void HideToTray_Click(object sender, RoutedEventArgs e) => AppWindow.Hide();



   /// <summary>Exits ClipboardPrintr cleanly.</summary>
   private void Exit_Click(object sender, RoutedEventArgs e) => ExitApplication();



   /// <summary>Opens the AppKit live activity log window.</summary>
   private void ActivityLog_Click(object sender, RoutedEventArgs e) => LogWindow.ShowSingle(App.Log, AppIdentity.Info);



   /// <summary>Runs the interactive update check flow.</summary>
   private async void CheckForUpdates_Click(object sender, RoutedEventArgs e) => await _updates.CheckInteractivelyAsync();



   /// <summary>Shows the AppKit About dialog with one-click version copy.</summary>
   private async void About_Click(object sender, RoutedEventArgs e)
   {
      var dialog = new AboutDialog(AppIdentity.Info)
      {
         XamlRoot = Content.XamlRoot,
         SecondaryButtonText = "Copy version",
      };
      dialog.SecondaryButtonClick += (_, args) =>
      {
         args.Cancel = true;
         var package = new DataPackage();
         package.SetText($"{AppIdentity.Info.DisplayName} {BuildVersion.Describe(typeof(MainWindow).Assembly)}");
         try
         {
            Windows.ApplicationModel.DataTransfer.Clipboard.SetContent(package);
            dialog.SecondaryButtonText = "Version copied";
         }
         catch(System.Runtime.InteropServices.COMException)
         {
            dialog.SecondaryButtonText = "Retry copy";
         }
      };
      await DialogGuard.ShowAsync(dialog);
   }
}
