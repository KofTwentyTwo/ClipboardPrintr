import Foundation

public struct ContentClassifier {
    public static func classify(text: String, filename: String? = nil) -> ClipboardContentKind {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }

        // 1. Check filename extension hints first if copied from a file
        if let filename {
            let ext = (filename as NSString).pathExtension.lowercased()
            if let lang = languageFromExtension(ext) {
                return lang == "JSON" ? .json : .code(language: lang)
            }
            if ["md", "markdown", "mdown", "mkd"].contains(ext) {
                return .markdown
            }
            if ["csv", "tsv"].contains(ext) {
                return .tabular
            }
        }

        // 2. Single-line URL
        if !trimmed.contains("\n"),
           !trimmed.contains(" "),
           let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(),
           ["http", "https", "mailto", "ftp"].contains(scheme),
           url.host != nil || scheme == "mailto" {
            return .url
        }

        // 3. Valid JSON object or array
        if (trimmed.hasPrefix("{") && trimmed.hasSuffix("}")) ||
            (trimmed.hasPrefix("[") && trimmed.hasSuffix("]")) {
            if let data = trimmed.data(using: .utf8),
               (try? JSONSerialization.jsonObject(with: data)) != nil {
                return .json
            }
        }

        // 4. Tab-separated tabular data (e.g. copied from Numbers / Excel / Sheets)
        if looksLikeTabular(trimmed) {
            return .tabular
        }

        // 5. Source code detection
        if let codeLanguage = detectCodeLanguage(trimmed) {
            return .code(language: codeLanguage)
        }

        // 6. Markdown detection
        if looksLikeMarkdown(trimmed) {
            return .markdown
        }

