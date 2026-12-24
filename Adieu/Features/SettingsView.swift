import SwiftUI
import ServiceManagement

/// 设置窗口（⌘,）
struct SettingsView: View {
    /// 启动参数 `-AdieuSettingsTab rules` 打开时直接停在某一页（调试与截图用）
    @State private var tab = UserDefaults.standard.string(forKey: "AdieuSettingsTab") ?? "safety"

    var body: some View {
        TabView(selection: $tab) {
            Tab("安全", systemImage: "lock.shield", value: "safety") { SafetySettings() }
            Tab("自动规则", systemImage: "wand.and.stars", value: "rules") { RulesView() }
            Tab("通用", systemImage: "switch.2", value: "general") { GeneralSettings() }
            Tab("权限", systemImage: "hand.raised", value: "permissions") { PermissionSettings() }
            Tab("关于", systemImage: "info.circle", value: "about") { AboutView() }
        }
        .frame(width: 760, height: 560)
    }
}

private struct SafetySettings: View {
    @Environment(AppModel.self) private var model
    @AppStorage("confirmAlways") private var confirmAlways = true
    @AppStorage(ConfigRefScanner.settingKey) private var checkConfigRefs = true

    var body: some View {
        Form {
            Section {
                LabeledContent("删除方式") { Text("直接删除，不进废纸篓，立刻腾出空间").foregroundStyle(.secondary) }
                Toggle("删除前总是再确认一次", isOn: $confirmAlways)
                Toggle("卸载后检查配置文件里的残留引用", isOn: $checkConfigRefs)
            } footer: {
                Text("卸载应用、清理文件都是直接删掉，不用再去清空废纸篓，删了不能放回。配置引用检查仅以只读方式扫描常见 Shell / Agent 配置并只展示行号，不显示文件内容。")
            }
            Section {
                ForEach(model.protectedPaths, id: \.self) { p in
                    HStack {
                        Image(systemName: "lock.fill").foregroundStyle(.secondary)
                        Text(p).font(.callout.monospaced()).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("移除", role: .destructive) { model.protectedPaths.removeAll { $0 == p } }
                            .buttonStyle(.borderless)
                    }
                }
                HStack {
                    Button("添加文件夹或应用…", action: add)
                    Spacer()
                    Button("恢复默认") { model.protectedPaths = TrashService.defaultProtected }
                        .buttonStyle(.borderless)
                }
            } header: {
                Text("保护名单")
            } footer: {
                Text("放进来的文件夹，Adieu 不会碰它和它里面的东西。")
            }
        }
        .formStyle(.grouped)
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.prompt = "加入保护名单"
        guard panel.runModal() == .OK else { return }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        for url in panel.urls {
            let p = url.path.hasPrefix(home) ? "~" + url.path.dropFirst(home.count) : url.path
            if !model.protectedPaths.contains(p) { model.protectedPaths.append(p) }
        }
    }
}

private struct GeneralSettings: View {
    @AppStorage("showMenuBar") private var showMenuBar = true
    @AppStorage("menuBarShowsFree") private var menuBarShowsFree = true
    @State private var sound = DeleteSound.current
    @State private var language = AppLanguage.current
    /// 问一次系统服务要走进程间通信，不放在每次重建都会算的 @State 初始值里；第一次用到时查，之后记住
    @MainActor private static var loginStatus = SMAppService.mainApp.status
    @State private var loginStatus = Self.loginStatus

    /// 打开了但系统还等着用户在“登录项与扩展”里允许：开关算开着，下面提示去允许。
    /// 自签名没有开发者团队编号，升级后系统可能把它当新软件，又要重新允许一次
    private var loginItem: Bool { loginStatus == .enabled || loginStatus == .requiresApproval }

    private func refreshLoginItem() {
        loginStatus = SMAppService.mainApp.status
        Self.loginStatus = loginStatus
    }

    private func setLoginItem(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {}
        refreshLoginItem()
    }

