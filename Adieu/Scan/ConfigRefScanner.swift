import Darwin
import Foundation

/// 应用卸载后的只读配置引用提示：扫描极短的固定配置清单，只返回“文件:行号”，绝不返回行内容以防泄露凭据。
enum ConfigRefScanner {
    struct Hit: Identifiable, Hashable, Sendable {
        var id: String { "\(path):\(line)" }
        let displayPath: String
        let path: String
        let line: Int
    }

    static let settingKey = "checkConfigRefsAfterUninstall"
    private static let maxBytes = 1_048_576 // 1 MB

    private static let targets = [
        "~/.zshrc",
        "~/.zprofile",
        "~/.bashrc",
        "~/.claude/settings.json",
        "~/.codex/config.toml",
        "~/.gemini/config/mcp_config.json",
        "~/.cursor/mcp.json",
    ]

    /// 通用英文名不参与按名匹配，避免类似 Notes/Maps/Code/Mail 产生误报
    private static let commonNames: Set<String> = [
        "notes", "maps", "code", "mail", "music", "books", "clock", "files", "finder",
        "photos", "safari", "search", "server", "helper", "client", "studio", "editor",
        "reader", "player", "viewer", "backup", "update", "system", "window", "screen",
        "camera", "calendar", "contacts", "messages", "reminders", "terminal", "preview",
    ]

    static func scan(appName: String, bundleID: String, appPath: String?) -> [Hit] {
        var exactNeedles: [String] = []
        if bundleID.count >= 5 { exactNeedles.append(bundleID.lowercased()) }
        if let appPath, appPath.hasSuffix(".app") { exactNeedles.append(appPath.lowercased()) }

        var wordNeedles: [String] = []
        if let appPath {
            let stem = URL(filePath: appPath).deletingPathExtension().lastPathComponent
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = stem.lowercased()
            let isASCII = lower.unicodeScalars.allSatisfy { $0.isASCII }
            if isASCII && lower.count >= 5 && !commonNames.contains(lower) {
                wordNeedles.append(lower)
            }
        }
        guard !exactNeedles.isEmpty || !wordNeedles.isEmpty else { return [] }

        var hits: [Hit] = []
        for raw in targets {
            let expanded = (raw as NSString).expandingTildeInPath
            guard let text = readSafeRegularFile(at: expanded) else { continue }
            var lineNo = 0
            for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
                lineNo += 1
                let lower = rawLine.lowercased()
                let matchedExact = exactNeedles.contains { lower.contains($0) }
                let matchedWord = !matchedExact && wordNeedles.contains { containsWholeWord($0, in: lower) }
                if matchedExact || matchedWord {
                    hits.append(Hit(displayPath: raw, path: expanded, line: lineNo))
                    if hits.count >= 12 { return hits }
                }
            }
        }
        return hits
    }

    private static func containsWholeWord(_ word: String, in line: String) -> Bool {
        var searchStart = line.startIndex
        while let range = line.range(of: word, range: searchStart..<line.endIndex) {
            let leftOK = range.lowerBound == line.startIndex || !isWordChar(line[line.index(before: range.lowerBound)])
            let rightOK = range.upperBound == line.endIndex || !isWordChar(line[range.upperBound])
            if leftOK && rightOK { return true }
            searchStart = range.upperBound
        }
        return false
    }

    private static func isWordChar(_ ch: Character) -> Bool {
        ch.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) || $0 == "_" }
    }

    /// 用 O_NOFOLLOW 只读打开普通小文件，不跟随软链、不读超过 1 MB 的文件
    private static func readSafeRegularFile(at path: String) -> String? {
        let fd = open(path, O_RDONLY | O_NOFOLLOW)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var st = stat()
        guard fstat(fd, &st) == 0,
              (st.st_mode & S_IFMT) == S_IFREG,
              st.st_size > 0, st.st_size <= maxBytes else { return nil }
        var data = Data(count: Int(st.st_size))
        let readCount = data.withUnsafeMutableBytes { buf -> Int in
            guard let base = buf.baseAddress else { return -1 }
            return Darwin.read(fd, base, Int(st.st_size))
        }
        guard readCount > 0 else { return nil }
        data.count = readCount
        return String(data: data, encoding: .utf8)
    }
}
