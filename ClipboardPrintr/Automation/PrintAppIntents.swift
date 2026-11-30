import AppIntents
import AppKit
import Foundation

// MARK: - AppEnums for Apple Shortcuts

public enum PrintStyleAppEnum: String, AppEnum {
    case auto
    case document
    case editorial
    case code
    case compact

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Formatting Style"

    public static let caseDisplayRepresentations: [PrintStyleAppEnum: DisplayRepresentation] = [
        .auto: "Auto (Smart)",
        .document: "Clean Sans",
        .editorial: "Editorial Serif",
        .code: "Monospace / Code",
        .compact: "Compact"
    ]

    public var toFormattingStyle: TextFormattingStyle {
        TextFormattingStyle(rawValue: rawValue) ?? .auto
    }
}

public enum MarginAppEnum: String, AppEnum {
    case narrow
    case standard
    case wide

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Page Margins"

    public static let caseDisplayRepresentations: [MarginAppEnum: DisplayRepresentation] = [
        .narrow: "Narrow (0.5\")",
        .standard: "Standard (0.75\")",
        .wide: "Wide (1.0\")"
    ]

    public var toMarginPreset: MarginPreset {
        MarginPreset(rawValue: rawValue) ?? .standard
    }
}

// MARK: - Print Clipboard Intent

public struct PrintClipboardIntent: AppIntent {
    public static let title: LocalizedStringResource = "Print Clipboard"
    public static let description = IntentDescription(
        "Formats and prints whatever is currently on your clipboard — text, Markdown, code, photos, PDFs, or copied files."
    )
    public static let openAppWhenRun: Bool = true

    @Parameter(
        title: "Show Print Dialog",
        description: "Show the macOS Print dialog with a live preview before printing. Turn off to print immediately.",
        default: true
    )
    public var showPrintDialog: Bool

    @Parameter(title: "Formatting Style")
    public var style: PrintStyleAppEnum?

    @Parameter(title: "Margins")
    public var margins: MarginAppEnum?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        var options = AppState.shared.formattingOptions
        if let style { options.textStyle = style.toFormattingStyle }
        if let margins { options.margins = margins.toMarginPreset }

        AppState.shared.refreshClipboardPreview()
        let content = AppState.shared.currentClipboard
        guard !content.isEmpty else {
            return .result(dialog: "Your clipboard is empty. Copy text, an image, or a PDF first.")
        }

        if showPrintDialog {
            // Defer slightly so Shortcuts finishes handing focus before the modal print dialog runs
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                AppState.shared.printClipboard(optionsOverride: options, showPrintDialog: true)
            }
            return .result(dialog: "Opened the print dialog for \(content.kind.displayBadge.lowercased()).")
        } else {
            let result = AppState.shared.printClipboard(optionsOverride: options, showPrintDialog: false)
            switch result {
            case .printed:
                return .result(dialog: "Sent \(content.title) to the printer.")
            case .cancelled:
                return .result(dialog: "Printing was cancelled.")
            case .emptyClipboard:
                return .result(dialog: "Your clipboard is empty.")
            case .alreadyPrinting:
                return .result(dialog: "A print dialog is already open.")
            case .failed(let message):
                return .result(dialog: "Could not print: \(message)")
            }
        }
    }
}

// MARK: - Print Text Intent

public struct PrintTextIntent: AppIntent {
    public static let title: LocalizedStringResource = "Print Text"
    public static let description = IntentDescription(
        "Formats and prints text passed from a Shortcut using ClipboardPrintr."
    )
    public static let openAppWhenRun: Bool = true

    @Parameter(title: "Text")
    public var text: String

    @Parameter(title: "Title")
    public var documentTitle: String?

    @Parameter(title: "Formatting Style")
    public var style: PrintStyleAppEnum?

    @Parameter(title: "Show Print Dialog", default: true)
    public var showPrintDialog: Bool

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        var options = AppState.shared.formattingOptions
        if let style { options.textStyle = style.toFormattingStyle }

        let content = ClipboardInspector.contentFromPlainText(text, sourceFilename: documentTitle)
        guard !content.isEmpty else {
            return .result(dialog: "There was no text to print.")
        }

        if showPrintDialog {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                AppState.shared.printSpecificContent(content, optionsOverride: options, showPrintDialog: true)
            }
            return .result(dialog: "Opened the print dialog.")
        } else {
            let result = AppState.shared.printSpecificContent(content, optionsOverride: options, showPrintDialog: false)
            return .result(dialog: result == .printed ? "Sent text to the printer." : "Printing did not complete.")
        }
    }
}

// MARK: - Print File or Image Intent

public struct PrintFileIntent: AppIntent {
    public static let title: LocalizedStringResource = "Print File or Image"
    public static let description = IntentDescription(
        "Formats and prints a photo, PDF, or text file passed from a Shortcut."
    )
    public static let openAppWhenRun: Bool = true

    @Parameter(title: "File or Image")
    public var file: IntentFile

    @Parameter(title: "Show Print Dialog", default: true)
    public var showPrintDialog: Bool

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let options = AppState.shared.formattingOptions
        let tempDir = FileManager.default.temporaryDirectory
        let safeName = file.filename.isEmpty ? "ShortcutItem" : file.filename
        let tempURL = tempDir.appendingPathComponent(UUID().uuidString + "_" + safeName)
        try file.data.write(to: tempURL)

        guard let content = ClipboardInspector.contentFromFileURLs([tempURL]) else {
            try? FileManager.default.removeItem(at: tempURL)
            return .result(dialog: "Could not read the file for printing.")
        }

        if showPrintDialog {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                AppState.shared.printSpecificContent(content, optionsOverride: options, showPrintDialog: true)
                try? FileManager.default.removeItem(at: tempURL)
            }
            return .result(dialog: "Opened the print dialog for \(safeName).")
        } else {
            let result = AppState.shared.printSpecificContent(content, optionsOverride: options, showPrintDialog: false)
            try? FileManager.default.removeItem(at: tempURL)
            return .result(dialog: result == .printed ? "Sent \(safeName) to the printer." : "Printing did not complete.")
        }
    }
}

// MARK: - App Shortcuts Provider (Auto-discovered by Shortcuts & Siri)

public struct ClipboardPrintrShortcuts: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PrintClipboardIntent(),
            phrases: [
                "Print clipboard with \(.applicationName)",
                "Print what I copied with \(.applicationName)",
                "Quick print with \(.applicationName)"
            ],
            shortTitle: "Print Clipboard",
            systemImageName: "printer.filled.and.paper"
        )
    }
}
