import AppKit
import SwiftUI

struct WelcomeView: View {
    @Bindable var appState: AppState
    let onOpenSettings: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 72, height: 72)

                Text("Welcome to ClipboardPrintr")
                    .font(.title2.weight(.bold))

                Text("Print anything on your clipboard — cleanly formatted — from anywhere on your Mac.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 12) {
                featureRow(
                    symbol: "menubar.arrow.up.rectangle",
                    title: "Lives in Your Menu Bar",
                    detail: "Click the printer icon in the top-right menu bar to preview your clipboard, drop files to print, or adjust formatting."
                )

                featureRow(
                    symbol: "keyboard",
                    title: "Press \(appState.shortcut?.displayString ?? "⇧⌘P") Anytime",
                    detail: "Copy text, Markdown, code, photos, or PDFs in any app and hit \(appState.shortcut?.displayString ?? "⇧⌘P") to open the Print dialog immediately."
                )

                featureRow(
                    symbol: "wand.and.stars",
                    title: "Works with Apple Shortcuts & Services",
                    detail: "Trigger Print Clipboard, Print Text, or Print File from Shortcuts, macOS Services, or clipboardprintr:// URLs."
                )
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.secondary.opacity(0.16), lineWidth: 1)
            )

            HStack(spacing: 10) {
                Button {
                    onClose()
                    DispatchQueue.main.async {
                        _ = appState.printClipboard(showPrintDialog: true)
                    }
                } label: {
                    Label("Print Clipboard", systemImage: "printer")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button {
                    onClose()
                    DispatchQueue.main.async {
                        _ = appState.chooseFilesAndPrint()
                    }
                } label: {
                    Label("Choose File…", systemImage: "doc.badge.plus")
                }
                .controlSize(.large)

                Button("Settings…") {
                    onOpenSettings()
                }
                .controlSize(.large)
            }

            Divider()

            HStack {
                Toggle("Show welcome window on launch", isOn: $appState.showWelcomeOnLaunch)
                    .toggleStyle(.checkbox)
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Spacer()

                Button("Get Started") {
                    appState.markOnboardingCompleted()
                    onClose()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 470)
    }

    private func featureRow(symbol: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .frame(width: 26, alignment: .center)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
