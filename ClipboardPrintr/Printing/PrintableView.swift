import AppKit
import Foundation
import PDFKit

@MainActor
public final class PrintableDocumentView: NSView {
    public let content: ClipboardContent
    public var options: PrintFormattingOptions {
        didSet {
            if options != oldValue {
                invalidateLayout()
            }
        }
    }

    private var currentPrintInfo: NSPrintInfo
    private var lastLayoutSignature: LayoutSignature?

    // Text layout engine state
    private var textStorage: NSTextStorage?
    private var layoutManager: NSLayoutManager?
    private var pageContainers: [NSTextContainer] = []

    // Computed page geometry
    private var pageSize: NSSize = NSSize(width: 612, height: 792)
    private var pageCount: Int = 1

    private struct LayoutSignature: Equatable {
        let paperWidth: Int
        let paperHeight: Int
        let orientation: Int
        let options: PrintFormattingOptions
    }

    private let headerHeight: CGFloat = 26
    private let footerHeight: CGFloat = 22
    private let chromeGap: CGFloat = 10

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    public init(content: ClipboardContent, options: PrintFormattingOptions, printInfo: NSPrintInfo) {
        self.content = content
        self.options = options
        self.currentPrintInfo = printInfo
        let initialSize = printInfo.paperSize
        super.init(frame: NSRect(origin: .zero, size: initialSize))
        rebuildLayout(for: printInfo)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override var isFlipped: Bool { true }

    public var computedPageCount: Int {
        pageCount
    }

    public func invalidateLayout() {
        lastLayoutSignature = nil
        rebuildLayout(for: NSPrintOperation.current?.printInfo ?? currentPrintInfo)
        needsDisplay = true
    }

    // MARK: - AppKit Pagination

    public override func knowsPageRange(_ range: NSRangePointer) -> Bool {
        let activeInfo = NSPrintOperation.current?.printInfo ?? currentPrintInfo
        rebuildLayoutIfNeeded(for: activeInfo)
        range.pointee = NSRange(location: 1, length: max(1, pageCount))
        return true
    }

    public override func rectForPage(_ page: Int) -> NSRect {
        let activeInfo = NSPrintOperation.current?.printInfo ?? currentPrintInfo
        rebuildLayoutIfNeeded(for: activeInfo)
        let pageIndex = max(0, page - 1)
        return NSRect(
            x: 0,
            y: CGFloat(pageIndex) * pageSize.height,
            width: pageSize.width,
            height: pageSize.height
        )
    }

    // MARK: - Layout Calculation

    private func rebuildLayoutIfNeeded(for printInfo: NSPrintInfo) {
        let sig = LayoutSignature(
            paperWidth: Int(printInfo.paperSize.width.rounded()),
            paperHeight: Int(printInfo.paperSize.height.rounded()),
            orientation: printInfo.orientation.rawValue,
            options: options
        )
        if sig != lastLayoutSignature {
            rebuildLayout(for: printInfo)
        }
    }

    private func rebuildLayout(for printInfo: NSPrintInfo) {
        currentPrintInfo = printInfo
        pageSize = printInfo.paperSize
        if pageSize.width < 100 || pageSize.height < 100 {
            pageSize = NSSize(width: 612, height: 792)
        }

        lastLayoutSignature = LayoutSignature(
            paperWidth: Int(pageSize.width.rounded()),
            paperHeight: Int(pageSize.height.rounded()),
            orientation: printInfo.orientation.rawValue,
            options: options
        )

        let bodyRect = contentRect(for: pageSize, printInfo: printInfo)

        switch content.payload {
        case .empty, .sandboxedFiles:
            textStorage = nil
            layoutManager = nil
            pageContainers = []
            pageCount = 1

        case .images(let items):
            textStorage = nil
            layoutManager = nil
            pageContainers = []
            pageCount = max(1, items.count)

        case .pdf(let pdf, _):
            textStorage = nil
            layoutManager = nil
            pageContainers = []
            pageCount = max(1, pdf.pageCount)

        case .text, .attributedText, .url, .fileSummary:
            let attributed = TextFormattingEngine.format(content: content, options: options)
            let storage = NSTextStorage(attributedString: attributed)
            let manager = NSLayoutManager()
            manager.usesFontLeading = true
            storage.addLayoutManager(manager)

            var containers: [NSTextContainer] = []
            let containerSize = NSSize(
                width: max(80, bodyRect.width),
                height: max(80, bodyRect.height)
            )

            // Guard against runaway pagination on malformed inputs
            let maxPages = 500
            while containers.count < maxPages {
                let container = NSTextContainer(size: containerSize)
                container.lineFragmentPadding = 0
                manager.addTextContainer(container)
                containers.append(container)

                let glyphRange = manager.glyphRange(for: container)
                let lastLaidOutGlyph = NSMaxRange(glyphRange)
                let totalGlyphs = manager.numberOfGlyphs

                if totalGlyphs == 0 || lastLaidOutGlyph >= totalGlyphs {
                    break
                }
                if glyphRange.length == 0 {
                    // Prevent infinite loop if a single attachment/glyph exceeds container height
                    break
                }
            }

            textStorage = storage
            layoutManager = manager
            pageContainers = containers
            pageCount = max(1, containers.count)
        }

        let totalHeight = pageSize.height * CGFloat(pageCount)
        if frame.size.width != pageSize.width || frame.size.height != totalHeight {
            setFrameSize(NSSize(width: pageSize.width, height: totalHeight))
        }
    }

    private func pageMargins(for paperSize: NSSize, printInfo: NSPrintInfo) -> NSEdgeInsets {
        let desired = options.margins.points
        let imageable = printInfo.imageablePageBounds

        let hwLeft = max(0, imageable.minX)
        let hwRight = max(0, paperSize.width - imageable.maxX)
        let hwBottom = max(0, imageable.minY)
        let hwTop = max(0, paperSize.height - imageable.maxY)

        // Ensure margins never clip inside the printer's unprintable hardware zone
        return NSEdgeInsets(
            top: max(desired, hwTop + 8),
            left: max(desired, hwLeft + 8),
            bottom: max(desired, hwBottom + 8),
            right: max(desired, hwRight + 8)
        )
    }

    private func contentRect(for paperSize: NSSize, printInfo: NSPrintInfo) -> NSRect {
        let insets = pageMargins(for: paperSize, printInfo: printInfo)
        let topReserve = options.showHeader ? (headerHeight + chromeGap) : 0
        let bottomReserve = options.showPageNumbers ? (footerHeight + chromeGap) : 0

        let x = insets.left
        let y = insets.top + topReserve
        let width = max(80, paperSize.width - insets.left - insets.right)
        let height = max(80, paperSize.height - insets.top - insets.bottom - topReserve - bottomReserve)
        return NSRect(x: x, y: y, width: width, height: height)
    }

    // MARK: - Drawing

    public override func draw(_ dirtyRect: NSRect) {
        let activeInfo = NSPrintOperation.current?.printInfo ?? currentPrintInfo
        rebuildLayoutIfNeeded(for: activeInfo)

        guard pageSize.height > 0 else { return }
        let firstPage = max(0, Int(floor(dirtyRect.minY / pageSize.height)))
        let lastPage = min(pageCount - 1, Int(floor(max(0, dirtyRect.maxY - 0.5) / pageSize.height)))

        guard firstPage <= lastPage else { return }

        for pageIndex in firstPage...lastPage {
            let pageOrigin = NSPoint(x: 0, y: CGFloat(pageIndex) * pageSize.height)
            let pageRect = NSRect(origin: pageOrigin, size: pageSize)
            drawPage(index: pageIndex, in: pageRect, printInfo: activeInfo)
        }
    }

    private func drawPage(index pageIndex: Int, in pageRect: NSRect, printInfo: NSPrintInfo) {
        let insets = pageMargins(for: pageRect.size, printInfo: printInfo)
        let localBodyRect = contentRect(for: pageRect.size, printInfo: printInfo)
        let bodyRect = localBodyRect.offsetBy(dx: pageRect.minX, dy: pageRect.minY)

        if options.showHeader {
            drawHeader(in: pageRect, insets: insets, pageIndex: pageIndex)
        }

        switch content.payload {
        case .empty, .sandboxedFiles:
            break

        case .images(let items):
            if pageIndex < items.count {
                drawImageItem(items[pageIndex], in: bodyRect)
            }

        case .pdf(let pdf, _):
            if let pdfPage = pdf.page(at: pageIndex) {
                drawPDFPage(pdfPage, in: bodyRect)
            }

        case .text, .attributedText, .url, .fileSummary:
            drawTextPage(index: pageIndex, in: bodyRect)
        }

        if options.showPageNumbers {
            drawFooter(in: pageRect, insets: insets, pageIndex: pageIndex)
        }
    }

    private func drawHeader(in pageRect: NSRect, insets: NSEdgeInsets, pageIndex: Int) {
        let headerRect = NSRect(
            x: pageRect.minX + insets.left,
            y: pageRect.minY + insets.top,
            width: max(40, pageRect.width - insets.left - insets.right),
            height: headerHeight
        )

        let titleFont = NSFont.systemFont(ofSize: 9.0, weight: .semibold)
        let metaFont = NSFont.systemFont(ofSize: 8.5, weight: .regular)
        let titleColor = NSColor(calibratedWhite: 0.28, alpha: 1.0)
        let metaColor = NSColor(calibratedWhite: 0.48, alpha: 1.0)

        let leftText: String
        if case .images(let items) = content.payload, pageIndex < items.count, let caption = items[pageIndex].caption {
            leftText = caption
        } else {
            leftText = content.title
        }

        let rightText = "\(content.kind.displayBadge)  ·  \(Self.dateFormatter.string(from: content.capturedAt))"

        let rightAttrs: [NSAttributedString.Key: Any] = [
            .font: metaFont,
            .foregroundColor: metaColor
        ]
        let rightSize = (rightText as NSString).size(withAttributes: rightAttrs)
        let rightRect = NSRect(
            x: headerRect.maxX - rightSize.width,
            y: headerRect.minY + 3,
            width: rightSize.width,
            height: headerHeight - 8
        )
        (rightText as NSString).draw(in: rightRect, withAttributes: rightAttrs)

        let leftStyle = NSMutableParagraphStyle()
        leftStyle.lineBreakMode = .byTruncatingTail
        let leftAttrs: [NSAttributedString.Key: Any] = [
            .font: titleFont,
            .foregroundColor: titleColor,
            .paragraphStyle: leftStyle
        ]
        let leftWidth = max(40, headerRect.width - rightSize.width - 14)
        let leftRect = NSRect(
            x: headerRect.minX,
            y: headerRect.minY + 3,
            width: leftWidth,
            height: headerHeight - 8
        )
        (leftText as NSString).draw(in: leftRect, withAttributes: leftAttrs)

        // Subtle divider line
        let lineY = headerRect.maxY - 2
        let path = NSBezierPath()
        path.move(to: NSPoint(x: headerRect.minX, y: lineY))
        path.line(to: NSPoint(x: headerRect.maxX, y: lineY))
        path.lineWidth = 0.5
        NSColor(calibratedWhite: 0.84, alpha: 1.0).setStroke()
        path.stroke()
    }

    private func drawFooter(in pageRect: NSRect, insets: NSEdgeInsets, pageIndex: Int) {
        let footerRect = NSRect(
            x: pageRect.minX + insets.left,
            y: pageRect.maxY - insets.bottom - footerHeight,
            width: max(40, pageRect.width - insets.left - insets.right),
            height: footerHeight
        )

        // Subtle top divider
        let path = NSBezierPath()
        path.move(to: NSPoint(x: footerRect.minX, y: footerRect.minY + 2))
        path.line(to: NSPoint(x: footerRect.maxX, y: footerRect.minY + 2))
        path.lineWidth = 0.5
        NSColor(calibratedWhite: 0.86, alpha: 1.0).setStroke()
        path.stroke()

        let footerFont = NSFont.systemFont(ofSize: 8.5, weight: .regular)
        let footerColor = NSColor(calibratedWhite: 0.50, alpha: 1.0)
        let pageLabel = "Page \(pageIndex + 1) of \(pageCount)"

        let para = NSMutableParagraphStyle()
        para.alignment = .right
        let attrs: [NSAttributedString.Key: Any] = [
            .font: footerFont,
            .foregroundColor: footerColor,
            .paragraphStyle: para
        ]

        let textRect = NSRect(
            x: footerRect.minX,
            y: footerRect.minY + 6,
            width: footerRect.width,
            height: footerHeight - 6
        )
        (pageLabel as NSString).draw(in: textRect, withAttributes: attrs)
    }

    private func drawTextPage(index pageIndex: Int, in bodyRect: NSRect) {
        guard let layoutManager, pageIndex < pageContainers.count else { return }
        let container = pageContainers[pageIndex]
        let glyphRange = layoutManager.glyphRange(for: container)
        guard glyphRange.length > 0 else { return }

        NSGraphicsContext.saveGraphicsState()
        NSBezierPath.clip(bodyRect)
        layoutManager.drawBackground(forGlyphRange: glyphRange, at: bodyRect.origin)
        layoutManager.drawGlyphs(forGlyphRange: glyphRange, at: bodyRect.origin)
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawImageItem(_ item: PrintableImageItem, in bodyRect: NSRect) {
        let image = item.image
        let naturalSize = item.pixelSize.width > 0 && item.pixelSize.height > 0 ? item.pixelSize : image.size
        guard naturalSize.width > 0, naturalSize.height > 0 else { return }

        let targetRect: NSRect
        switch options.imageScaling {
        case .fit:
            let scale = min(bodyRect.width / naturalSize.width, bodyRect.height / naturalSize.height)
            let w = naturalSize.width * scale
            let h = naturalSize.height * scale
            targetRect = NSRect(
                x: bodyRect.minX + (bodyRect.width - w) / 2.0,
                y: bodyRect.minY + (bodyRect.height - h) / 2.0,
                width: w,
                height: h
            )

        case .fill:
            let scale = max(bodyRect.width / naturalSize.width, bodyRect.height / naturalSize.height)
            let w = naturalSize.width * scale
            let h = naturalSize.height * scale
            targetRect = NSRect(
                x: bodyRect.minX + (bodyRect.width - w) / 2.0,
                y: bodyRect.minY + (bodyRect.height - h) / 2.0,
                width: w,
                height: h
            )

        case .actualSize:
            // Use point size (image.size), clamping down only if it overflows the page
            let ptSize = image.size.width > 0 && image.size.height > 0 ? image.size : naturalSize
            let scale = min(1.0, min(bodyRect.width / ptSize.width, bodyRect.height / ptSize.height))
            let w = ptSize.width * scale
            let h = ptSize.height * scale
            targetRect = NSRect(
                x: bodyRect.minX + (bodyRect.width - w) / 2.0,
                y: bodyRect.minY + (bodyRect.height - h) / 2.0,
                width: w,
                height: h
            )
        }

        NSGraphicsContext.saveGraphicsState()
        NSBezierPath.clip(bodyRect)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: targetRect, from: .zero, operation: .sourceOver, fraction: 1.0, respectFlipped: true, hints: [
            .interpolation: NSNumber(value: NSImageInterpolation.high.rawValue)
        ])

        if options.imageBorder {
            let borderRect = options.imageScaling == .fill ? bodyRect : targetRect
            let strokePath = NSBezierPath(rect: borderRect.insetBy(dx: 0.5, dy: 0.5))
            strokePath.lineWidth = 0.75
            NSColor(calibratedWhite: 0.72, alpha: 1.0).setStroke()
            strokePath.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawPDFPage(_ pdfPage: PDFPage, in bodyRect: NSRect) {
        guard let cgContext = NSGraphicsContext.current?.cgContext else { return }
        let mediaBounds = pdfPage.bounds(for: .cropBox)
        guard mediaBounds.width > 0, mediaBounds.height > 0 else { return }

        let scale = min(bodyRect.width / mediaBounds.width, bodyRect.height / mediaBounds.height)
        let drawWidth = mediaBounds.width * scale
        let drawHeight = mediaBounds.height * scale
        let drawX = bodyRect.minX + (bodyRect.width - drawWidth) / 2.0
        let drawY = bodyRect.minY + (bodyRect.height - drawHeight) / 2.0

        cgContext.saveGState()
        cgContext.clip(to: bodyRect)

        // Because PrintableDocumentView is flipped (origin top-left), flip the PDF coordinate system
        // back to standard bottom-left before calling PDFPage.draw(with:to:).
        cgContext.translateBy(x: drawX, y: drawY + drawHeight)
        cgContext.scaleBy(x: scale, y: -scale)
        cgContext.translateBy(x: -mediaBounds.minX, y: -mediaBounds.minY)

        pdfPage.draw(with: .cropBox, to: cgContext)
        cgContext.restoreGState()
    }
}
