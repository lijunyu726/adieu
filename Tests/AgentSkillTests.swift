import Darwin
import Foundation
@testable import ReviewAdieu

@main
struct AgentSkillTests {
    static func main() throws {
        let scratch = ProcessInfo.processInfo.environment["ADIEU_TEST_SCRATCH"]
            ?? URL(filePath: FileManager.default.currentDirectoryPath).appending(path: "scratch").path
        let home = URL(filePath: scratch, directoryHint: .isDirectory)
            .appending(path: "agent-skills-\(UUID().uuidString)", directoryHint: .isDirectory)
        let fm = FileManager.default
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }

        let scanner = AgentSkillScanner(home: home, environment: [:])
        let settings = AgentSkillSettings(scanner: scanner)

        func write(_ contents: String, to relativePath: String) throws {
            let file = home.appending(path: relativePath)
            try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try contents.write(to: file, atomically: true, encoding: .utf8)
        }
        func read(_ relativePath: String) throws -> String {
            try String(contentsOf: home.appending(path: relativePath), encoding: .utf8)
        }
        func skill(_ id: String) throws -> AgentSkill {
            try require(scanner.scan().first { $0.id == id }, "找不到 \(id)")
        }
        func select(_ agents: Set<SkillAgent>, _ id: String) throws {
            let item = try skill(id)
            try settings.apply(.availability(from: item.activeAgents, to: agents), to: id)
            try check(skill(id).activeAgents == agents, "保存后 agent 集合不匹配：\(id)")
        }

        try check(scanner.scan().isEmpty, "没有技能目录时应该显示空列表")
        let body = "---\r\nname: shared\r\ndescription: >\r\n  A shared skill.\r\nuser-invocable: false # 可调用性\r\n---\r\nBody and resources.\r\n"
        try write(body, to: ".agents/skills/shared/SKILL.md")
        let sharedFolder = home.appending(path: ".agents/skills/shared")
        try check(chflags(sharedFolder.path, UInt32(UF_HIDDEN)) == 0, "应能给测试技能设置 Finder 隐藏标记")
        try write("test script\n", to: ".agents/skills/shared/scripts/run.sh")
        try write("---\nname: bundled\ndescription: System skill\n---\n", to: ".codex/skills/.system/bundled/SKILL.md")
        try write("---\nname: synced\ndescription: Synced skill\n---\n", to: ".claude/skills/synced/SKILL.md")
        try check(scanner.scan().map(\.id) == ["shared"], "系统和同步技能不应被接管")
        try check(skill("shared").activeAgents == [.codex, .deepSeekHarness], "共享技能应同时对 Codex 和 Harness 启用")

        try settings.apply(.invocation(.deepSeekHarness, .explicit), to: "shared")
        let manual = try read(".agents/skills/shared/SKILL.md")
        try check(manual.contains("disable-model-invocation: true\r\n"), "应写入 Harness 的点名设置")
        try check(manual.contains("user-invocable: true # 可调用性\r\n"), "点名技能应允许用户调用并保留注释")
        try check(manual.hasSuffix("---\r\nBody and resources.\r\n"), "应保留技能正文和换行")
        try check(skill("shared").mode(for: .deepSeekHarness) == .explicit, "应读回 Harness 的点名设置")

        try select([.codex], "shared")
        try check(read(".agents/adieu-disabled-skills/shared/SKILL.md") == manual, "共享原件应完整保留")
        try check(read(".codex/skills/shared/scripts/run.sh") == "test script\n", "切换后仍可用的客户端应收到完整技能包")
        try select([], "shared")
        try select([.codex], "shared")
        try select([.codex, .claudeCode, .deepSeekHarness], "shared")

