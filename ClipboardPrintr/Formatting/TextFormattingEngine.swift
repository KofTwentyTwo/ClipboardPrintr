import AppKit
import Foundation

@MainActor
public struct TextFormattingEngine {
    public static func format(
        content: ClipboardContent,
        options: PrintFormattingOptions
    ) -> NSAttributedString {
        switch content.payload {
        case .empty:
            return NSAttributedString(string: "")

        case .text(let string, let detectedKind, _):
            return formatText(string, detectedKind: detectedKind, options: options)

        case .attributedText(let attributed, let isHTML, let rawHTML, let fallbackPlainText):
            if options.textStyle == .code, let plain = fallbackPlainText ?? (attributed.string.isEmpty ? nil : attributed.string) {
                return formatCode(plain, language: nil, options: options)
            }
            if isHTML, let rawHTML, let styled = renderStyledHTML(rawHTML, options: options) {
                return options.normalizeDarkColors ? normalizeColorsForPrint(styled) : styled
            }
            let normalized = options.normalizeDarkColors ? normalizeColorsForPrint(attributed) : attributed
            return applyScaleAdjustmentsIfNeeded(normalized, options: options)

        case .url(let url, let title):
            return formatURL(url, title: title, options: options)

        case .fileSummary(let urls):
            return formatFileSummary(urls, options: options)

        case .images, .pdf, .sandboxedFiles:
            return NSAttributedString(string: "")
        }
    }

