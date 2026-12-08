import AppKit
import Foundation
import PDFKit

public enum PrintResult: Equatable, Sendable {
    case printed
    case cancelled
    case emptyClipboard
    case alreadyPrinting
    case failed(String)
}

@MainActor
public final class PrintCoordinator {
    public static let shared = PrintCoordinator()

    private(set) public var isPresentingPrintDialog = false

    private init() {}

    @discardableResult
    public func printCurrentClipboard(
        options: PrintFormattingOptions,
        showPrintDialog: Bool = true,
        pasteboard: NSPasteboard = .general,
        persistOptionsOnChange: ((PrintFormattingOptions) -> Void)? = nil
    ) -> PrintResult {
        let content = ClipboardInspector.inspect(pasteboard: pasteboard)
        return printContent(
            content,
            options: options,
            showPrintDialog: showPrintDialog,
            persistOptionsOnChange: persistOptionsOnChange
        )
    }

    @discardableResult
    public func printContent(
        _ content: ClipboardContent,
        options: PrintFormattingOptions,
        showPrintDialog: Bool = true,
        persistOptionsOnChange: ((PrintFormattingOptions) -> Void)? = nil
    ) -> PrintResult {
        guard !content.isEmpty else {
            if showPrintDialog {
                presentEmptyClipboardAlert()
            }
            return .emptyClipboard
        }

        guard !isPresentingPrintDialog else {
            NSApp.activate(ignoringOtherApps: true)
            return .alreadyPrinting
        }

        // If the App Sandbox denied direct read access to Finder-copied file(s),
        // present a pre-navigated NSOpenPanel so the user can grant one-click read permission.
        if case .sandboxedFiles(let urls) = content.payload {
            return requestSandboxAccessAndPrint(
                urls: urls,
                options: options,
                showPrintDialog: showPrintDialog,
                persistOptionsOnChange: persistOptionsOnChange
            )
        }

        let printInfo = makePrintInfo(for: content, options: options)
        let printableView = PrintableDocumentView(
            content: content,
            options: options,
            printInfo: printInfo
        )

        let operation = NSPrintOperation(view: printableView, printInfo: printInfo)
        operation.showsPrintPanel = showPrintDialog
        operation.showsProgressPanel = true
        operation.jobTitle = sanitizedJobTitle(content.title)

        if showPrintDialog {
            let panel = operation.printPanel
            panel.options = [
                .showsCopies,
                .showsPageRange,
                .showsPaperSize,
                .showsOrientation,
                .showsScaling,
                .showsPreview
            ]

            let accessory = PrintAccessoryViewController(
                contentKind: content.kind,
                initialOptions: options,
                onOptionsChanged: { updated in
                    printableView.options = updated
                    persistOptionsOnChange?(updated)
                }
            )
            panel.addAccessoryController(accessory)
        }

        isPresentingPrintDialog = true
        defer { isPresentingPrintDialog = false }

        if showPrintDialog {
            NSApp.activate(ignoringOtherApps: true)
        }

        let didRun = operation.run()
        return didRun ? .printed : .cancelled
    }

    public func makePrintInfo(
        for content: ClipboardContent,
        options: PrintFormattingOptions
    ) -> NSPrintInfo {
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        // PrintableDocumentView manages margins precisely (respecting hardware imageable bounds)
        info.leftMargin = 0
        info.rightMargin = 0
        info.topMargin = 0
        info.bottomMargin = 0
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        info.horizontalPagination = .clip
        info.verticalPagination = .automatic

        switch options.orientation {
        case .portrait:
            info.orientation = .portrait
        case .landscape:
            info.orientation = .landscape
        case .auto:
            info.orientation = shouldPreferLandscape(for: content) ? .landscape : .portrait
        }

        return info
    }

    private func shouldPreferLandscape(for content: ClipboardContent) -> Bool {
        switch content.payload {
        case .images(let items):
            return items.first?.isLandscape == true
        case .pdf(let pdf, _):
            if let page = pdf.page(at: 0) {
                let bounds = page.bounds(for: .cropBox)
                return bounds.width > bounds.height * 1.1
            }
            return false
        default:
            return false
        }
    }

    private func sanitizedJobTitle(_ title: String) -> String {
        let cleaned = title
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty {
            return "ClipboardPrintr Document"
        }
        return String(cleaned.prefix(80))
    }

    @discardableResult
    public func chooseFilesAndPrint(
        initialDirectory: URL? = nil,
        message: String? = nil,
        options: PrintFormattingOptions,
        showPrintDialog: Bool = true,
        persistOptionsOnChange: ((PrintFormattingOptions) -> Void)? = nil
    ) -> PrintResult {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Print"
        panel.message = message ?? "Choose an image, PDF, or text file to format and print with ClipboardPrintr."
        if let initialDirectory {
            panel.directoryURL = initialDirectory
        }

        guard panel.runModal() == .OK, !panel.urls.isEmpty else {
            return .cancelled
        }
        return printSecurityScopedFileURLs(
            panel.urls,
            options: options,
            showPrintDialog: showPrintDialog,
            persistOptionsOnChange: persistOptionsOnChange
        )
    }

    @discardableResult
    public func printSecurityScopedFileURLs(
        _ urls: [URL],
        options: PrintFormattingOptions,
        showPrintDialog: Bool = true,
        persistOptionsOnChange: ((PrintFormattingOptions) -> Void)? = nil
    ) -> PrintResult {
        let accessed = urls.filter { $0.startAccessingSecurityScopedResource() }
        defer {
            for url in accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }

        guard let content = ClipboardInspector.contentFromFileURLs(urls),
              case .sandboxedFiles = content.payload else {
            if let content = ClipboardInspector.contentFromFileURLs(urls) {
                return printContent(
                    content,
                    options: options,
                    showPrintDialog: showPrintDialog,
                    persistOptionsOnChange: persistOptionsOnChange
                )
            }
            return .failed("Could not read the selected file(s).")
        }
        return .failed("Permission to read the selected file(s) was not granted.")
    }

    private func requestSandboxAccessAndPrint(
        urls: [URL],
        options: PrintFormattingOptions,
        showPrintDialog: Bool,
        persistOptionsOnChange: ((PrintFormattingOptions) -> Void)?
    ) -> PrintResult {
        let names = urls.map(\.lastPathComponent).prefix(3).joined(separator: ", ")
        let directory = urls.first?.deletingLastPathComponent()
        let message = "macOS App Sandbox requires one-time permission to read \(names). Select \(urls.count == 1 ? "the file" : "the files") and click Print."
        return chooseFilesAndPrint(
            initialDirectory: directory,
            message: message,
            options: options,
            showPrintDialog: showPrintDialog,
            persistOptionsOnChange: persistOptionsOnChange
        )
    }

    private func presentEmptyClipboardAlert() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Clipboard is Empty"
        alert.informativeText = "Copy text, an image, a PDF, or a file first, then press ⇧⌘P (or click Print Clipboard) to print."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