        try write("interface:\n  display_name: Shared\npolicy:\n  allow_implicit_invocation: true # keep this\n", to: ".codex/skills/shared/agents/openai.yaml")
        try settings.apply(.invocation(.codex, .explicit), to: "shared")
        let policy = try read(".codex/skills/shared/agents/openai.yaml")
        try check(policy.contains("  allow_implicit_invocation: false # keep this"), "Codex 应使用原生策略")
        try check(policy.contains("  display_name: Shared"), "应保留 Codex 的界面元数据")
        try check(skill("shared").mode(for: .codex) == .explicit, "应读回 Codex 的点名设置")
        try settings.apply(.invocation(.claudeCode, .automatic), to: "shared")
        try check(skill("shared").mode(for: .claudeCode) == .automatic, "应独立保存 Claude Code 的调用方式")
        try check(skill("shared").mode(for: .deepSeekHarness) == .explicit, "应保留 Harness 的调用方式")

        // 分别验证共享根目录向两个专用目录拆分时的实际可见性。
        try write("---\nname: reverse\ndescription: Reverse split\n---\n", to: ".agents/skills/reverse/SKILL.md")
        try select([.deepSeekHarness], "reverse")
        try check(read(".dsh/skills/reverse/SKILL.md").contains("name: reverse"), "Harness 应能发现拆分后的技能")

        try write("---\nname: flat\ndescription: Flat skill\n---\nFlat body\n", to: ".dsh/skills/flat.md")
        try check(skill("flat").activeAgents == [.deepSeekHarness], "Harness 支持单文件技能")
        try select([], "flat")
        try select([.deepSeekHarness, .codex], "flat")
        try settings.apply(.invocation(.codex, .explicit), to: "flat")
        try check(read(".codex/skills/flat/agents/openai.yaml").contains("allow_implicit_invocation: false"), "缺少 Codex 元数据时应创建")

        try write("---\nname: linked\ndescription: Linked skill\n---\n", to: "library/linked/SKILL.md")
        try fm.createSymbolicLink(atPath: home.appending(path: ".claude/skills/linked").path, withDestinationPath: "../../library/linked")
        try select([], "linked")
        try select([.claudeCode], "linked")
        try check(fm.destinationOfSymbolicLink(atPath: home.appending(path: ".claude/skills/linked").path) == "../../library/linked",
                  "停用后恢复应保留原始相对链接")
        try check(read("library/linked/SKILL.md").contains("name: linked"), "链接目标应保留")

        // 外部技能管理器可能在旧链接停用后重新注册同名链接。
        let oldTarget = "../../library/old"
        let newTarget = "../../library/current"
        let laterTarget = "../../library/later"
        let sharedPath = home.appending(path: ".agents/skills/reinstalled")
        let originalBackup = home.appending(path: ".agents/adieu-disabled-skills/reinstalled")
        for source in ["old", "current", "later"] {
            try write("---\nname: reinstalled\ndescription: \(source) version\n---\n", to: "library/\(source)/SKILL.md")
        }
        try fm.createSymbolicLink(atPath: sharedPath.path, withDestinationPath: oldTarget)
        try select([], "reinstalled")
        try fm.createSymbolicLink(atPath: sharedPath.path, withDestinationPath: newTarget)
        try select([], "reinstalled")
        try fm.createSymbolicLink(atPath: sharedPath.path, withDestinationPath: laterTarget)
        try select([], "reinstalled")
        try check(skill("reinstalled").installations.count == 3, "应保留全部同名的停用版本")
        try select([.codex, .deepSeekHarness], "reinstalled")
        try check(fm.destinationOfSymbolicLink(atPath: sharedPath.path) == laterTarget, "应恢复最近停用的同名链接")
        try check(fm.destinationOfSymbolicLink(atPath: originalBackup.path) == oldTarget, "旧停用链接应保持原样")
        try check(skill("reinstalled").installations.contains { !$0.isActive && $0.content.path.hasSuffix("/library/current") },
                  "其他停用版本仍应可发现")

