import Foundation

/// 内置官方 adieu Skill：检测本机已安装的 AI Agent 客户端，支持在设置页一键安装或更新 SKILL.md
enum AdieuSkillInstaller {
    struct Target: Identifiable, Hashable, Sendable {
        let id: String
        let name: String
        let configDir: URL
        let skillsDir: URL
        /// 本机是否已检测到该客户端的配置目录
        let detected: Bool
        let installed: Bool
        let upToDate: Bool
    }

    struct Outcome: Sendable {
        var installed: [String] = []
        var failed: [(name: String, reason: String)] = []
    }

    static let skillContent = """
    ---
    name: adieu
    description: 通过本机 Adieu MCP 安全查看 macOS 磁盘空间分布、应用与残留、大文件、开发缓存、Git worktree、Agent 技能与 iCloud Drive，并按三档确认协议执行文件搬家、技能启停或清理。当用户要排查 Mac 空间去哪了、清理垃圾、卸载应用、管理 iCloud 本机副本或整理外接硬盘时使用。
    ---

    # Adieu MCP 使用规范

    Adieu 是本机原生 macOS 清理与文件整理工具，通过 Unix Socket（`~/Library/Application Support/Adieu/agent.sock`）提供 MCP 服务。所有删除操作都是**直接永久删除、不进废纸篓**，必须严格遵守以下安全与协作流程。

    ## 1. 先检查 `scan_meta` 再下结论

    调用 `disk_overview`、`list_apps`、`scan_leftovers`、`scan_files`、`dev_spaces` 时，先检查返回的 `scan_meta`：
    - `scan_complete: false`：说明扫描尚未完成，不要把空列表解读为“没有可清理项”，应提示用户稍候或重试。
    - `permission: "limited"`：说明未授予「完全磁盘访问权限」，应用容器体积与残留结果可能偏小，务必向用户如实说明。

    ## 2. 推荐排查顺序（只读优先）

    1. 先调 `disk_overview` 看总余量、分类分布、本地快照、待装系统更新和“大户在别处处理”指引。
    2. 根据大头分别深入：
       - 应用占用高 → `list_apps` → `app_detail`
       - 开发占用高 → `dev_spaces`（注意：MCP 仅只读查看开发缓存命令，不直接跑清理命令）
       - 个人文件占用高 → `scan_files`（`installers` / `captures` / `bigFiles` / `stale`）
       - 历史遗留 → `scan_leftovers`
       - iCloud 占用高 → `cloud_drive`
       - 需要查看空间趋势、最近清理或审计记录 → `diary` / `history` / `agent_audit`
       - 需要最新数据 → `rescan`（强制重新全量扫描）
    3. 整理或跨盘搬家前，先调 `list_volumes` 与 `list_dir` / `search_files` 确认目标路径与文件系统限制（NTFS 只读、FAT32 单文件 4 GB 上限）。

    ## 3. 三档操作协议（严禁跳过）

    - **一档（只读）**：直接调用并汇总给用户。
    - **二档（改动：`move` / `copy` / `rename` / `create_folder` / `set_login_item` / `set_skill` / `undo`）**：
      1. 第一次调用不带 `confirm_token`，拿到预览与 `confirm_token`。
      2. 把预览清单展示给用户并获得明确同意。
      3. 带着**完全相同的参数**与 `confirm_token` 再次调用执行（token 10 分钟有效；文件变动会返回新预览）。
    - **三档（删除：`uninstall_app` / `clean_app_data` / `delete_items` / `empty_trash` / `remove_cloud_download` / `remove_worktree` / `uninstall_skill`，以及替换同名项目的 `move`/`copy`、会删新文件的 `undo`）**：
      1. 同样先拿预览并征得用户同意；
      2. 带 `confirm_token` 调用后，**Adieu 窗口会弹出人工确认清单，必须由用户在 Adieu 窗口中亲手点击“删除”**，Agent 无法代点。
      3. 若返回 `confirmation_in_progress`，说明 Adieu 里已有另一个确认弹窗打开；不要重复生成新预览，等用户处理完前一个弹窗后，用**同一个 `confirm_token`** 重试即可。

    ## 4. 重要边界

    - 不要建议或尝试绕过 Adieu 保护名单（`~/.ssh`、`~/.gnupg`、`~/Library/Keychains`、`~/Library/Mobile Documents`、照片图库）。
    - 输入法应用（`/Library/Input Methods`、`~/Library/Input Methods`）需在 Adieu 窗口内卸载，不通过 MCP 卸载。
    - 正在运行的应用不能直接通过 MCP 卸载或清理数据，先请用户保存并退出。
    """

