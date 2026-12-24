import Darwin
import Foundation

/// Agent（MCP）调用审计记录。存在 ~/Library/Application Support/Adieu/agent-audit.json（0600 权限），
/// 只记录时间、工具名、权限档位、执行结果与目标路径，绝不记录文件内容。最多保留 300 条。
struct AgentAuditEntry: Identifiable, Codable, Hashable, Sendable {
    enum Outcome: String, Codable, Sendable {
        case ok, preview, confirmed, denied, timeout, busy, failed
    }

    var id = UUID()
    let date: Date
    let tool: String
    let tier: String
    let outcome: Outcome
    let targetCount: Int
    let targetPaths: [String]
}

enum AgentAuditStore {
    private static let maxEntries = 300
    private static let queue = DispatchQueue(label: "com.ljy.adieu.agent-audit")
    private static var file: URL { HistoryStore.folder.appending(path: "agent-audit.json") }

    static func load() -> [AgentAuditEntry] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([AgentAuditEntry].self, from: data)) ?? []
    }

    static func record(tool: String, tier: String, outcome: AgentAuditEntry.Outcome, targetPaths: [String]) {
        let paths = Array(targetPaths.prefix(20))
        let entry = AgentAuditEntry(date: .now, tool: tool, tier: tier, outcome: outcome,
                                    targetCount: targetPaths.count, targetPaths: paths)
        queue.async {
            try? FileManager.default.createDirectory(at: HistoryStore.folder, withIntermediateDirectories: true)
            var list = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([AgentAuditEntry].self, from: $0) } ?? []
            list.insert(entry, at: 0)
            if list.count > maxEntries { list = Array(list.prefix(maxEntries)) }
            if let data = try? JSONEncoder().encode(list) {
                let fd = open(file.path, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW, 0o600)
                if fd >= 0 {
                    defer { close(fd) }
                    _ = data.withUnsafeBytes { buf in
                        guard let base = buf.baseAddress else { return -1 }
                        return Darwin.write(fd, base, data.count)
                    }
                }
            }
        }
    }

    static func clear() {
        queue.sync {
            try? FileManager.default.removeItem(at: file)
        }
    }
}