        try write("---\nname: collision\ndescription: Conflict test\n---\n", to: ".agents/skills/collision/SKILL.md")
        try write("unrelated", to: ".codex/skills/collision")
        do {
            try settings.apply(.availability(from: [.codex, .deepSeekHarness], to: [.codex]), to: "collision")
            throw TestFailure("预期遇到同名文件时停止保存")
        } catch AgentSkillSettings.ChangeError.conflict {
            try check(read(".codex/skills/collision") == "unrelated", "不能覆盖同名文件")
            try check(skill("collision").activeAgents == [.codex, .deepSeekHarness], "冲突时应保留共享安装")
        }

        try write("---\nname: remove-me\ndescription: Fixture\n---\n", to: ".agents/skills/remove-me/SKILL.md")
        try select([], "remove-me")
        try write("---\nname: remove-me\ndescription: Fixture\n---\n", to: "library/remove-me/SKILL.md")
        let activeLink = home.appending(path: ".claude/skills/remove-me")
        try fm.createSymbolicLink(at: activeLink, withDestinationURL: home.appending(path: "library/remove-me"))
        let selected = try skill("remove-me")
        let protected = try require(selected.installations.first { !$0.isActive }?.entry.path, "需要停用备份")
        do {
            _ = try settings.uninstall(selected, protected: [protected])
            throw TestFailure("确认时必须检查所有路径的保护名单")
        } catch TrashService.Refusal.protected {
            try check(skill("remove-me").installations.count == 2, "保护命中时不应删除其他条目")
        }
        let priorLink = home.appending(path: "prior-link")
        try fm.moveItem(at: activeLink, to: priorLink)
        try fm.createSymbolicLink(at: activeLink, withDestinationURL: home.appending(path: "library/remove-me"))
        do {
            _ = try settings.uninstall(selected, protected: [])
            throw TestFailure("同一路径上的安装被替换后需要重新确认")
        } catch AgentSkillSettings.ChangeError.changed {
            try check(skill("remove-me").installations.count == 2, "陈旧确认不能删除条目")
        }

        let removal = try settings.uninstall(skill("remove-me"), protected: [])
        try check(removal.done.count == 2 && removal.failed.isEmpty, "应同时移除启用链接与停用备份")
        try check(scanner.scan().allSatisfy { $0.id != "remove-me" }, "卸载后不应显示已删除的技能")
        try check(read("library/remove-me/SKILL.md").contains("name: remove-me"), "符号链接的源文件必须保留")

        let sharedSource = ".agents/skills/source/SKILL.md"
        try write("---\nname: source\ndescription: Fixture\n---\n", to: sharedSource)
        try fm.createSymbolicLink(at: home.appending(path: ".claude/skills/alias"),
                                  withDestinationURL: home.appending(path: ".agents/skills/source"))
        do {
            _ = try settings.uninstall(skill("source"), protected: [])
            throw TestFailure("应保护其他技能仍在引用的副本")
        } catch AgentSkillSettings.ChangeError.linked {
            try check(read(sharedSource).contains("name: source"), "其他技能引用的文件应保留")
        }

        // 链接过来的技能（指向自己的仓库）：改调用方式不能改到源文件
        let settingsFile = home.appending(path: ".claude/settings.json")
        try write("{\n  \"model\": \"opus\",\n  \"env\": {\"TOKEN\": \"x/y\"}\n}\n", to: ".claude/settings.json")
        try check(chmod(settingsFile.path, 0o600) == 0, "应能设置测试设置文件的权限")
        let linkedSource = try read("library/linked/SKILL.md")
        try settings.apply(.invocation(.claudeCode, .explicit), to: "linked")
        try check(read("library/linked/SKILL.md") == linkedSource, "Claude Code 点名设置不能改源文件")
        try check(ClaudeSkillOverrides.read(settingsFile)["linked"] == "user-invocable-only", "应写入 skillOverrides")
        try check(skill("linked").mode(for: .claudeCode) == .explicit, "应从 skillOverrides 读回点名设置")
        let saved = try require(JSONSerialization.jsonObject(with: Data(contentsOf: settingsFile)) as? [String: Any], "设置文件应是 JSON")
        try check(saved["model"] as? String == "opus" && (saved["env"] as? [String: String])?["TOKEN"] == "x/y", "应保留其他设置")
        let mode = try require(fm.attributesOfItem(atPath: settingsFile.path)[.posixPermissions] as? NSNumber, "需要文件权限")
        try check(mode.intValue == 0o600, "应保留设置文件的权限")
        try settings.apply(.invocation(.claudeCode, .automatic), to: "linked")
        try check(read(".claude/settings.json").contains("skillOverrides") == false, "改回自动应去掉 skillOverrides")
        try check(skill("linked").mode(for: .claudeCode) == .automatic, "改回自动后应读回自动")
        try check(read("library/linked/SKILL.md") == linkedSource, "来回切换后源文件应不变")