    private static var sharedDir: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: ".agents/skills/adieu", directoryHint: .isDirectory)
    }

    /// 列出全部常见 AI Agent 客户端及其在本机的检测与安装状态，由用户自行选择安装对象
    static func detect(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [Target] {
        let fm = FileManager.default
        let specs: [(id: String, name: String, config: String, skills: String)] = [
            ("codex", "Codex", ".codex", ".codex/skills"),
            ("claude", "Claude Code", ".claude", ".claude/skills"),
            ("antigravity", "Antigravity", ".gemini/config", ".gemini/config/skills"),
            ("kiro", "Kiro", ".kiro", ".kiro/skills"),
            ("dsh", "DeepSeek Harness", ".dsh", ".dsh/skills"),
        ]
        var list: [Target] = []
        for s in specs {
            let cfg = home.appending(path: s.config, directoryHint: .isDirectory)
            let detected = fm.fileExists(atPath: cfg.path)
            let skillsDir = home.appending(path: s.skills, directoryHint: .isDirectory)
            let skillFile = skillsDir.appending(path: "adieu/SKILL.md")
            let current = try? String(contentsOf: skillFile, encoding: .utf8)
            list.append(Target(id: s.id, name: s.name, configDir: cfg, skillsDir: skillsDir,
                               detected: detected, installed: current != nil, upToDate: current == skillContent))
        }
        return list
    }

    /// 先将最新 SKILL.md 写入 ~/.agents/skills/adieu/SKILL.md，再安装或链接到各个已检测客户端
    static func installAll(targets: [Target]? = nil) -> Outcome {
        let fm = FileManager.default
        let list = targets ?? detect()
        var out = Outcome()
        do {
            try fm.createDirectory(at: sharedDir, withIntermediateDirectories: true)
            let masterFile = sharedDir.appending(path: "SKILL.md")
            try skillContent.write(to: masterFile, atomically: true, encoding: .utf8)
        } catch {
            out.failed.append(("~/.agents/skills/adieu", error.localizedDescription))
            return out
        }
        for t in list {
            do {
                try fm.createDirectory(at: t.skillsDir, withIntermediateDirectories: true)
                let entry = t.skillsDir.appending(path: "adieu")
                let existingLink = try? fm.destinationOfSymbolicLink(atPath: entry.path)
                if existingLink != nil {
                    // 已是软链：若指向同一真源则无需替换，否则更新软链
                    if entry.resolvingSymlinksInPath().path != sharedDir.resolvingSymlinksInPath().path {
                        try fm.removeItem(at: entry)
                        try fm.createSymbolicLink(at: entry, withDestinationURL: sharedDir)
                    }
                } else if fm.fileExists(atPath: entry.path) {
                    // 已有实体目录：原地更新 SKILL.md，不删用户可能添加的其他文件
                    try skillContent.write(to: entry.appending(path: "SKILL.md"), atomically: true, encoding: .utf8)
                } else {
                    try fm.createSymbolicLink(at: entry, withDestinationURL: sharedDir)
                }
                out.installed.append(t.name)
            } catch {
                out.failed.append((t.name, error.localizedDescription))
            }
        }
        return out
    }
}
