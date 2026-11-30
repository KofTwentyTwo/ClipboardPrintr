import AppKit
import SwiftUI

@MainActor
public final class PrintAccessoryViewController: NSViewController, NSPrintPanelAccessorizing {
    /// KVO-observed by NSPrintPanel to refresh live print preview whenever formatting options change.
    @objc public dynamic var formattingRevision: Int = 0

    private let contentKind: ClipboardContentKind
    private var currentOptions: PrintFormattingOptions
    private let onOptionsChanged: (PrintFormattingOptions) -> Void

    public init(
        contentKind: ClipboardContentKind,
        initialOptions: PrintFormattingOptions,
        onOptionsChanged: @escaping (PrintFormattingOptions) -> Void
    ) {
        self.contentKind = contentKind
        self.currentOptions = initialOptions
        self.onOptionsChanged = onOptionsChanged
        super.init(nibName: nil, bundle: nil)
        self.title = "ClipboardPrintr Formatting"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func loadView() {
        let accessoryView = PrintAccessorySwiftUIView(
            contentKind: contentKind,
            options: currentOptions,
            onChange: { [weak self] updated in
                guard let self else { return }
                self.currentOptions = updated
                self.onOptionsChanged(updated)
                self.formattingRevision += 1
            }
        )
        let hostingView = NSHostingView(rootView: accessoryView)
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        let fitting = hostingView.fittingSize
        hostingView.frame = NSRect(origin: .zero, size: NSSize(width: max(360, fitting.width), height: max(140, fitting.height)))
        self.view = hostingView
    }

    // MARK: - NSPrintPanelAccessorizing

    public func localizedSummaryItems() -> [[NSPrintPanel.AccessorySummaryKey: String]] {
        var items: [[NSPrintPanel.AccessorySummaryKey: String]] = [
            [.itemName: "Content", .itemDescription: contentKind.displayBadge],
            [.itemName: "Margins", .itemDescription: currentOptions.margins.displayName]
        ]

        if contentKind.isVisualMedia {
            if case .image = contentKind {
                items.append([.itemName: "Image Scaling", .itemDescription: currentOptions.imageScaling.displayName])
            }
        } else {
            items.append([.itemName: "Text Style", .itemDescription: currentOptions.textStyle.displayName])
            items.append([.itemName: "Font Size", .itemDescription: currentOptions.fontSize.displayName])
        }

        items.append([.itemName: "Header & Page Numbers", .itemDescription: summaryChromeLabel()])
        return items
    }

    public func keyPathsForValuesAffectingPreview() -> Set<String> {
        ["formattingRevision"]
    }

    private func summaryChromeLabel() -> String {
        switch (currentOptions.showHeader, currentOptions.showPageNumbers) {
        case (true, true): return "Header & Page Numbers"
        case (true, false): return "Header Only"
        case (false, true): return "Page Numbers Only"
        case (false, false): return "None"
        }
    }
}

private struct PrintAccessorySwiftUIView: View {
    let contentKind: ClipboardContentKind
    @State var options: PrintFormattingOptions
    let onChange: (PrintFormattingOptions) -> Void

    private var isImage: Bool {
        if case .image = contentKind { return true }
        return false
    }

    private var isCodeOrJSON: Bool {
        switch contentKind {
        case .code, .json: return true
        default: return options.textStyle == .code
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(contentKind.displayBadge, systemImage: contentKind.systemSymbolName)
                    .font(.headline)
                Spacer()
                Text("Live preview updates automatically")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 8) {
                if isImage {
                    GridRow {
                        Text("Image Scaling:")
                            .foregroundStyle(.secondary)
                            .gridColumnAlignment(.trailing)
                        Picker("", selection: $options.imageScaling) {
                            ForEach(ImageScalingMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                    }
                } else if !contentKind.isVisualMedia {
                    GridRow {
                        Text("Text Style:")
                            .foregroundStyle(.secondary)
                            .gridColumnAlignment(.trailing)
                        Picker("", selection: $options.textStyle) {
                            ForEach(TextFormattingStyle.allCases) { style in
                                Text(style.displayName).tag(style)
                            }
                        }
                        .labelsHidden()
                    }

                    GridRow {
                        Text("Font Size:")
                            .foregroundStyle(.secondary)
                            .gridColumnAlignment(.trailing)
                        Picker("", selection: $options.fontSize) {
                            ForEach(FontSizePreset.allCases) { size in
                                Text(size.displayName).tag(size)
                            }
                        }
                        .labelsHidden()
                    }
                }

                GridRow {
                    Text("Margins:")
                        .foregroundStyle(.secondary)
                        .gridColumnAlignment(.trailing)
                    Picker("", selection: $options.margins) {
                        ForEach(MarginPreset.allCases) { margin in
                            Text(margin.displayName).tag(margin)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
            }

            HStack(spacing: 16) {
                Toggle("Header", isOn: $options.showHeader)
                Toggle("Page Numbers", isOn: $options.showPageNumbers)

                if isImage {
                    Toggle("Subtle Border", isOn: $options.imageBorder)
                } else if !contentKind.isVisualMedia {
                    Toggle("Ink Saver", isOn: $options.normalizeDarkColors)
                        .help("Automatically converts light/dark-mode text to readable dark ink")
                    if isCodeOrJSON {
                        Toggle("Line Numbers", isOn: $options.showCodeLineNumbers)
                    }
                }
            }
            .toggleStyle(.checkbox)
            .font(.callout)
        }
        .padding(12)
        .frame(minWidth: 380)
        .onChange(of: options) { _, newValue in
            onChange(newValue)
        }
    }
}