        try select([.claudeCode, .codex], "linked")
        let codexLink = home.appending(path: ".codex/skills/linked")
        try check(fm.destinationOfSymbolicLink(atPath: codexLink.path) == home.appending(path: "library/linked").resolvingSymlinksInPath().path,
                  "给链接技能多开一个 agent 时应建链接，不复制")
        do {
            try settings.apply(.invocation(.codex, .explicit), to: "linked")
            throw TestFailure("链接过来的技能不能为 Codex 改源目录")
        } catch AgentSkillSettings.ChangeError.external {
            try check(!fm.fileExists(atPath: home.appending(path: "library/linked/agents").path), "不能在源目录里建策略文件")
        }

        // 改回自动：删掉设置项，不写 true/false
        try settings.apply(.invocation(.codex, .automatic), to: "flat")
        try check(!fm.fileExists(atPath: home.appending(path: ".codex/skills/flat/agents").path), "自动建的策略文件改回自动后应删掉")
        try settings.apply(.invocation(.codex, .automatic), to: "shared")
        let restoredPolicy = try read(".codex/skills/shared/agents/openai.yaml")
        try check(restoredPolicy == "interface:\n  display_name: Shared\n", "改回自动应去掉策略项并保留其他内容")
        let before = try read(".dsh/skills/reverse/SKILL.md")
        try settings.apply(.invocation(.deepSeekHarness, .explicit), to: "reverse")
        try settings.apply(.invocation(.deepSeekHarness, .automatic), to: "reverse")
        try check(read(".dsh/skills/reverse/SKILL.md") == before, "来回切换后技能文件应回到原样")

        // Kiro 与 Antigravity：发现、启停与卸载（不修改未标准化的调用方式）
        try write("---\nname: kiro-only\n---\nKiro skill\n", to: ".kiro/skills/kiro-only/SKILL.md")
        try write("---\nname: agy-only\n---\nAntigravity skill\n", to: ".gemini/config/skills/agy-only/SKILL.md")
        try check(skill("kiro-only").activeAgents == [.kiro], "应发现 Kiro 技能")
        try check(skill("agy-only").activeAgents == [.antigravity], "应发现 Antigravity 技能")
        try select([.kiro, .antigravity], "kiro-only")
        try check(skill("kiro-only").activeAgents == [.kiro, .antigravity], "应支持跨 Kiro 与 Antigravity 启用")
        try select([], "kiro-only")
        try check(skill("kiro-only").activeAgents.isEmpty, "应支持停用 Kiro 与 Antigravity 技能")
        try select([.kiro], "kiro-only")
        try check(skill("kiro-only").activeAgents == [.kiro], "应支持恢复 Kiro 技能")
        do {
            try settings.apply(.invocation(.kiro, .explicit), to: "kiro-only")
            throw TestFailure("Kiro 不应允许写入未标准化的调用方式")
        } catch AgentSkillSettings.ChangeError.missing {}

        print("Agent skill checks passed")
    }

    private struct TestFailure: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }

    private static func check(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
        if try !condition() { throw TestFailure(message) }
    }

    private static func require<T>(_ value: T?, _ message: String) throws -> T {
        guard let value else { throw TestFailure(message) }
        return value
    }
}