        return .plainText
    }

    public static func languageFromExtension(_ ext: String) -> String? {
        switch ext.lowercased() {
        case "swift": return "Swift"
        case "py": return "Python"
        case "js", "mjs", "cjs": return "JavaScript"
        case "ts", "tsx": return "TypeScript"
        case "jsx": return "JavaScript"
        case "json": return "JSON"
        case "sh", "zsh", "bash": return "Shell"
        case "sql": return "SQL"
        case "rs": return "Rust"
        case "go": return "Go"
        case "rb": return "Ruby"
        case "java": return "Java"
        case "kt", "kts": return "Kotlin"
        case "c", "h": return "C"
        case "cpp", "cc", "cxx", "hpp": return "C++"
        case "m", "mm": return "Objective-C"
        case "cs": return "C#"
        case "php": return "PHP"
        case "yaml", "yml": return "YAML"
        case "toml": return "TOML"
        case "xml", "plist": return "XML"
        case "css", "scss": return "CSS"
        case "html", "htm": return "HTML"
        default: return nil
        }
    }

    private static func looksLikeTabular(_ text: String) -> Bool {
        let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard lines.count >= 2 else { return false }
        let tabCounts = lines.prefix(10).map { line in line.filter { $0 == "\t" }.count }
        guard let first = tabCounts.first, first >= 1 else { return false }
        let matching = tabCounts.filter { $0 == first }.count
        return Double(matching) / Double(tabCounts.count) >= 0.8
    }

    private static func looksLikeMarkdown(_ text: String) -> Bool {
        var score = 0
        let lines = text.components(separatedBy: .newlines)

        // Fenced code blocks
        if text.contains("```") { score += 3 }

        // ATX headings (# Heading)
        let headingCount = lines.filter { line in
            let t = line.trimmingCharacters(in: .whitespaces)
            return t.range(of: #"^#{1,6}\s+\S"#, options: .regularExpression) != nil
        }.count
        if headingCount >= 1 { score += 2 }
        if headingCount >= 2 { score += 1 }

        // Bold / links / inline code
        if text.range(of: #"\*\*[^*\n]+\*\*"#, options: .regularExpression) != nil { score += 2 }
        if text.range(of: #"\[[^\]\n]+\]\(https?://[^)\s]+\)"#, options: .regularExpression) != nil { score += 2 }
        if text.range(of: #"`[^`\n]+`"#, options: .regularExpression) != nil { score += 1 }

        // Bullet or numbered lists (2+ items)
        let listLines = lines.filter { line in
            let t = line.trimmingCharacters(in: .whitespaces)
            return t.range(of: #"^([-*+]|\d+\.)\s+\S"#, options: .regularExpression) != nil
        }.count
        if listLines >= 2 { score += 2 }

        // Blockquotes
        if lines.contains(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("> ") }) {
            score += 1
        }

        // Markdown tables
        if lines.contains(where: { $0.range(of: #"^\|?[\s:-]+\|[\s|:-]+$"#, options: .regularExpression) != nil }) {
            score += 2
        }

        return score >= 3
    }

    private static func detectCodeLanguage(_ text: String) -> String? {
        let lines = text.components(separatedBy: .newlines)

        // Shebang
        if let first = lines.first, first.hasPrefix("#!") {
            if first.contains("python") { return "Python" }
            if first.contains("node") { return "JavaScript" }
            if first.contains("ruby") { return "Ruby" }
            return "Shell"
        }

        // Avoid classifying Markdown with fenced code blocks as raw code
        let hasMarkdownHeadings = lines.contains { $0.range(of: #"^#{1,4}\s+[A-Z]"#, options: .regularExpression) != nil }
        if hasMarkdownHeadings && text.contains("```") {
            return nil
        }

        var scores: [String: Int] = [:]

        // Swift signals
        if text.contains("import Foundation") || text.contains("import SwiftUI") || text.contains("import AppKit") { scores["Swift", default: 0] += 4 }
        if text.range(of: #"\b(func|struct|enum|protocol|extension)\s+\w+"#, options: .regularExpression) != nil { scores["Swift", default: 0] += 3 }
        if text.range(of: #"\bguard\s+let\b"#, options: .regularExpression) != nil { scores["Swift", default: 0] += 3 }

        // Python signals
        if text.range(of: #"(?m)^\s*def\s+\w+\s*\("#, options: .regularExpression) != nil { scores["Python", default: 0] += 4 }
        if text.range(of: #"(?m)^\s*from\s+[\w.]+\s+import\s+"#, options: .regularExpression) != nil { scores["Python", default: 0] += 3 }
        if text.contains("if __name__ == \"__main__\":") || text.contains("if __name__ == '__main__':") { scores["Python", default: 0] += 4 }

        // TypeScript / JavaScript signals
        if text.range(of: #"\b(const|let|var)\s+\w+\s*(:|=)"#, options: .regularExpression) != nil { scores["JavaScript", default: 0] += 2 }
        if text.range(of: #"\bfunction\s+\w+\s*\("#, options: .regularExpression) != nil { scores["JavaScript", default: 0] += 3 }
        if text.contains("=> {") || text.contains("console.log(") { scores["JavaScript", default: 0] += 3 }
        if text.range(of: #"\binterface\s+\w+\s*\{"#, options: .regularExpression) != nil || text.contains(": string") || text.contains(": number") {
            scores["TypeScript", default: 0] += 4
        }

        // SQL signals
        if text.range(of: #"(?i)\bSELECT\b.+\bFROM\b"#, options: .regularExpression) != nil { scores["SQL", default: 0] += 4 }
        if text.range(of: #"(?i)\b(CREATE TABLE|INSERT INTO|UPDATE\s+\w+\s+SET|ALTER TABLE)\b"#, options: .regularExpression) != nil { scores["SQL", default: 0] += 4 }

        // Shell signals
        if text.range(of: #"(?m)^\s*(export\s+\w+=|curl\s+-|git\s+\w+|brew\s+\w+|docker\s+\w+|npm\s+\w+|sudo\s+)"#, options: .regularExpression) != nil {
            scores["Shell", default: 0] += 3
        }

        // Rust / Go / C-family
        if text.range(of: #"(?m)^\s*fn\s+\w+\s*\("#, options: .regularExpression) != nil { scores["Rust", default: 0] += 4 }
        if text.range(of: #"(?m)^package\s+\w+"#, options: .regularExpression) != nil && text.contains("func ") { scores["Go", default: 0] += 5 }
        if text.contains("#include <") { scores["C/C++", default: 0] += 4 }

        // XML / HTML
        if text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("<") &&
            text.range(of: #"</[a-zA-Z][\w:-]*>"#, options: .regularExpression) != nil {
            if text.localizedCaseInsensitiveContains("<html") || text.localizedCaseInsensitiveContains("<div") || text.localizedCaseInsensitiveContains("<body") {
                scores["HTML", default: 0] += 4
            } else {
                scores["XML", default: 0] += 4
            }
        }

        // General structural code heuristics (braces + semicolons + indentation)
        let braceCount = text.filter { $0 == "{" || $0 == "}" }.count
        let semiLineCount = lines.filter { $0.trimmingCharacters(in: .whitespaces).hasSuffix(";") }.count
        if braceCount >= 4 && semiLineCount >= 2 {
            scores["Code", default: 0] += 3
        }

        if let best = scores.max(by: { $0.value < $1.value }), best.value >= 3 {
            return best.key
        }
        return nil
    }
}
