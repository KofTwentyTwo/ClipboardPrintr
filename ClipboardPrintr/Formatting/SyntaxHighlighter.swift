import AppKit
import Foundation

public struct SyntaxHighlighter {
    private struct Theme {
        let plain = NSColor(calibratedRed: 0.13, green: 0.14, blue: 0.17, alpha: 1.0)
        let keyword = NSColor(calibratedRed: 0.56, green: 0.12, blue: 0.52, alpha: 1.0)
        let string = NSColor(calibratedRed: 0.72, green: 0.13, blue: 0.12, alpha: 1.0)
        let number = NSColor(calibratedRed: 0.08, green: 0.30, blue: 0.68, alpha: 1.0)
        let comment = NSColor(calibratedRed: 0.36, green: 0.44, blue: 0.38, alpha: 1.0)
        let typeName = NSColor(calibratedRed: 0.07, green: 0.42, blue: 0.47, alpha: 1.0)
        let jsonKey = NSColor(calibratedRed: 0.11, green: 0.28, blue: 0.56, alpha: 1.0)
    }

    private static let theme = Theme()

    private static let commonKeywords: Set<String> = [
        "func", "let", "var", "struct", "class", "enum", "protocol", "extension",
        "import", "return", "if", "else", "guard", "switch", "case", "default",
        "for", "while", "repeat", "break", "continue", "in", "where", "try",
        "catch", "throw", "throws", "async", "await", "actor", "public", "private",
        "internal", "fileprivate", "open", "static", "final", "override", "init",
        "self", "Self", "super", "nil", "true", "false", "null", "None", "True", "False",
        "def", "from", "as", "with", "yield", "lambda", "pass", "raise", "except",
        "finally", "and", "or", "not", "is", "elif",
        "const", "function", "export", "interface", "type", "new", "this", "typeof",
        "undefined", "void", "fn", "pub", "mut", "impl", "match", "use", "mod",
        "package", "go", "defer", "chan", "select", "range", "map",
        "SELECT", "FROM", "WHERE", "JOIN", "LEFT", "RIGHT", "INNER", "OUTER",
        "ON", "GROUP", "BY", "ORDER", "LIMIT", "INSERT", "INTO", "VALUES",
        "UPDATE", "SET", "DELETE", "CREATE", "TABLE", "ALTER", "DROP", "AS",
        "AND", "OR", "NOT", "IN", "IS", "NULL", "DISTINCT", "HAVING",
        "select", "from", "where", "join", "group", "order", "limit", "insert",
        "into", "values", "update", "set", "delete", "create", "table"
    ]

    public static func highlight(
        code: String,
        language: String?,
        font: NSFont,
        paragraphStyle: NSParagraphStyle
    ) -> NSAttributedString {
        let attributed = NSMutableAttributedString(
            string: code,
            attributes: [
                .font: font,
                .foregroundColor: theme.plain,
                .paragraphStyle: paragraphStyle
            ]
        )

        let nsCode = code as NSString
        let fullRange = NSRange(location: 0, length: nsCode.length)
        guard fullRange.length > 0 else { return attributed }

        let isJSON = language?.caseInsensitiveCompare("JSON") == .orderedSame
        let isPythonOrShell = ["Python", "Shell", "YAML", "Ruby"].contains(language ?? "")
        let isSQL = language?.caseInsensitiveCompare("SQL") == .orderedSame

        // 1. Types (PascalCase identifiers) — skipped for JSON
        if !isJSON {
            applyRegex(#"\b[A-Z][A-Za-z0-9_]{1,}\b"#, in: code, attributed: attributed, color: theme.typeName)
        }

        // 2. Keywords
        let boldFont = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
        if let regex = try? NSRegularExpression(pattern: #"\b[A-Za-z_][A-Za-z0-9_]*\b"#) {
            for match in regex.matches(in: code, range: fullRange) {
                let word = nsCode.substring(with: match.range)
                if commonKeywords.contains(word) {
                    attributed.addAttribute(.foregroundColor, value: theme.keyword, range: match.range)
                    attributed.addAttribute(.font, value: boldFont, range: match.range)
                }
            }
        }

        // 3. Numbers
        applyRegex(#"\b\d+(?:\.\d+)?\b"#, in: code, attributed: attributed, color: theme.number)

        // 4. Strings (double and single quoted)
        applyRegex(#""(?:\\.|[^"\\\n])*""#, in: code, attributed: attributed, color: theme.string)
        if !isJSON {
            applyRegex(#"'(?:\\.|[^'\\\n])*'"#, in: code, attributed: attributed, color: theme.string)
        }

        // 5. JSON keys ("key":)
        if isJSON {
            if let regex = try? NSRegularExpression(pattern: #"("(?:\\.|[^"\\\n])*")\s*:"#) {
                for match in regex.matches(in: code, range: fullRange) where match.numberOfRanges > 1 {
                    let keyRange = match.range(at: 1)
                    attributed.addAttribute(.foregroundColor, value: theme.jsonKey, range: keyRange)
                    attributed.addAttribute(.font, value: boldFont, range: keyRange)
                }
            }
        }

        // 6. Comments (applied last so comments override keywords/strings inside them)
        let italicFont = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
        if !isJSON {
            applyCommentRegex(#"//[^\n]*"#, in: code, attributed: attributed, italicFont: italicFont)
            applyCommentRegex(#"/\*[\s\S]*?\*/"#, in: code, attributed: attributed, italicFont: italicFont)
            if isPythonOrShell {
                applyCommentRegex(#"#[^\n]*"#, in: code, attributed: attributed, italicFont: italicFont)
            }
            if isSQL {
                applyCommentRegex(#"--[^\n]*"#, in: code, attributed: attributed, italicFont: italicFont)
            }
        }

        return attributed
    }

    private static func applyRegex(
        _ pattern: String,
        in text: String,
        attributed: NSMutableAttributedString,
        color: NSColor
    ) {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return }
        let range = NSRange(location: 0, length: (text as NSString).length)
        for match in regex.matches(in: text, range: range) {
            attributed.addAttribute(.foregroundColor, value: color, range: match.range)
        }
    }

    private static func applyCommentRegex(
        _ pattern: String,
        in text: String,
        attributed: NSMutableAttributedString,
        italicFont: NSFont
    ) {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return }
        let range = NSRange(location: 0, length: (text as NSString).length)
        for match in regex.matches(in: text, range: range) {
            attributed.addAttribute(.foregroundColor, value: theme.comment, range: match.range)
            attributed.addAttribute(.font, value: italicFont, range: match.range)
        }
    }
}
