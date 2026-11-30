import AppKit
import SwiftUI

struct MenuBarContentView: View {
    @Bindable var appState: AppState
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerRow

            clipboardPreviewCard

            printButton

            Divider()

            quickFormattingSection

            Divider()

            footerRow
        }
        .padding(14)
        .frame(width: 332)
        .onAppear {
            appState.refreshClipboardPreview(force: true)
        }
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "printer.filled.and.paper")
                .font(.title3)
                .foregroundStyle(Color.accentColor)

            Text("ClipboardPrintr")
                .font(.headline)

            Spacer()

            if let shortcut = appState.shortcut {
                Text(shortcut.displayString)
                    .font(.system(.caption, design: .rounded).weight(.semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.secondary.opacity(0.14))
                    )
                    .foregroundStyle(.secondary)
                    .help("Global Print Shortcut")
            }

            Button {
                appState.refreshClipboardPreview(force: true)
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.borderless)
            .help("Refresh Clipboard Preview")
        }
    }

    private var clipboardPreviewCard: some View {
        let item = appState.currentClipboard

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                if let thumb = item.thumbnail {
                    Image(nsImage: thumb)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 58, height: 58)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(Color.secondary.opacity(0.25), lineWidth: 0.75)
                        )
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(item.isEmpty ? Color.secondary.opacity(0.10) : Color.accentColor.opacity(0.12))
                            .frame(width: 42, height: 42)
                        Image(systemName: item.kind.systemSymbolName)
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(item.isEmpty ? Color.secondary : Color.accentColor)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(item.kind.displayBadge)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Capsule().fill(item.isEmpty ? Color.secondary.opacity(0.14) : Color.accentColor.opacity(0.16))
                            )
                            .foregroundStyle(item.isEmpty ? Color.secondary : Color.accentColor)

                        Spacer()
                    }

                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)

                    Text(item.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            if let snippet = item.previewText, !snippet.isEmpty {
                Text(snippet)
                    .font(isCodeLike(item.kind) ? .system(.caption, design: .monospaced) : .caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor).opacity(0.65))
                    )
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.secondary.opacity(0.18), lineWidth: 1)
        )
    }

    private var printButton: some View {
        Button {
            dismissMenuBarAndPrint()
        } label: {
            HStack {
                Image(systemName: "printer")
                Text("Print Clipboard…")
                    .fontWeight(.semibold)
                Spacer()
                if let shortcut = appState.shortcut {
                    Text(shortcut.displayString)
                        .font(.caption.weight(.medium))
                        .opacity(0.85)
                }
            }
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(appState.currentClipboard.isEmpty)
        .keyboardShortcut(.return, modifiers: [])
    }

    private var quickFormattingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Quick Formatting")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            if case .image = appState.currentClipboard.kind {
                HStack {
                    Text("Scaling")
                        .font(.callout)
                    Spacer()
                    Picker("", selection: $appState.formattingOptions.imageScaling) {
                        ForEach(ImageScalingMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 210)
                }
            } else if !appState.currentClipboard.kind.isVisualMedia {
                HStack {
                    Text("Style")
                        .font(.callout)
                    Spacer()
                    Picker("", selection: $appState.formattingOptions.textStyle) {
                        ForEach(TextFormattingStyle.allCases) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 185)
                }
            }

            HStack {
                Text("Margins")
                    .font(.callout)
                Spacer()
                Picker("", selection: $appState.formattingOptions.margins) {
                    Text("Narrow").tag(MarginPreset.narrow)
                    Text("Standard").tag(MarginPreset.standard)
                    Text("Wide").tag(MarginPreset.wide)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 210)
            }

            HStack(spacing: 16) {
                Toggle("Header", isOn: $appState.formattingOptions.showHeader)
                Toggle("Page Numbers", isOn: $appState.formattingOptions.showPageNumbers)
                Spacer()
            }
            .toggleStyle(.checkbox)
            .font(.callout)
        }
    }

    private var footerRow: some View {
        HStack {
            Button {
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            } label: {
                Label("Settings…", systemImage: "gearshape")
            }
            .buttonStyle(.borderless)
            .keyboardShortcut(",", modifiers: .command)

            Spacer()

            Button("Quit") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .keyboardShortcut("q", modifiers: .command)
        }
        .font(.callout)
    }

    private func isCodeLike(_ kind: ClipboardContentKind) -> Bool {
        switch kind {
        case .code, .json: return true
        default: return false
        }
    }

    private func dismissMenuBarAndPrint() {
        for window in NSApp.windows where window.className.contains("MenuBarExtra") {
            window.close()
        }
        DispatchQueue.main.async {
            _ = appState.printClipboard(showPrintDialog: true)
        }
    }
}