    var body: some View {
        Form {
            Section {
                Toggle("在菜单栏显示 Adieu", isOn: $showMenuBar)
                Toggle("图标旁显示剩余空间", isOn: $menuBarShowsFree).disabled(!showMenuBar)
                Toggle("登录时打开 Adieu", isOn: Binding(get: { loginItem }, set: { setLoginItem($0) }))
                if loginStatus == .requiresApproval {
                    HStack {
                        Label("还要在系统设置里允许，开机才会启动", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Spacer()
                        Button("去允许") { SMAppService.openSystemSettingsLoginItems() }
                    }
                }
            } header: {
                Text("菜单栏与启动")
            } footer: {
                Text("自动规则只在 Adieu 开着的时候工作。打开“登录时打开 Adieu”后，开机就会悄悄启动，关掉窗口它也会待在菜单栏里。")
            }
            Section {
                Picker("语言", selection: $language) {
                    ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
                }
                .onChange(of: language) { _, new in new.persist() }
                if language.needsRelaunch {
                    Button("重新打开 Adieu") { AppLanguage.relaunch() }
                }
            } header: {
                Text("语言")
            } footer: {
                Text("界面跟着这里走。换一种语言后，重新打开才生效。")
            }
            Section("声音") {
                Picker("删除完成时", selection: $sound) {
                    ForEach(DeleteSound.allCases) { Text($0.title).tag($0) }
                }
                .onChange(of: sound) { _, new in
                    UserDefaults.standard.set(new.rawValue, forKey: DeleteSound.key)
                    new.preview()
                }
            }
            AgentAccessSection()
        }
        .formStyle(.grouped)
        .onAppear { refreshLoginItem() }
        // 去系统设置允许完切回来，提示马上消失
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refreshLoginItem() }
    }
}

private struct PermissionSettings: View {
    /// 上次查到的结果。@State 的初始值在这个视图每次重建时都会再算一遍（设置窗口刷新一次就重建一次），
    /// 所以不在那里直接问系统：第一次用到时查一次，之后在后台查完再更新
    @MainActor private static var known = (fullDisk: Permissions.hasFullDiskAccess, automation: Permissions.automation)
    @State private var fullDisk = Self.known.fullDisk
    @State private var automation = Self.known.automation
    @State private var notifications: Permissions.State?
    @State private var asking = false

