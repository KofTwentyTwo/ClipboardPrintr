import AppKit
import Foundation
import Observation
import ServiceManagement

@Observable
@MainActor
public final class AppState {
    public static let shared = AppState()

    private enum Keys {
        static let formattingOptions = "ClipboardPrintr.formattingOptions.v1"
        static let hotkeyShortcut = "ClipboardPrintr.hotkeyShortcut.v1"
        static let hotkeyDisabled = "ClipboardPrintr.hotkeyDisabled.v1"
        static let rememberDialogChanges = "ClipboardPrintr.rememberDialogChanges.v1"
        static let hasCompletedOnboarding = "ClipboardPrintr.hasCompletedOnboarding.v1"
        static let showWelcomeOnLaunch = "ClipboardPrintr.showWelcomeOnLaunch.v1"
    }

    public var formattingOptions: PrintFormattingOptions {
        didSet { saveFormattingOptions() }
    }

    public var shortcut: HotkeyShortcut? {
        didSet {
            saveShortcut()
            reregisterHotKey()
        }
    }

    public var rememberDialogChanges: Bool {
        didSet {
            UserDefaults.standard.set(rememberDialogChanges, forKey: Keys.rememberDialogChanges)
        }
    }

    public var hasCompletedOnboarding: Bool {
        didSet {
            UserDefaults.standard.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding)
        }
    }

    public var showWelcomeOnLaunch: Bool {
        didSet {
            UserDefaults.standard.set(showWelcomeOnLaunch, forKey: Keys.showWelcomeOnLaunch)
        }
    }

    public var shouldPresentWelcomeOnLaunch: Bool {
        !hasCompletedOnboarding || showWelcomeOnLaunch
    }

    public private(set) var hotKeyStatus: HotKeyRegistrationStatus = .disabled
    public private(set) var currentClipboard: ClipboardContent = .empty
    public private(set) var lastPrintResult: PrintResult?
    public var launchAtLoginError: String?

    private var lastObservedChangeCount: Int = -1

    public var launchAtLogin: Bool {
        get {
            SMAppService.mainApp.status == .enabled
        }
        set {
            launchAtLoginError = nil
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                launchAtLoginError = error.localizedDescription
            }
        }
    }

    private init() {
        // Load formatting options
        if let data = UserDefaults.standard.data(forKey: Keys.formattingOptions),
           let decoded = try? JSONDecoder().decode(PrintFormattingOptions.self, from: data) {
            self.formattingOptions = decoded
        } else {
            self.formattingOptions = .default
        }

        // Load shortcut (default: Shift-Command-P)
        if UserDefaults.standard.bool(forKey: Keys.hotkeyDisabled) {
            self.shortcut = nil
        } else if let data = UserDefaults.standard.data(forKey: Keys.hotkeyShortcut),
                  let decoded = try? JSONDecoder().decode(HotkeyShortcut.self, from: data) {
            self.shortcut = decoded
        } else {
            self.shortcut = .defaultPrintShortcut
        }

        if UserDefaults.standard.object(forKey: Keys.rememberDialogChanges) != nil {
            self.rememberDialogChanges = UserDefaults.standard.bool(forKey: Keys.rememberDialogChanges)
        } else {
            self.rememberDialogChanges = true
        }

        self.hasCompletedOnboarding = UserDefaults.standard.bool(forKey: Keys.hasCompletedOnboarding)
        self.showWelcomeOnLaunch = UserDefaults.standard.bool(forKey: Keys.showWelcomeOnLaunch)

        refreshClipboardPreview(force: true)
    }

    public func startHotKeyListener() {
        reregisterHotKey()
    }

    public func reregisterHotKey() {
        hotKeyStatus = GlobalHotKeyManager.shared.register(shortcut: shortcut) { [weak self] in
            self?.triggerHotKeyPrint()
        }
    }

    public func resetShortcutToDefault() {
        shortcut = .defaultPrintShortcut
    }

    public func resetFormattingDefaults() {
        formattingOptions = .default
    }

    public func markOnboardingCompleted() {
        hasCompletedOnboarding = true
    }

    @discardableResult
    public func chooseFilesAndPrint() -> PrintResult {
        let shouldPersist = rememberDialogChanges
        let result = PrintCoordinator.shared.chooseFilesAndPrint(
            options: formattingOptions,
            showPrintDialog: true,
            persistOptionsOnChange: shouldPersist ? { [weak self] updated in
                self?.formattingOptions = updated
            } : nil
        )
        lastPrintResult = result
        return result
    }

    @discardableResult
    public func printDroppedFileURLs(_ urls: [URL]) -> PrintResult {
        let shouldPersist = rememberDialogChanges
        let result = PrintCoordinator.shared.printSecurityScopedFileURLs(
            urls,
            options: formattingOptions,
            showPrintDialog: true,
            persistOptionsOnChange: shouldPersist ? { [weak self] updated in
                self?.formattingOptions = updated
            } : nil
        )
        lastPrintResult = result
        return result
    }

    public func refreshClipboardPreview(force: Bool = false) {
        let changeCount = NSPasteboard.general.changeCount
        guard force || changeCount != lastObservedChangeCount else { return }
        lastObservedChangeCount = changeCount
        currentClipboard = ClipboardInspector.inspect(pasteboard: .general)
    }

    @discardableResult
    public func printClipboard(
        optionsOverride: PrintFormattingOptions? = nil,
        showPrintDialog: Bool = true
    ) -> PrintResult {
        refreshClipboardPreview(force: true)
        let activeOptions = optionsOverride ?? formattingOptions
        let shouldPersist = optionsOverride == nil && rememberDialogChanges
        let result = PrintCoordinator.shared.printContent(
            currentClipboard,
            options: activeOptions,
            showPrintDialog: showPrintDialog,
            persistOptionsOnChange: shouldPersist ? { [weak self] updated in
                self?.formattingOptions = updated
            } : nil
        )
        lastPrintResult = result
        return result
    }

    @discardableResult
    public func printSpecificContent(
        _ content: ClipboardContent,
        optionsOverride: PrintFormattingOptions? = nil,
        showPrintDialog: Bool = true
    ) -> PrintResult {
        let activeOptions = optionsOverride ?? formattingOptions
        let shouldPersist = optionsOverride == nil && rememberDialogChanges
        let result = PrintCoordinator.shared.printContent(
            content,
            options: activeOptions,
            showPrintDialog: showPrintDialog,
            persistOptionsOnChange: shouldPersist ? { [weak self] updated in
                self?.formattingOptions = updated
            } : nil
        )
        lastPrintResult = result
        return result
    }

    public func handleURLCommand(_ url: URL, openSettingsAction: (() -> Void)? = nil) {
        guard let command = URLCommandHandler.parse(url: url) else { return }
        switch command {
        case .printClipboard(let direct, let overrides):
            let options = overrides.applying(to: formattingOptions)
            let hasOverrides = overrides != URLFormattingOverrides()
            _ = printClipboard(
                optionsOverride: hasOverrides ? options : nil,
                showPrintDialog: !direct
            )

        case .printText(let text, let title, let direct, let overrides):
            let content = ClipboardInspector.contentFromPlainText(text, sourceFilename: title)
            let options = overrides.applying(to: formattingOptions)
            _ = printSpecificContent(
                content,
                optionsOverride: options,
                showPrintDialog: !direct
            )

        case .openSettings:
            openSettingsAction?()
        }
    }

    private func triggerHotKeyPrint() {
        // Close any open menu bar popover cleanly before presenting the print dialog
        for window in NSApp.windows where window.className.contains("MenuBarExtra") {
            window.close()
        }
        _ = printClipboard(showPrintDialog: true)
    }

    private func saveFormattingOptions() {
        if let encoded = try? JSONEncoder().encode(formattingOptions) {
            UserDefaults.standard.set(encoded, forKey: Keys.formattingOptions)
        }
    }

    private func saveShortcut() {
        if let shortcut {
            UserDefaults.standard.set(false, forKey: Keys.hotkeyDisabled)
            if let encoded = try? JSONEncoder().encode(shortcut) {
                UserDefaults.standard.set(encoded, forKey: Keys.hotkeyShortcut)
            }
        } else {
            UserDefaults.standard.set(true, forKey: Keys.hotkeyDisabled)
            UserDefaults.standard.removeObject(forKey: Keys.hotkeyShortcut)
        }
    }
}
