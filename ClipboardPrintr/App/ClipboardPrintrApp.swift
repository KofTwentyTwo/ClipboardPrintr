import AppIntents
import SwiftUI

@main
struct ClipboardPrintrApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appState = AppState.shared

    init() {
        ClipboardPrintrShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarContentView(appState: appState)
        } label: {
            Image(systemName: "printer.filled.and.paper")
                .accessibilityLabel("ClipboardPrintr")
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(appState: appState)
        }
        .defaultSize(width: 520, height: 470)
    }
}
