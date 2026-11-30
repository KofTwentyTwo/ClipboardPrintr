import Foundation

public enum URLCommand: Equatable, Sendable {
    case printClipboard(direct: Bool, overrides: URLFormattingOverrides)
    case printText(text: String, title: String?, direct: Bool, overrides: URLFormattingOverrides)
    case openSettings
}

public struct URLFormattingOverrides: Equatable, Sendable {
    public var textStyle: TextFormattingStyle?
    public var fontSize: FontSizePreset?
    public var margins: MarginPreset?
    public var imageScaling: ImageScalingMode?
    public var orientation: PageOrientationPreference?
    public var showHeader: Bool?
    public var showPageNumbers: Bool?
    public var showCodeLineNumbers: Bool?

    public init(
        textStyle: TextFormattingStyle? = nil,
        fontSize: FontSizePreset? = nil,
        margins: MarginPreset? = nil,
        imageScaling: ImageScalingMode? = nil,
        orientation: PageOrientationPreference? = nil,
        showHeader: Bool? = nil,
        showPageNumbers: Bool? = nil,
        showCodeLineNumbers: Bool? = nil
    ) {
        self.textStyle = textStyle
        self.fontSize = fontSize
        self.margins = margins
        self.imageScaling = imageScaling
        self.orientation = orientation
        self.showHeader = showHeader
        self.showPageNumbers = showPageNumbers
        self.showCodeLineNumbers = showCodeLineNumbers
    }

    public func applying(to base: PrintFormattingOptions) -> PrintFormattingOptions {
        var copy = base
        if let textStyle { copy.textStyle = textStyle }
        if let fontSize { copy.fontSize = fontSize }
        if let margins { copy.margins = margins }
        if let imageScaling { copy.imageScaling = imageScaling }
        if let orientation { copy.orientation = orientation }
        if let showHeader { copy.showHeader = showHeader }
        if let showPageNumbers { copy.showPageNumbers = showPageNumbers }
        if let showCodeLineNumbers { copy.showCodeLineNumbers = showCodeLineNumbers }
        return copy
    }
}

public struct URLCommandHandler {
    public static func parse(url: URL) -> URLCommand? {
        guard url.scheme?.lowercased() == "clipboardprintr" else { return nil }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }

        let action = (components.host ?? components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))).lowercased()
        let query = Dictionary(
            (components.queryItems ?? []).compactMap { item -> (String, String)? in
                guard let value = item.value else { return nil }
                return (item.name.lowercased(), value)
            },
            uniquingKeysWith: { _, latest in latest }
        )

        switch action {
        case "", "print":
            let direct = parseBool(query["direct"]) ?? false
            let overrides = parseOverrides(from: query)
            if let text = query["text"], !text.isEmpty {
                return .printText(text: text, title: query["title"], direct: direct, overrides: overrides)
            }
            return .printClipboard(direct: direct, overrides: overrides)

        case "settings", "preferences":
            return .openSettings

        default:
            return nil
        }
    }

    private static func parseOverrides(from query: [String: String]) -> URLFormattingOverrides {
        URLFormattingOverrides(
            textStyle: query["style"].flatMap { TextFormattingStyle(rawValue: $0.lowercased()) },
            fontSize: query["fontsize"].flatMap { FontSizePreset(rawValue: $0) },
            margins: query["margins"].flatMap { MarginPreset(rawValue: $0.lowercased()) },
            imageScaling: query["imagescaling"].flatMap { ImageScalingMode(rawValue: $0) },
            orientation: query["orientation"].flatMap { PageOrientationPreference(rawValue: $0.lowercased()) },
            showHeader: parseBool(query["header"]),
            showPageNumbers: parseBool(query["pagenumbers"]),
            showCodeLineNumbers: parseBool(query["linenumbers"])
        )
    }

    private static func parseBool(_ value: String?) -> Bool? {
        guard let lower = value?.lowercased() else { return nil }
        switch lower {
        case "1", "true", "yes", "on": return true
        case "0", "false", "no", "off": return false
        default: return nil
        }
    }
}