    var body: some View {
        Form {
            Section {
                PermissionRow(
                    symbol: "internaldrive.fill", tint: .blue,
                    title: "查看所有文件夹",
                    detail: "系统里叫“完全磁盘访问权限”。没有它，微信、邮件这类应用藏在自己文件夹里的数据看不到：首页的大小会算不准，卸载时残留也会漏掉。Adieu 只在本机读取和统计，不上传。",
                    state: fullDisk ? .granted : .denied,
                    howTo: "点“打开系统设置”，在列表里找到 Adieu 把开关打开；列表里没有的话，点下面的“+”，选“应用程序 › Adieu”。打开后回到 Adieu 按 ⌘R 重新扫描。",
                    action: fullDisk ? nil : .init(title: "打开系统设置", run: openFullDisk))
                PermissionRow(
                    symbol: "power", tint: .pink,
                    title: "管理“登录时打开”的应用",
                    detail: "系统里叫“自动化 › 系统事件”。“开机与后台”页面要通过 macOS 自带的“系统事件”列出开机时自动打开的应用，你关掉哪个它才能帮你关。不会控制别的东西。",
                    state: automation,
                    howTo: automation == .denied
                        ? "之前点过“不允许”。点“打开系统设置”，在“自动化”里找到 Adieu，把下面的“System Events”打开。"
                        : "系统规定这项权限不能在系统设置里手动添加：要 Adieu 先问一次，系统才会弹窗，也才会在设置的“自动化”列表里出现。点“允许”，弹窗里选“好”。",
                    action: automationAction)
                PermissionRow(
                    symbol: "bell.badge.fill", tint: .red,
                    title: "通知",
                    detail: "只在自动规则帮你做了事、或者需要你看一眼时提醒，比如“下载里有 3 个安装包对应的应用已经装好了”。不开也能正常用，只是不会提醒。",
                    state: notifications ?? .notAsked,
                    howTo: notifications == .denied
                        ? "之前关掉了。点“打开系统设置”，在“通知”里找到 Adieu，打开“允许通知”。"
                        : "Adieu 还没向系统申请过，所以系统设置的通知列表里暂时找不到它。点“允许”，系统会弹窗问你。",
                    action: notificationAction)
                PermissionRow(
                    symbol: "key.fill", tint: .gray,
                    title: "管理员密码",
                    detail: "平时不需要。卸载 App Store 应用、系统目录里的输入法或失效后台配置时，系统会弹窗请求开机密码，Adieu 不接触密码。",
                    state: .granted, howTo: nil, action: nil, okText: "按需")
            } footer: {
                Text(asking ? "等你在系统弹窗里选择…" : "授权完回到这里，状态会自动刷新。")
            }
        }
        .formStyle(.grouped)
        .task { await refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await refresh() } }
    }

    private func openFullDisk() { NSWorkspace.shared.open(Permissions.fullDiskAccessSettings) }

    private var automationAction: PermissionRow.Action? {
        switch automation {
        case .granted: nil
        case .denied: .init(title: "打开系统设置") { NSWorkspace.shared.open(Permissions.automationSettings) }
        case .notAsked: .init(title: "允许", run: askAutomation)
        }
    }

    private var notificationAction: PermissionRow.Action? {
        switch notifications ?? .notAsked {
        case .granted: nil
        case .denied: .init(title: "打开系统设置") { NSWorkspace.shared.open(Permissions.notificationSettings) }
        case .notAsked: .init(title: "允许", run: askNotifications)
        }
    }

    private func askAutomation() {
        Task {
            asking = true
            automation = await Permissions.requestAutomation()
            Self.known.automation = automation
            asking = false
        }
    }

    private func askNotifications() {
        Task {
            _ = await Notifier.requestAuthorization()
            await refresh()
        }
    }

    private func refresh() async {
        let fullDiskNow = await blocking { Permissions.hasFullDiskAccess }
        let autoNow = await Permissions.checkAutomation()
        Self.known = (fullDisk: fullDiskNow, automation: autoNow)
        fullDisk = fullDiskNow
        automation = autoNow
        notifications = await Notifier.state()
    }
}

/// 一项权限：做什么用、现在什么状态、下一步怎么做
private struct PermissionRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String
    let state: Permissions.State
    let howTo: String?
    struct Action {
        let title: String
        let run: () -> Void
    }
    let action: Action?
    var okText = "已允许"

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            SymbolTile(symbol: symbol, tint: tint, size: 28)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(Copy.text(title)).fontWeight(.semibold)
                    Spacer()
                    switch state {
                    case .granted: Chip(text: okText, tint: .green)
                    case .denied: Chip(text: "没有开", tint: .orange)
                    case .notAsked: Chip(text: "还没开", tint: .orange)
                    }
                    if let action {
                        Button(action: action.run) { Text(Copy.text(action.title)) }.buttonStyle(.borderedProminent)
                    }
                }
                Text(Copy.text(detail)).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if state != .granted, let howTo {
                    Label(Copy.text(howTo), systemImage: "lightbulb").font(.callout).foregroundStyle(.secondary)
                        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.brand.opacity(0.07), in: .rect(cornerRadius: 8))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

private struct AboutView: View {
    @State private var checking = false