    public static func formatText(
        _ rawText: String,
        detectedKind: ClipboardContentKind,
        options: PrintFormattingOptions
    ) -> NSAttributedString {
        let text = rawText.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        switch options.textStyle {
        case .code:
            let lang: String?
            let effectiveText: String
            switch detectedKind {
            case .json:
                lang = "JSON"
                effectiveText = options.prettyPrintJSON ? prettyPrintJSONIfPossible(text) : text
            case .code(let detected):
                lang = detected
                effectiveText = text
            default:
                lang = nil
                effectiveText = text
            }
            return formatCode(effectiveText, language: lang, options: options)

        case .document, .editorial, .compact:
            if options.renderMarkdown && detectedKind == .markdown {
                return formatMarkdown(text, options: options)
            }
            return formatProse(text, options: options)

        case .auto:
            switch detectedKind {
            case .json:
                let formatted = options.prettyPrintJSON ? prettyPrintJSONIfPossible(text) : text
                return formatCode(formatted, language: "JSON", options: options)
            case .code(let lang):
                return formatCode(text, language: lang, options: options)
            case .markdown where options.renderMarkdown:
                return formatMarkdown(text, options: options)
            case .tabular:
                return formatTabular(text, options: options)
            case .url:
                if let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    return formatURL(url, title: nil, options: options)
                }
                return formatProse(text, options: options)
            default:
                return formatProse(text, options: options)
            }
        }
    }

    // MARK: - Typography Helpers

    private static func bodyFont(for options: PrintFormattingOptions) -> NSFont {
        let size = options.textStyle == .compact
            ? max(9.0, options.fontSize.bodyPointSize - 1.5)
            : options.fontSize.bodyPointSize

        switch options.textStyle {
        case .editorial:
            return NSFont(name: "Georgia", size: size)
                ?? NSFont(name: "NewYork-Regular", size: size)
                ?? NSFont.systemFont(ofSize: size)
        case .code:
            return monospaceFont(size: options.fontSize.codePointSize)
        case .auto, .document, .compact:
            return NSFont.systemFont(ofSize: size, weight: .regular)
        }
    }

    private static func headingFont(level: Int, options: PrintFormattingOptions) -> NSFont {
        let base = options.fontSize.bodyPointSize
        let scale: CGFloat
        switch level {
        case 1: scale = 1.75
        case 2: scale = 1.42
        case 3: scale = 1.22
        case 4: scale = 1.10
        default: scale = 1.02
        }
        let size = base * scale
        if options.textStyle == .editorial, let georgia = NSFont(name: "Georgia-Bold", size: size) {
            return georgia
        }
        return NSFont.systemFont(ofSize: size, weight: level <= 2 ? .bold : .semibold)
    }

    private static func monospaceFont(size: CGFloat) -> NSFont {
        NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
    }

    private static func bodyParagraphStyle(options: PrintFormattingOptions, spacingAfter: CGFloat? = nil) -> NSMutableParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineHeightMultiple = options.textStyle == .compact ? 1.18 : 1.38
        style.paragraphSpacing = spacingAfter ?? (options.textStyle == .compact ? 4 : 8)
        style.lineBreakMode = .byWordWrapping
        return style
    }

    private static var inkPrimary: NSColor {
        NSColor(calibratedWhite: 0.10, alpha: 1.0)
    }

    private static var inkSecondary: NSColor {
        NSColor(calibratedWhite: 0.38, alpha: 1.0)
    }

    private static var codeBackground: NSColor {
        NSColor(calibratedRed: 0.955, green: 0.96, blue: 0.97, alpha: 1.0)
    }

    // MARK: - Prose

    private static func formatProse(_ text: String, options: PrintFormattingOptions) -> NSAttributedString {
        let font = bodyFont(for: options)
        let style = bodyParagraphStyle(options: options)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: inkPrimary,
            .paragraphStyle: style
        ]
        return NSAttributedString(string: text, attributes: attrs)
    }

    // MARK: - Code & JSON

    public static func prettyPrintJSONIfPossible(_ text: String) -> String {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let prettyData = try? JSONSerialization.data(
                withJSONObject: object,
                options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
              ),
              let prettyString = String(data: prettyData, encoding: .utf8) else {
            return text
        }
        return prettyString
    }

    private static func formatCode(
        _ code: String,
        language: String?,
        options: PrintFormattingOptions
    ) -> NSAttributedString {
        let fontSize = options.textStyle == .compact
            ? max(8.0, options.fontSize.codePointSize - 1.0)
            : options.fontSize.codePointSize
        let font = monospaceFont(size: fontSize)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineHeightMultiple = options.textStyle == .compact ? 1.16 : 1.30
        paragraphStyle.lineBreakMode = .byCharWrapping

        let highlighted = SyntaxHighlighter.highlight(
            code: code,
            language: language,
            font: font,
            paragraphStyle: paragraphStyle
        )

        guard options.showCodeLineNumbers else {
            return highlighted
        }

        let lines = code.components(separatedBy: "\n")
        let width = max(2, String(lines.count).count)
        let result = NSMutableAttributedString()
        let lineNumAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(calibratedWhite: 0.58, alpha: 1.0),
            .paragraphStyle: paragraphStyle
        ]

        var cursor = 0
        let nsCode = code as NSString
        for (index, line) in lines.enumerated() {
            let prefix = String(format: "%\(width)d  ", index + 1)
            result.append(NSAttributedString(string: prefix, attributes: lineNumAttrs))
            let lineLen = (line as NSString).length
            if cursor + lineLen <= nsCode.length {
                result.append(highlighted.attributedSubstring(from: NSRange(location: cursor, length: lineLen)))
            }
            if index < lines.count - 1 {
                result.append(NSAttributedString(string: "\n", attributes: lineNumAttrs))
            }
            cursor += lineLen + 1
        }
        return result
    }

    // MARK: - Markdown

    private static func formatMarkdown(_ text: String, options: PrintFormattingOptions) -> NSAttributedString {
        let output = NSMutableAttributedString()
        let lines = text.components(separatedBy: "\n")
        var index = 0
        let body = bodyFont(for: options)

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Blank line
            if trimmed.isEmpty {
                index += 1
                continue
            }

            // Fenced code block ```
            if trimmed.hasPrefix("```") {
                let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                index += 1
                var codeLines: [String] = []
                while index < lines.count && !lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(lines[index])
                    index += 1
                }
                if index < lines.count { index += 1 } // skip closing ```

                let block = codeLines.joined(separator: "\n")
                let codeFont = monospaceFont(size: max(8.5, options.fontSize.codePointSize))
                let codePara = NSMutableParagraphStyle()
                codePara.lineHeightMultiple = 1.25
                codePara.headIndent = 10
                codePara.firstLineHeadIndent = 10
                codePara.tailIndent = -10
                codePara.paragraphSpacing = 0
                codePara.paragraphSpacingBefore = 0
                codePara.lineBreakMode = .byCharWrapping

                let highlighted = NSMutableAttributedString(
                    attributedString: SyntaxHighlighter.highlight(
                        code: block,
                        language: lang.isEmpty ? nil : lang,
                        font: codeFont,
                        paragraphStyle: codePara
                    )
                )
                highlighted.addAttribute(.backgroundColor, value: codeBackground, range: NSRange(location: 0, length: highlighted.length))
                output.append(highlighted)
                output.append(NSAttributedString(string: "\n", attributes: [.font: body, .paragraphStyle: bodyParagraphStyle(options: options, spacingAfter: 8)]))
                continue
            }

            // Horizontal rule
            if trimmed.range(of: #"^(-{3,}|\*{3,}|_{3,})$"#, options: .regularExpression) != nil {
                let ruleStyle = NSMutableParagraphStyle()
                ruleStyle.paragraphSpacingBefore = 6
                ruleStyle.paragraphSpacing = 10
                let rule = NSAttributedString(
                    string: String(repeating: "─", count: 48) + "\n",
                    attributes: [
                        .font: NSFont.systemFont(ofSize: 9),
                        .foregroundColor: NSColor(calibratedWhite: 0.78, alpha: 1.0),
                        .paragraphStyle: ruleStyle
                    ]
                )
                output.append(rule)
                index += 1
                continue
            }

            // Markdown Heading
            if let match = trimmed.range(of: #"^(#{1,6})\s+"#, options: .regularExpression) {
                let hashes = trimmed[match].trimmingCharacters(in: .whitespaces)
                let level = hashes.count
                let headingText = String(trimmed[match.upperBound...])
                let hFont = headingFont(level: level, options: options)
                let hPara = NSMutableParagraphStyle()
                hPara.paragraphSpacingBefore = output.length == 0 ? 0 : (level <= 2 ? 14 : 10)
                hPara.paragraphSpacing = level <= 2 ? 6 : 4
                hPara.lineHeightMultiple = 1.18

                let formattedHeading = parseInlineMarkdown(
                    headingText,
                    baseFont: hFont,
                    baseColor: inkPrimary,
                    paragraphStyle: hPara
                )
                output.append(formattedHeading)
                output.append(NSAttributedString(string: "\n", attributes: [.font: hFont, .paragraphStyle: hPara]))
                index += 1
                continue
            }

            // Markdown pipe table
            if trimmed.contains("|"),
               index + 1 < lines.count,
               lines[index + 1].trimmingCharacters(in: .whitespaces).range(of: #"^\|?[\s:-]+\|[\s|:-]+$"#, options: .regularExpression) != nil {
                var tableRows: [[String]] = []
                tableRows.append(parseMarkdownTableRow(trimmed))
                index += 2 // skip header + separator
                while index < lines.count {
                    let rowLine = lines[index].trimmingCharacters(in: .whitespaces)
                    guard rowLine.contains("|"), !rowLine.isEmpty else { break }
                    tableRows.append(parseMarkdownTableRow(rowLine))
                    index += 1
                }
                output.append(buildAttributedTable(rows: tableRows, options: options))
                continue
            }

            // Blockquote
            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                while index < lines.count && lines[index].trimmingCharacters(in: .whitespaces).hasPrefix(">") {
                    let stripped = lines[index].trimmingCharacters(in: .whitespaces).dropFirst().trimmingCharacters(in: .whitespaces)
                    quoteLines.append(stripped)
                    index += 1
                }
                let qPara = bodyParagraphStyle(options: options, spacingAfter: 8)
                qPara.firstLineHeadIndent = 14
                qPara.headIndent = 14
                let italicBody = NSFontManager.shared.convert(body, toHaveTrait: .italicFontMask)
                let quoteText = "│ " + quoteLines.joined(separator: "\n│ ")
                output.append(parseInlineMarkdown(quoteText, baseFont: italicBody, baseColor: inkSecondary, paragraphStyle: qPara))
                output.append(NSAttributedString(string: "\n", attributes: [.font: italicBody, .paragraphStyle: qPara]))
                continue
            }

            // Unordered list item
            if let match = trimmed.range(of: #"^[-*+]\s+"#, options: .regularExpression) {
                let itemText = String(trimmed[match.upperBound...])
                let indentLevel = leadingSpaces(in: line) / 2
                let listPara = bodyParagraphStyle(options: options, spacingAfter: 3)
                let baseIndent = CGFloat(indentLevel) * 16 + 14
                listPara.firstLineHeadIndent = baseIndent - 12
                listPara.headIndent = baseIndent

                let bullet = indentLevel == 0 ? "•  " : "◦  "
                output.append(NSAttributedString(string: bullet, attributes: [
                    .font: body,
                    .foregroundColor: inkSecondary,
                    .paragraphStyle: listPara
                ]))
                output.append(parseInlineMarkdown(itemText, baseFont: body, baseColor: inkPrimary, paragraphStyle: listPara))
                output.append(NSAttributedString(string: "\n", attributes: [.font: body, .paragraphStyle: listPara]))
                index += 1
                continue
            }

            // Ordered list item
            if let match = trimmed.range(of: #"^(\d+\.)\s+"#, options: .regularExpression) {
                let numberPrefix = String(trimmed[match])
                let itemText = String(trimmed[match.upperBound...])
                let indentLevel = leadingSpaces(in: line) / 2
                let listPara = bodyParagraphStyle(options: options, spacingAfter: 3)
                let baseIndent = CGFloat(indentLevel) * 16 + 20
                listPara.firstLineHeadIndent = baseIndent - 18
                listPara.headIndent = baseIndent

                output.append(NSAttributedString(string: numberPrefix, attributes: [
                    .font: NSFontManager.shared.convert(body, toHaveTrait: .boldFontMask),
                    .foregroundColor: inkSecondary,
                    .paragraphStyle: listPara
                ]))
                output.append(parseInlineMarkdown(itemText, baseFont: body, baseColor: inkPrimary, paragraphStyle: listPara))
                output.append(NSAttributedString(string: "\n", attributes: [.font: body, .paragraphStyle: listPara]))
                index += 1
                continue
            }

            // Regular paragraph (merge consecutive plain lines)
            var paraLines: [String] = [trimmed]
            index += 1
            while index < lines.count {
                let nextTrimmed = lines[index].trimmingCharacters(in: .whitespaces)
                if nextTrimmed.isEmpty ||
                    nextTrimmed.hasPrefix("#") ||
                    nextTrimmed.hasPrefix("```") ||
                    nextTrimmed.hasPrefix(">") ||
                    nextTrimmed.range(of: #"^([-*+]|\d+\.)\s+"#, options: .regularExpression) != nil {
                    break
                }
                paraLines.append(nextTrimmed)
                index += 1
            }

            let paraStyle = bodyParagraphStyle(options: options)
            let joined = paraLines.joined(separator: " ")
            output.append(parseInlineMarkdown(joined, baseFont: body, baseColor: inkPrimary, paragraphStyle: paraStyle))
            output.append(NSAttributedString(string: "\n", attributes: [.font: body, .paragraphStyle: paraStyle]))
        }

        // Remove trailing extra newline if present
        if output.string.hasSuffix("\n") {
            output.deleteCharacters(in: NSRange(location: output.length - 1, length: 1))
        }
        return output
    }

    private static func parseInlineMarkdown(
        _ text: String,
        baseFont: NSFont,
        baseColor: NSColor,
        paragraphStyle: NSParagraphStyle
    ) -> NSAttributedString {
        let baseAttrs: [NSAttributedString.Key: Any] = [
            .font: baseFont,
            .foregroundColor: baseColor,
            .paragraphStyle: paragraphStyle
        ]
        let result = NSMutableAttributedString()
        let chars = Array(text)
        var i = 0

        let boldFont = NSFontManager.shared.convert(baseFont, toHaveTrait: .boldFontMask)
        let italicFont = NSFontManager.shared.convert(baseFont, toHaveTrait: .italicFontMask)
        let inlineCodeFont = monospaceFont(size: max(8.5, baseFont.pointSize * 0.90))

        while i < chars.count {
            // Inline code `...`
            if chars[i] == "`", let end = findClosing("`", in: chars, from: i + 1) {
                let snippet = String(chars[(i + 1)..<end])
                var codeAttrs = baseAttrs
                codeAttrs[.font] = inlineCodeFont
                codeAttrs[.backgroundColor] = codeBackground
                result.append(NSAttributedString(string: " \(snippet) ", attributes: codeAttrs))
                i = end + 1
                continue
            }

            // Bold **...**
            if i + 1 < chars.count && chars[i] == "*" && chars[i + 1] == "*",
               let end = findClosingDouble("*", in: chars, from: i + 2) {
                let inner = String(chars[(i + 2)..<end])
                var attrs = baseAttrs
                attrs[.font] = boldFont
                result.append(NSAttributedString(string: inner, attributes: attrs))
                i = end + 2
                continue
            }

            // Italic *...*
            if chars[i] == "*",
               let end = findClosing("*", in: chars, from: i + 1),
               end > i + 1 {
                let inner = String(chars[(i + 1)..<end])
                var attrs = baseAttrs
                attrs[.font] = italicFont
                result.append(NSAttributedString(string: inner, attributes: attrs))
                i = end + 1
                continue
            }

            // Link [label](url)
            if chars[i] == "[",
               let closeBracket = findClosing("]", in: chars, from: i + 1),
               closeBracket + 1 < chars.count && chars[closeBracket + 1] == "(",
               let closeParen = findClosing(")", in: chars, from: closeBracket + 2) {
                let label = String(chars[(i + 1)..<closeBracket])
                let urlStr = String(chars[(closeBracket + 2)..<closeParen])
                var linkAttrs = baseAttrs
                linkAttrs[.foregroundColor] = NSColor(calibratedRed: 0.08, green: 0.34, blue: 0.68, alpha: 1.0)
                linkAttrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
                if let url = URL(string: urlStr) {
                    linkAttrs[.link] = url
                }
                result.append(NSAttributedString(string: label, attributes: linkAttrs))
                i = closeParen + 1
                continue
            }

            // Plain character run
            let start = i
            i += 1
            while i < chars.count && chars[i] != "`" && chars[i] != "*" && chars[i] != "[" {
                i += 1
            }
            result.append(NSAttributedString(string: String(chars[start..<i]), attributes: baseAttrs))
        }

        return result
    }

    private static func findClosing(_ target: Character, in chars: [Character], from start: Int) -> Int? {
        guard start < chars.count else { return nil }
        for idx in start..<chars.count {
            if chars[idx] == target { return idx }
        }
        return nil
    }

    private static func findClosingDouble(_ target: Character, in chars: [Character], from start: Int) -> Int? {
        guard start + 1 < chars.count else { return nil }
        for idx in start..<(chars.count - 1) {
            if chars[idx] == target && chars[idx + 1] == target { return idx }
        }
        return nil
    }

    private static func leadingSpaces(in line: String) -> Int {
        var count = 0
        for ch in line {
            if ch == " " { count += 1 }
            else if ch == "\t" { count += 2 }
            else { break }
        }
        return count
    }

    private static func parseMarkdownTableRow(_ line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }
        return trimmed.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    // MARK: - Tabular Data (TSV / CSV / Markdown Tables)

    private static func formatTabular(_ text: String, options: PrintFormattingOptions) -> NSAttributedString {
        let lines = text.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let delimiter: Character = lines.first?.contains("\t") == true ? "\t" : ","
        let rows = lines.map { line in
            line.split(separator: delimiter, omittingEmptySubsequences: false)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
        }
        return buildAttributedTable(rows: rows, options: options)
    }

    private static func buildAttributedTable(rows: [[String]], options: PrintFormattingOptions) -> NSAttributedString {
        guard !rows.isEmpty else { return NSAttributedString(string: "") }
        let columnCount = rows.map(\.count).max() ?? 1
        let table = NSTextTable()
        table.numberOfColumns = max(1, columnCount)
        table.collapsesBorders = true
        table.hidesEmptyCells = false
        table.setContentWidth(100, type: .percentageValueType)

        let baseFont = bodyFont(for: options)
        let cellFont = NSFont.systemFont(ofSize: max(9.0, baseFont.pointSize - 0.5), weight: .regular)
        let headerFont = NSFont.systemFont(ofSize: max(9.0, baseFont.pointSize - 0.5), weight: .semibold)
        let borderColor = NSColor(calibratedWhite: 0.78, alpha: 1.0)
        let headerBg = NSColor(calibratedWhite: 0.94, alpha: 1.0)
        let stripeBg = NSColor(calibratedWhite: 0.985, alpha: 1.0)

        let result = NSMutableAttributedString()

        for (rowIndex, row) in rows.enumerated() {
            for colIndex in 0..<columnCount {
                let cellText = colIndex < row.count ? row[colIndex] : ""
                let block = NSTextTableBlock(
                    table: table,
                    startingRow: rowIndex,
                    rowSpan: 1,
                    startingColumn: colIndex,
                    columnSpan: 1
                )
                block.setBorderColor(borderColor)
                block.setWidth(0.5, type: .absoluteValueType, for: .border)
                block.setWidth(6, type: .absoluteValueType, for: .padding, edge: .minX)
                block.setWidth(6, type: .absoluteValueType, for: .padding, edge: .maxX)
                block.setWidth(4, type: .absoluteValueType, for: .padding, edge: .minY)
                block.setWidth(4, type: .absoluteValueType, for: .padding, edge: .maxY)

                if rowIndex == 0 {
                    block.backgroundColor = headerBg
                } else if rowIndex % 2 == 0 {
                    block.backgroundColor = stripeBg
                }

                let para = NSMutableParagraphStyle()
                para.textBlocks = [block]
                para.lineHeightMultiple = 1.2

                let attrs: [NSAttributedString.Key: Any] = [
                    .font: rowIndex == 0 ? headerFont : cellFont,
                    .foregroundColor: inkPrimary,
                    .paragraphStyle: para
                ]
                result.append(NSAttributedString(string: "\(cellText)\n", attributes: attrs))
            }
        }

        return result
    }

    // MARK: - URL Card

    private static func formatURL(_ url: URL, title: String?, options: PrintFormattingOptions) -> NSAttributedString {
        let output = NSMutableAttributedString()
        let host = url.host ?? url.absoluteString
        let heading = title ?? host

        let titlePara = NSMutableParagraphStyle()
        titlePara.paragraphSpacing = 6
        output.append(NSAttributedString(string: "\(heading)\n", attributes: [
            .font: headingFont(level: 1, options: options),
            .foregroundColor: inkPrimary,
            .paragraphStyle: titlePara
        ]))

        let urlPara = NSMutableParagraphStyle()
        urlPara.paragraphSpacing = 12
        urlPara.lineBreakMode = .byCharWrapping
        output.append(NSAttributedString(string: "\(url.absoluteString)\n", attributes: [
            .font: monospaceFont(size: options.fontSize.codePointSize + 0.5),
            .foregroundColor: NSColor(calibratedRed: 0.08, green: 0.34, blue: 0.68, alpha: 1.0),
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .paragraphStyle: urlPara
        ]))

        return output
    }

    // MARK: - File Summary

    private static func formatFileSummary(_ urls: [URL], options: PrintFormattingOptions) -> NSAttributedString {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file

        var rows: [[String]] = [["Name", "Type", "Size", "Location"]]
        for url in urls {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .localizedTypeDescriptionKey])
            let sizeStr = values?.fileSize.map { formatter.string(fromByteCount: Int64($0)) } ?? "—"
            let typeStr = values?.localizedTypeDescription ?? url.pathExtension.uppercased()
            rows.append([url.lastPathComponent, typeStr, sizeStr, url.deletingLastPathComponent().path])
        }
        return buildAttributedTable(rows: rows, options: options)
    }

    // MARK: - HTML Styling

    private static func renderStyledHTML(_ rawHTML: String, options: PrintFormattingOptions) -> NSAttributedString? {
        let basePt = options.fontSize.bodyPointSize
        let fontFamily: String
        switch options.textStyle {
        case .editorial:
            fontFamily = "Georgia, 'Times New Roman', serif"
        case .code:
            fontFamily = "'SF Mono', Menlo, monospace"
        default:
            fontFamily = "-apple-system, BlinkMacSystemFont, 'Helvetica Neue', sans-serif"
        }

        let lineHeight = options.textStyle == .compact ? "1.25" : "1.45"
        let printCSS = """
        <style>
          body {
            font-family: \(fontFamily);
            font-size: \(basePt)pt;
            line-height: \(lineHeight);
            color: #1A1A1A;
            background: transparent;
            margin: 0;
            padding: 0;
          }
          h1, h2, h3, h4 { color: #111111; margin-top: 1em; margin-bottom: 0.4em; }
          p { margin-top: 0; margin-bottom: 0.65em; }
          pre, code {
            font-family: 'SF Mono', Menlo, monospace;
            font-size: \(max(8.5, options.fontSize.codePointSize))pt;
            background-color: #F4F5F8;
          }
          table { border-collapse: collapse; width: 100%; margin: 8px 0; }
          th, td { border: 1px solid #CCCCCC; padding: 4px 6px; text-align: left; }
          th { background-color: #F0F0F0; }
          img { max-width: 100%; height: auto; }
          a { color: #1456AD; }
        </style>
        """

        let wrappedHTML: String
        if rawHTML.localizedCaseInsensitiveContains("<html") {
            if let headRange = rawHTML.range(of: "</head>", options: .caseInsensitive) {
                var copy = rawHTML
                copy.insert(contentsOf: printCSS, at: headRange.lowerBound)
                wrappedHTML = copy
            } else {
                wrappedHTML = printCSS + rawHTML
            }
        } else {
            wrappedHTML = """
            <!doctype html>
            <html><head><meta charset="utf-8">\(printCSS)</head><body>\(rawHTML)</body></html>
            """
        }

        guard let data = wrappedHTML.data(using: .utf8) else { return nil }
        return try? NSAttributedString(
            data: data,
            options: [
                .documentType: NSAttributedString.DocumentType.html,
                .characterEncoding: String.Encoding.utf8.rawValue
            ],
            documentAttributes: nil
        )
    }

    // MARK: - Dark-Mode Ink Normalization (Paper Ink Saver)

    /// Converts white/near-white text copied from dark-mode apps into readable dark ink
    /// and clears dark background fills so printed pages don't waste ink or print invisible text.
    public static func normalizeColorsForPrint(_ input: NSAttributedString) -> NSAttributedString {
        let mutable = NSMutableAttributedString(attributedString: input)
        let fullRange = NSRange(location: 0, length: mutable.length)
        guard fullRange.length > 0 else { return mutable }

        mutable.enumerateAttribute(.backgroundColor, in: fullRange) { value, range, _ in
            guard let bg = value as? NSColor,
                  let rgb = bg.usingColorSpace(.deviceRGB) else { return }
            if rgb.alphaComponent > 0.1 {
                let luminance = 0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.0722 * rgb.blueComponent
                // Remove dark backgrounds (e.g., dark-mode terminals / editors / web pages)
                if luminance < 0.45 {
                    mutable.removeAttribute(.backgroundColor, range: range)
                }
            }
        }

        mutable.enumerateAttribute(.foregroundColor, in: fullRange) { value, range, _ in
            guard let fg = value as? NSColor,
                  let rgb = fg.usingColorSpace(.deviceRGB) else {
                mutable.addAttribute(.foregroundColor, value: inkPrimary, range: range)
                return
            }
            let luminance = 0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.0722 * rgb.blueComponent
            // Too light to be readable on white paper -> darken to crisp charcoal
            if luminance > 0.72 || rgb.alphaComponent < 0.25 {
                mutable.addAttribute(.foregroundColor, value: inkPrimary, range: range)
            }
        }

        return mutable
    }

    private static func applyScaleAdjustmentsIfNeeded(
        _ input: NSAttributedString,
        options: PrintFormattingOptions
    ) -> NSAttributedString {
        let scale: CGFloat
        switch options.fontSize {
        case .small: scale = 0.88
        case .medium: scale = 1.0
        case .large: scale = 1.16
        case .extraLarge: scale = 1.35
        }
        guard abs(scale - 1.0) > 0.01 else { return input }

        let mutable = NSMutableAttributedString(attributedString: input)
        let fullRange = NSRange(location: 0, length: mutable.length)
        mutable.enumerateAttribute(.font, in: fullRange) { value, range, _ in
            guard let font = value as? NSFont else { return }
            let resized = NSFont(descriptor: font.fontDescriptor, size: max(7.0, font.pointSize * scale)) ?? font
            mutable.addAttribute(.font, value: resized, range: range)
        }
        return mutable
    }
}
