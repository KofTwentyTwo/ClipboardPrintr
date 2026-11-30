import AppKit
import Foundation

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    public var openSettingsWindowHandler: (() -> Void)?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        AppState.shared.startHotKeyListener()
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