    var body: some View {
        VStack(spacing: 10) {
            AdieuLogo(size: 96)
            Text("Adieu").font(.title.bold())
            Text("好好告别，不留遗憾也不留残渣。").foregroundStyle(.secondary)
            Text("版本 \(UpdateCheck.currentVersion) · 只在本机运行，不需要账号")
                .font(.caption).foregroundStyle(.tertiary)
            Button(checking ? "正在检查…" : "检查更新") {
                checking = true
                Task {
                    await UpdatePrompt.manual()
                    checking = false
                }
            }
            .disabled(checking)
            Link("使用手册 ↗", destination: .adieuManual).padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 允许 Claude Code、Codex、Cursor 等通过 MCP 调用 Adieu
private struct AgentAccessSection: View {
    @Environment(AppModel.self) private var model
    @AppStorage(AgentTools.settingKey) private var enabled = false
    @State private var copied = false
    @State private var auditEntries: [AgentAuditEntry] = []
    @State private var showAudit = false
    @State private var skillTargets: [AdieuSkillInstaller.Target] = []
    @State private var selectedSkillAgents: Set<String> = []
    @State private var skillResult: String?

    private var helper: String { Bundle.main.bundleURL.appending(path: "Contents/MacOS/adieu-mcp").path }

    /// 发给任意 agent 的配置提示：让它按自己客户端的官方方式登记 adieu-mcp。用英文写，各家 agent 都读得懂
    private var prompt: String {
        let quoted = "'\(helper)'"
        return """
        Please add Adieu as an MCP server for yourself (the AI agent or app reading this).

        Adieu is a macOS disk cleaner. It ships a local stdio MCP server:
          command: \(helper)
          arguments: none
          environment variables: none
          server name to use: adieu

        1. Work out which MCP client you are, and register a stdio server named "adieu" with that command in your own official way, at user level so it works in every project. For example:
           - Claude Code: claude mcp add --scope user adieu -- \(quoted)
           - Codex CLI: codex mcp add adieu -- \(quoted)
           - Antigravity: ~/.gemini/config/mcp_config.json (under "mcpServers": {"adieu": {"command": "\(helper)", "args": []}})
           - Cursor: ~/.cursor/mcp.json
           - Claude Desktop: ~/Library/Application Support/Claude/claude_desktop_config.json
           - Anything else: your MCP settings or config file, with an entry like {"command": "\(helper)"}
        2. Also ensure the official "adieu" skill is installed in your user skills directory (Adieu can install it to ~/.agents/skills/adieu and link it for Codex, Claude Code, Antigravity, Kiro and DeepSeek Harness from Settings → General).
        3. If an "adieu" server already exists, update it rather than adding a second one. When editing a JSON config file, keep every other server and setting. Make a backup copy first.
        4. Check that it works: run
           printf '%s\\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"setup","version":"1"}}}' | \(quoted)
           It should print one JSON line whose result.serverInfo.name is "adieu". This check does not touch any files.
        5. Tell me what you changed, and whether you need to be restarted to load the new server.

        While setting up, do not call any Adieu tool that moves, renames or deletes files.
        """
    }

    var body: some View {
        Section {
            Toggle("允许 agent 连接", isOn: $enabled)
                .onChange(of: enabled) { _, _ in model.agent.apply() }
            if enabled {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("把这段提示发给你用的 agent（Claude Code、Codex、Cursor 等），它会自己把 Adieu 配置好。")
                            .font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button(copied ? String(localized: "已复制") : String(localized: "复制提示")) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(prompt, forType: .string)
                            copied = true
                        }
                    }
                    ScrollView {
                        Text(prompt).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                    }
                    .frame(height: 140)
                    .background(Color.primary.opacity(0.04), in: .rect(cornerRadius: 8))
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("官方 adieu Skill").font(.subheadline.weight(.semibold))
                            Text("自由勾选要接入的 agent，按三档安全协议调用 Adieu MCP。")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        let chosen = skillTargets.filter { selectedSkillAgents.contains($0.id) }
                        let allChosenUpToDate = !chosen.isEmpty && chosen.allSatisfy(\.upToDate)
                        Button(allChosenUpToDate ? String(localized: "已选均为最新") : String(localized: "安装 / 更新到已选（\(chosen.count)）")) {
                            let outcome = AdieuSkillInstaller.installAll(targets: chosen)
                            skillTargets = AdieuSkillInstaller.detect()
                            if outcome.failed.isEmpty {
                                skillResult = String(localized: "已安装或更新：\(outcome.installed.joined(separator: "、"))。")
                            } else {
                                skillResult = outcome.failed.map { "\($0.name)：\($0.reason)" }.joined(separator: "；")
                            }
                        }
                        .disabled(chosen.isEmpty)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(skillTargets) { t in
                            HStack(spacing: 8) {
                                Toggle(isOn: Binding(
                                    get: { selectedSkillAgents.contains(t.id) },
                                    set: { on in
                                        if on { selectedSkillAgents.insert(t.id) } else { selectedSkillAgents.remove(t.id) }
                                    }
                                )) {
                                    Text(t.name).font(.callout)
                                }
                                .toggleStyle(.checkbox)
                                if !t.detected {
                                    Text("未检测到目录").font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if t.upToDate {
                                    Label("已安装最新", systemImage: "checkmark.circle.fill")
                                        .font(.caption).foregroundStyle(.green)
                                } else if t.installed {
                                    Label("有更新", systemImage: "arrow.triangle.2.circlepath.circle")
                                        .font(.caption).foregroundStyle(.orange)
                                } else {
                                    Text("未安装").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .padding(10)
                    .background(Color.primary.opacity(0.03), in: .rect(cornerRadius: 8))
                    if let skillResult {
                        Text(skillResult).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .onAppear {
                    skillTargets = AdieuSkillInstaller.detect()
                    if selectedSkillAgents.isEmpty {
                        selectedSkillAgents = Set(skillTargets.filter(\.detected).map(\.id))
                    }
                }
                DisclosureGroup(isExpanded: $showAudit) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("只记录工具名、结果与目标路径，不记录文件内容（最多 300 条）。")
                                .font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Button("刷新") { auditEntries = AgentAuditStore.load() }
                            Button("清空") {
                                AgentAuditStore.clear()
                                auditEntries = []
                            }
                            .disabled(auditEntries.isEmpty)
                        }
                        if auditEntries.isEmpty {
                            Text("还没有 agent 调用记录。").font(.caption).foregroundStyle(.secondary)
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach(auditEntries.prefix(50)) { entry in
                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack {
                                                Text(entry.tool).font(.caption.monospaced().bold())
                                                Text(entry.outcome.rawValue).font(.caption2)
                                                    .foregroundStyle(entry.outcome == .failed || entry.outcome == .denied ? .red : .secondary)
                                                Spacer()
                                                Text(entry.date.formatted(.dateTime.month().day().hour().minute()))
                                                    .font(.caption2).foregroundStyle(.secondary)
                                            }
                                            if !entry.targetPaths.isEmpty {
                                                Text(entry.targetPaths.joined(separator: ", "))
                                                    .font(.caption2.monospaced()).foregroundStyle(.secondary)
                                                    .lineLimit(1).truncationMode(.middle)
                                            }
                                        }
                                        Divider()
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(maxHeight: 160)
                        }
                    }
                    .padding(.top, 4)
                } label: {
                    Text("Agent 调用记录（\(auditEntries.count) 条）")
                }
                .onAppear { auditEntries = AgentAuditStore.load() }
                .onChange(of: showAudit) { _, open in if open { auditEntries = AgentAuditStore.load() } }
            }
        } header: {
            Text("Agent（MCP）")
        } footer: {
            Text("打开后，Claude Code、Codex、Cursor 等可以通过 MCP 让 Adieu 扫描、整理和清理。查看直接可以；移动、改名等改动要 agent 先给你看预览再执行；删除时 Adieu 会弹出清单，必须你亲手点“删除”。只有你这个用户账号能连。")
        }
    }
}
