import AppKit
import SwiftUI

struct SettingsView: View {
    @Bindable var appState: AppState
    @State private var copiedURL: String?

    var body: some View {
        TabView {
            generalTab
                .tabItem {
                    Label("General", systemImage: "keyboard")
                }

            formattingTab
                .tabItem {
                    Label("Formatting", systemImage: "doc.richtext")
                }

            automationTab
                .tabItem {
                    Label("Shortcuts & URLs", systemImage: "wand.and.stars")
                }
        }
        .padding(18)
        .frame(width: 520, height: 470)
    }

    // MARK: - General Tab

    private var generalTab: some View {
        Form {
            Section("Global Print Shortcut") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Press this shortcut from any app to open the print dialog with your current clipboard ready to print.")
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    ShortcutRecorderView(
                        shortcut: $appState.shortcut,
                        status: appState.hotKeyStatus,
                        onReset: { appState.resetShortcutToDefault() }
                    )
                    .padding(.top, 4)
                }
            }

            Section("Behavior") {
                Toggle("Launch ClipboardPrintr at Login", isOn: $appState.launchAtLogin)

                if let error = appState.launchAtLoginError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                Toggle(
                    "Remember formatting adjustments made in the Print dialog",
                    isOn: $appState.rememberDialogChanges
                )

                Toggle(
                    "Show welcome window on launch",
                    isOn: $appState.showWelcomeOnLaunch
                )
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Formatting Tab

    private var formattingTab: some View {
        Form {
            Section("Text & Document Layout") {
                Picker("Default Style", selection: $appState.formattingOptions.textStyle) {
                    ForEach(TextFormattingStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }

                Picker("Font Size", selection: $appState.formattingOptions.fontSize) {
                    ForEach(FontSizePreset.allCases) { size in
                        Text(size.displayName).tag(size)
                    }
                }

                Picker("Margins", selection: $appState.formattingOptions.margins) {
                    ForEach(MarginPreset.allCases) { margin in
                        Text(margin.displayName).tag(margin)
                    }
                }

                Picker("Orientation", selection: $appState.formattingOptions.orientation) {
                    ForEach(PageOrientationPreference.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
            }

            Section("Smart Enhancements") {
                Toggle("Render Markdown headings, lists, tables & code blocks", isOn: $appState.formattingOptions.renderMarkdown)
                Toggle("Pretty-print minified JSON automatically", isOn: $appState.formattingOptions.prettyPrintJSON)
                Toggle("Dark-mode Ink Saver (darken white/light text for paper)", isOn: $appState.formattingOptions.normalizeDarkColors)
                Toggle("Show line numbers on source code & JSON", isOn: $appState.formattingOptions.showCodeLineNumbers)
            }

            Section("Photos & Page Chrome") {
                Picker("Image Scaling", selection: $appState.formattingOptions.imageScaling) {
                    ForEach(ImageScalingMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Toggle("Draw subtle border around photos", isOn: $appState.formattingOptions.imageBorder)
                Toggle("Show header (title, type & timestamp)", isOn: $appState.formattingOptions.showHeader)
                Toggle("Show page numbers in footer", isOn: $appState.formattingOptions.showPageNumbers)
            }

            Section {
                HStack {
                    Spacer()
                    Button("Reset Formatting Defaults") {
                        appState.resetFormattingDefaults()
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Shortcuts & Automation Tab

    private var automationTab: some View {
        Form {
            Section("Apple Shortcuts") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("ClipboardPrintr provides native actions in the macOS Shortcuts app:")
                        .font(.callout)
                    VStack(alignment: .leading, spacing: 4) {
                        Label("**Print Clipboard** — opens the print dialog (or prints directly)", systemImage: "clipboard")
                        Label("**Print Text** — formats and prints text from any Shortcut", systemImage: "doc.plaintext")
                        Label("**Print File or Image** — prints photos, PDFs, or files from a Shortcut", systemImage: "photo")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Button {
                        if let url = URL(string: "shortcuts://") {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Label("Open Shortcuts App", systemImage: "arrow.up.forward.app")
                    }
                    .padding(.top, 2)
                }
            }

            Section("URL Scheme (Raycast, Alfred, Terminal, Stream Deck)") {
                urlExampleRow(
                    title: "Open Print Dialog",
                    url: "clipboardprintr://print"
                )
                urlExampleRow(
                    title: "Print Immediately (No Dialog)",
                    url: "clipboardprintr://print?direct=true"
                )
                urlExampleRow(
                    title: "Print as Code with Narrow Margins",
                    url: "clipboardprintr://print?style=code&margins=narrow&linenumbers=true"
                )
            }

            Section("macOS Services Menu") {
                Text("Select text, images, or files in any Mac app, right-click → Services → **Print with ClipboardPrintr**.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func urlExampleRow(title: String, url: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.medium))
                Text(url)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            Spacer()
            Button(copiedURL == url ? "Copied" : "Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url, forType: .string)
                copiedURL = url
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    if copiedURL == url { copiedURL = nil }
                }
            }
            .controlSize(.small)
        }
    }
}
