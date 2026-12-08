import AppKit
import Foundation
import SwiftUI

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    public var openSettingsWindowHandler: (() -> Void)?
    private var welcomeWindow: NSWindow?

    private var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        AppState.shared.startHotKeyListener()

        if !isRunningUnitTests && AppState.shared.shouldPresentWelcomeOnLaunch {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                self?.showWelcomeWindow()
            }
        }
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // When a user double-clicks ClipboardPrintr in Finder or /Applications while already running,
        // show the Welcome / Quick Actions window so launching the app always produces clear visual feedback.
        if !flag {
            showWelcomeWindow()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        return true
    }

    public func applicationWillTerminate(_ notification: Notification) {
        GlobalHotKeyManager.shared.unregister()
    }

    public func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            AppState.shared.handleURLCommand(url) { [weak self] in
                self?.openSettingsWindow()
            }
        }
    }

    public func showWelcomeWindow() {
        if let existing = welcomeWindow {
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let welcomeView = WelcomeView(
            appState: AppState.shared,
            onOpenSettings: { [weak self] in
                self?.openSettingsWindow()
            },
            onClose: { [weak self] in
                AppState.shared.markOnboardingCompleted()
                self?.welcomeWindow?.close()
            }
        )

        let hosting = NSHostingController(rootView: welcomeView)
        let window = NSWindow(contentViewController: hosting)
        window.title = "ClipboardPrintr"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()

        welcomeWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    public func openSettingsWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let openSettingsWindowHandler {
            openSettingsWindowHandler()
        } else {
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        }
    }

    // MARK: - macOS Services Menu Handler ("Print with ClipboardPrintr")

    @objc public func printFromService(
        _ pasteboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString>
    ) {
        let content = ClipboardInspector.inspect(pasteboard: pasteboard)
        guard !content.isEmpty else {
            error.pointee = "Nothing printable was selected." as NSString
            return
        }
        DispatchQueue.main.async {
            _ = AppState.shared.printSpecificContent(content, showPrintDialog: true)
        }
    }
}
