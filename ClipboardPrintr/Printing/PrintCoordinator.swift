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
