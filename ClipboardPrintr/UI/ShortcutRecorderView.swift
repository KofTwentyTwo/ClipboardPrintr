import AppKit
import SwiftUI

struct ShortcutRecorderView: View {
    @Binding var shortcut: HotkeyShortcut?
    let status: HotKeyRegistrationStatus
    let onReset: () -> Void

    @State private var isRecording = false
    @State private var eventMonitor: Any?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    toggleRecording()
                } label: {
                    HStack(spacing: 6) {
                        if isRecording {
                            Image(systemName: "record.circle")
                                .foregroundStyle(.red)
                                .symbolEffect(.pulse)
                            Text("Press shortcut…")
                                .foregroundStyle(.primary)
                        } else if let shortcut {
                            Text(shortcut.displayString)
                                .font(.system(.body, design: .rounded).weight(.semibold))
                                .foregroundStyle(.primary)
                        } else {
                            Text("Click to Record Shortcut")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(minWidth: 165)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isRecording ? Color.accentColor.opacity(0.14) : Color(nsColor: .controlBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(
                                isRecording ? Color.accentColor : Color.secondary.opacity(0.32),
                                lineWidth: isRecording ? 1.5 : 1
                            )
                    )
                }
                .buttonStyle(.plain)

                if shortcut != .defaultPrintShortcut {
                    Button("Reset (⇧⌘P)") {
                        stopRecording()
                        onReset()
                    }
                    .controlSize(.small)
                }

                if shortcut != nil {
                    Button {
                        stopRecording()
                        shortcut = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Disable global shortcut")
                }
            }

            statusLine
        }
        .onDisappear {
            stopRecording()
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        if isRecording {
            Text("Press a key combination with ⌘, ⌥, or ⌃ (e.g. ⇧⌘P). Press Esc to cancel.")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            switch status {
            case .registered(let active):
                Label("\(active.displayString) is active system-wide (no Accessibility permission required)", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
            case .disabled:
                Label("Global keyboard shortcut is disabled", systemImage: "pause.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .failed(let code):
                Label("Could not register shortcut (error \(code)). Try another key combination.", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
    }

    private func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    private func startRecording() {
        stopRecording()
        isRecording = true

        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Escape cancels recording
            if event.keyCode == 53 && event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty {
                stopRecording()
                return nil
            }

            if let recorded = HotkeyShortcut(event: event) {
                shortcut = recorded
                stopRecording()
                return nil
            }

            NSSound.beep()
            return nil
        }
    }

    private func stopRecording() {
        isRecording = false
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }
}
