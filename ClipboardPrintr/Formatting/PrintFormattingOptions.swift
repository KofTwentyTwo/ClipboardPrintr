import AppKit
import Foundation

public enum TextFormattingStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case auto
    case document
    case editorial
    case code
    case compact

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "Auto (Smart)"
        case .document: return "Clean Sans"
        case .editorial: return "Editorial Serif"
        case .code: return "Monospace / Code"
        case .compact: return "Compact"
        }
    }

    public var shortDescription: String {
        switch self {
        case .auto: return "Detects Markdown, JSON, code, tables, and prose automatically"
        case .document: return "Modern system sans-serif layout"
        case .editorial: return "Classic serif typography for reading"
        case .code: return "Monospace font with syntax highlighting"
        case .compact: return "Tighter spacing to fit more per page"
        }
    }
}

public enum MarginPreset: String, CaseIterable, Codable, Identifiable, Sendable {
    case narrow
    case standard
    case wide

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .narrow: return "Narrow (0.5\")"
        case .standard: return "Standard (0.75\")"
        case .wide: return "Wide (1.0\")"
        }
    }

    /// Margin in typographic points (72 pt = 1 inch)
    public var points: CGFloat {
        switch self {
        case .narrow: return 36
        case .standard: return 54
        case .wide: return 72
        }
    }
}

public enum ImageScalingMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case fit
    case fill
    case actualSize

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .fit: return "Fit to Page"
        case .fill: return "Fill Page"
        case .actualSize: return "Actual Size"
        }
    }
}

public enum PageOrientationPreference: String, CaseIterable, Codable, Identifiable, Sendable {
    case auto
    case portrait
    case landscape

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "Auto"
        case .portrait: return "Portrait"
        case .landscape: return "Landscape"
        }
    }
}

public enum FontSizePreset: String, CaseIterable, Codable, Identifiable, Sendable {
    case small
    case medium
    case large
    case extraLarge

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .small: return "Small (10 pt)"
        case .medium: return "Medium (11.5 pt)"
        case .large: return "Large (13.5 pt)"
        case .extraLarge: return "Extra Large (16 pt)"
        }
    }

    public var bodyPointSize: CGFloat {
        switch self {
        case .small: return 10.0
        case .medium: return 11.5
        case .large: return 13.5
        case .extraLarge: return 16.0
        }
    }

    public var codePointSize: CGFloat {
        switch self {
        case .small: return 8.5
        case .medium: return 9.5
        case .large: return 11.0
        case .extraLarge: return 13.0
        }
    }
}

public struct PrintFormattingOptions: Codable, Equatable, Sendable {
    public var textStyle: TextFormattingStyle = .auto
    public var fontSize: FontSizePreset = .medium
    public var margins: MarginPreset = .standard
    public var imageScaling: ImageScalingMode = .fit
    public var orientation: PageOrientationPreference = .auto
    public var showHeader: Bool = true
    public var showPageNumbers: Bool = true
    public var renderMarkdown: Bool = true
    public var prettyPrintJSON: Bool = true
    public var normalizeDarkColors: Bool = true
    public var showCodeLineNumbers: Bool = false
    public var imageBorder: Bool = false

    public init(
        textStyle: TextFormattingStyle = .auto,
        fontSize: FontSizePreset = .medium,
        margins: MarginPreset = .standard,
        imageScaling: ImageScalingMode = .fit,
        orientation: PageOrientationPreference = .auto,
        showHeader: Bool = true,
        showPageNumbers: Bool = true,
        renderMarkdown: Bool = true,
        prettyPrintJSON: Bool = true,
        normalizeDarkColors: Bool = true,
        showCodeLineNumbers: Bool = false,
        imageBorder: Bool = false
    ) {
        self.textStyle = textStyle
        self.fontSize = fontSize
        self.margins = margins
        self.imageScaling = imageScaling
        self.orientation = orientation
        self.showHeader = showHeader
        self.showPageNumbers = showPageNumbers
        self.renderMarkdown = renderMarkdown
        self.prettyPrintJSON = prettyPrintJSON
        self.normalizeDarkColors = normalizeDarkColors
        self.showCodeLineNumbers = showCodeLineNumbers
        self.imageBorder = imageBorder
    }

    public static let `default` = PrintFormattingOptions()
}
