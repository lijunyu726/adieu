<div align="center">

<img src="docs/images/icon.png" width="128" alt="Adieu 图标：一朵正在飘散的蒲公英">

# Adieu

**好好告别。**

给 Mac 里不再需要的东西，一次体面的告别。<br>
卸载应用连同它留下的缓存、容器与后台服务，每一项都标明来由。

<br>

<a href="https://github.com/lijunyu726/adieu/releases"><img src="docs/images/download.svg" width="240" alt="前往 Releases 下载"></a>

<sub>免费开源（MIT） · macOS 26 · Apple 芯片 · 8 种界面语言 · <a href="https://adieu.lijunyu.com.cn">官网</a> · <a href="https://adieu.lijunyu.com.cn/manual/">使用手册</a> · <a href="#english-overview">English</a></sub>

<br><br>

[动态演示](#动态演示) · [核心场景](#核心场景) · [更多能力](#更多能力) · [MCP 与 Agent](#让-agent-调用-adieumcp) · [安装与安全](#安装与升级) · [从源码构建](#从源码构建)

<br>

<img src="docs/media/adieu-hero.webp" width="100%" alt="Adieu 概览主界面：磁盘占用分布、应用数据细分、今日建议与存储日记">

</div>

<br>

把应用拖进废纸篓，只删掉了程序本身。缓存、容器数据、后台启动项还留在资源库里；装完没删的安装包、旧录屏、编译缓存和 Git worktree，也在一点点占满磁盘。Adieu 用原生 SwiftUI 编写，把这些占空间的东西按来历拆开，让你看清每一项再动手。

| 免费、开源 | 仅检查更新时联网 | 先说清楚，再删 | 删就删干净 |
|:--|:--|:--|:--|
| 无订阅、无内购、无广告 | 扫描与清理均在本机完成，不收集数据 | 每项标明匹配依据，拿不准的不显示 | 直接永久删除，不进废纸篓 |

## English overview

Adieu is a free, MIT-licensed macOS uninstaller and disk cleanup app built with SwiftUI. It runs on **macOS 26 with Apple silicon** (official release DMGs are arm64-only) and includes 8 built-in interface languages (Simplified/Traditional Chinese, English, Japanese, Korean, Spanish, French, and German; switchable in Settings with a relaunch).

- **Apps & leftovers**: Lists app bundles alongside their containers (including UUID sandbox metadata resolution), group containers, caches, logs, user LaunchAgents, and strictly scoped English-name folders, while marking why each item belongs to the app. Uninstalling also removes matching login items and optionally runs a read-only check for leftover references in 7 shell/agent config files. App-folder changes auto-refresh the list via FSEvents. Leftover scanning only lists items whose app is confirmed gone.
- **Files, iCloud Drive & Mover**: Reviews installers/archives, photos & videos, large files (≥50 MB), and stale files (≥180 days), while skipping `.photoslibrary` and app-managed media libraries. Includes folder/reclaimable views for iCloud Drive (regular files and packages) and a dual-pane Mover for local folders, iCloud Drive, and external drives with cross-volume verification and undo.
- **Developer space & MCP**: Cleans rebuildable caches across Docker, Homebrew, Xcode (per-item selection), Node.js, Python, Conda, Go, Rust, Flutter/Dart, Maven/Gradle, Deno, Composer, IDEs, Web testing browsers, and AI/MCP tools, without touching SDKs, local models, Xcode Archives, or Docker volumes. Also manages Git worktrees (Apple Git ≥ 2.50), user-level Agent skills (Codex, Claude Code, DeepSeek Harness, Kiro, Antigravity), and an optional local Unix-socket MCP server (31 tools, audit log, and official `adieu` Skill installer).

Adieu only contacts GitHub Releases when checking for updates (on launch and every 24 hours, or manually in Settings → About); when a newer release is available, it asks before downloading, verifying, and replacing itself.

[Download from GitHub Releases](https://github.com/lijunyu726/adieu/releases) · [Website](https://adieu.lijunyu.com.cn) · [User manual (Chinese)](https://adieu.lijunyu.com.cn/manual/)

**Deletion is permanent: items do not go to the Trash.** High-risk actions always show a confirmation dialog and most other deletions confirm by default, except menu bar quick actions and removing broken background items which run immediately, and optional auto-cleanup rules if you explicitly enable them. Adieu is not Apple-notarized, so macOS may require allowing it in System Settings → Privacy & Security on first launch. Official builds since 0.1.14 are re-signed with the same self-signed certificate so permissions normally persist across updates (upgrading from 0.1.13 or earlier, or building locally with ad-hoc signing, may require re-granting permissions).

---

## 动态演示

<div align="center">
  <a href="docs/media/adieu-demo.mp4">
    <img src="docs/media/adieu-demo.webp" width="920" alt="Adieu 演示动画：概览空间分布、系统数据拆解、应用关联文件与证据标注、勾选范围与个人数据提示、应用残留及开发工具缓存" />
  </a>
  <br />
  <sub>概览与空间分布 → 展开系统细分 → 已安装应用与关联文件来由 → 勾选范围与个人数据提示 → 应用残留 → 开发缓存与安全边界 → 回到概览</sub>
  <br />
  <sub><a href="docs/media/adieu-demo.mp4">查看 1280×820 H.264 静音视频（adieu-demo.mp4）</a> · 静态备选：<a href="docs/media/adieu-hero.webp">概览首图</a> · 另有 <a href="https://github.com/user-attachments/assets/0852fe93-0a46-440b-9b32-ae43faf6a4bd">早期宣传短片</a></sub>
  <br />
  <sub>说明：以上演示基于当前版本独立示例模式（<code>-AdieuSample YES</code>）单窗口静帧按步骤合成，不含任何真实本机数据，非连续屏幕录像。</sub>
</div>

---

## 核心场景

### 卸载应用，每项都标明来由

在「应用 → 已安装」里选一个应用，主程序、沙盒容器（含读取元数据识别的 UUID 容器）、共享容器、缓存和用户级后台启动项会一起列出来。匹配依据来自主包与内置扩展/辅助程序的 Bundle ID、签名声明的共享组，以及严格限定条件下的应用包英文同名目录；其他应用共用的数据默认不勾选，沙盒数据、应用支持文件和共享容器会按个人数据醒目标出。

只想清掉体积庞大的缓存或历史数据时，可以直接点「只清理数据」。彻底卸载后，Adieu 会顺带移除指向该应用的登录项，并默认对 7 个常见 Shell / Agent 配置文件做只读残留引用检查（只列文件与行号，不展示内容，可在「设置 → 安全」关闭）。应用文件夹里装进、删掉或改名应用后，列表会自动刷新并同步重扫残留。

<p align="center">
  <img src="docs/media/scene-uninstall-showcase.webp" width="100%" alt="Adieu 卸载应用对照图：左侧展示 Docker 关联文件与绿色证据标签，右侧展示微信聊天记录个人数据提示与只清理数据入口" />
</p>

### 把“系统数据”和卸载残留拆明白

系统设置里常常把几十 GB 笼统归进“系统数据”。概览页把「macOS 系统与其他」拆成系统卷、启动与恢复、待装系统更新、交换文件、睡眠镜像、系统素材、系统日志、临时文件、本地快照和应用签名副本（如 Chrome 被强退后留下的 `*.code_sign_clone`）；下方「这些大户在别处处理」单独列出 0.5 GB 以上的 iPhone/iPad 备份、照片图库、Docker 虚拟磁盘、邮件、信息附件与 GarageBand / Logic 素材，给出具体去处而不在 Adieu 里硬删。两块合在一起按 **稳妥 / 看一眼 / 别手删** 标明处理分级。若因 APFS 共用存储或系统可清除空间导致各分类相加大于总已用空间，系统一项会按实测系统项目显示并给出说明。

「应用 → 残留文件」只列“应用已经不在了”这一组。扫描只认标识符，自动跳过受 SIP 或系统保护的目录；最近 30 天仍有改动的项目会列出，但默认不勾选。

<p align="center">
  <img src="docs/media/scene-system-leftovers-showcase.webp" width="100%" alt="Adieu 系统空间与残留文件对照图：左侧展示概览页展开的 macOS 系统各细分项，右侧展示已卸载应用的残留文件清单" />
</p>

### 开发者空间与 Git worktree，只清可重建项

开发工具只清删掉后能自动重新下载或生成的缓存，清理命令或待删目录原样展示：

- **开发缓存**：覆盖 Docker、Homebrew、Xcode（支持按子项勾选 DerivedData、真机调试符号、模拟器缓存、SwiftPM 缓存、CocoaPods 缓存及 `xcrun simctl delete unavailable` 不可用旧模拟器）、Node.js（npm / pnpm / yarn / bun / node-gyp）、Python（uv / pip，pipx 工具环境只看不清）、Conda（检测到 `conda` 命令时才执行官方清理）、Go、Rust、Flutter / Dart、Maven / Gradle、Deno、Composer、VS Code / Cursor / Windsurf、JetBrains、Playwright / Puppeteer / Cypress / Electron，以及 **AI 开发工具与 MCP**（Playwright MCP、Chrome DevTools MCP、Codex 桌面纯缓存与不再被指向的 Claude Code 旧版本，清理前检测运行中进程占用，保留登录态与会话历史）。
- **只展示不清理**：SDK、本地 AI 模型（Hugging Face / Ollama / LM Studio / ComfyUI）、工具链、Xcode 归档与可用模拟器、OrbStack / Colima 虚拟磁盘，以及列入“永不执行”的 `docker volume prune`。
- **Git worktree**：按项目列出分支、路径、占用与状态。已合并且工作区干净的显示蓝色「安全移除」；未提交、未合并、锁定、游离 HEAD、Git 操作未结束、含子模块或跳过状态检查文件的显示红色「强制移除」（悬停该行显示），确认后执行展示的 Git 命令。主工作区、主分支、包含其他工作区、缺失目录、状态无法确认或 Git 版本低于要求的项目均保留。**移除会直接删除整个工作区目录（含 Git 忽略文件），强制移除还会丢失未提交改动，游离 HEAD 的独有提交也可能丢失**；Git 分支本身保留。要求系统自带的 Apple Git 不低于 2.50（已实测 2.50.1、2.54.0），更低版本仅展示。项目列表缓存于本机，超过 5 分钟后台刷新，也可手动「重新统计」。

<p align="center">
  <img src="docs/media/scene-devtools-showcase.webp" width="100%" alt="Adieu 开发工具对照图：左侧展示 Docker 缓存清理命令与永不执行数据卷提示，右侧展示 Git worktree 安全移除与状态列表" />
</p>

---

## 更多能力

### Agent 技能（开发工具 → Agent 技能）

管理本机用户级技能，支持 **Codex、Claude Code、DeepSeek Harness、Kiro、Antigravity** 五个客户端。选中技能后可分别启用、停用，或一键「全部停用」与「恢复启用」。

- **调用方式（Codex / Claude Code / DeepSeek Harness）**：可切换为「仅点名调用」（Codex 用 `$技能名`，Claude Code 与 DeepSeek Harness 用 `/技能名`）。Claude Code 写入 `~/.claude/settings.json` 的 `skillOverrides`（官方设置，不改技能文件）；Codex 写 `agents/openai.yaml`；DeepSeek Harness 写 `SKILL.md` frontmatter。改回自动时删除对应字段。指向外部目录（如个人 Git 仓库）的软链接技能，Codex 和 DeepSeek Harness 不在 Adieu 里改源文件。Kiro 与 Antigravity 目前仅支持发现、启停与卸载，不修改调用方式。
- **共享、停用与卸载**：为新客户端启用时复制文件；原技能本身是软链接的，在新位置同样建链接指向同一源目录。停用后的技能移到对应配置目录的 `adieu-disabled-skills`（同名多版本分开保留，恢复时优先最近一份）。点「卸载技能」会列出全部启用项和停用备份，确认后永久删除，软链接只删链接本身，结果记入「最近」。
- **扫描路径与环境变量**：扫描 `~/.agents/skills`、`~/.codex/skills`、`~/.claude/skills`、`~/.dsh/skills`、`~/.kiro/skills`、`~/.gemini/config/skills`，并识别 Adieu 进程环境中的 `CODEX_HOME`、`CLAUDE_CONFIG_DIR`、`DSH_HOME`、`DSH_AGENTS_HOME`、`KIRO_HOME`、`ANTIGRAVITY_CONFIG_DIR`。项目级、插件与内置技能由各客户端自行管理。

### 个人文件、iCloud Drive 与双栏搬家

- **四类文件页**（安装包与压缩包、图片与视频、大文件、久未打开）：扫描桌面、文稿、下载、影片、音乐、图片六个目录（安装包与压缩包限前三者；大文件 ≥ 50 MB；久未打开 ≥ 50 MB 且 180 天未动），自动跳过 `.photoslibrary` 以及剪映、CapCut、iMovie、Final Cut 备份、音乐/GarageBand 等 9 个应用自管目录。悬停即预览，整行点击或拖动连选，顶部有一键建议勾选（图片与视频页不提供自动建议）。支持空格快速查看、↑↓ 切换、回车勾选、⌘A 全选/取消、`esc` 清空、`⌘⌫` 删除（必确认）以及「逐个看」模式（`→` 标为待删，看完统一确认）。
- **iCloud Drive**（文件 → iCloud Drive）：扫描当前用户 iCloud Drive 里的普通文件与包文件（如 Pages / Keynote 文档包）。顶部支持切换「按文件夹」与「可回收大户」视图，展示总本机占用与各级文件夹聚合占用，支持排序、全盘搜索、新建文件夹、单文件重命名、批量移动、右键「在访达中显示」以及文件夹右键批量移除本机下载。云端占位文件可参与整理；移动或改名遇到同名项目会跳过该项、不覆盖原文件并报告冲突。对已同步且系统标为可回收的文件执行「移除下载」后，云端副本仍保留并可重新下载。
- **双栏搬家**（文件 → 搬家）：左右两栏任选本机主目录、iCloud Drive 或外接硬盘，支持移动、复制、新建文件夹、单个及批量加前后缀改名、搜索、拖拽、☆ 收藏常用位置（外接盘未挂载时变灰）与直接删除（`⌘⌫`，必弹绝对路径确认框并记入全应用「最近」）。同盘移动瞬时完成，APFS 同盘复制优先 `clonefile`；跨盘移动先复制到临时名，核对文件数、字节数、链接数与文件夹数后再改正式名并删原件（可选逐字节核对），中断后下次提示清理半成品。重名可选两份都留、跳过或替换（直接删旧件，需再确认）。出发前校验 NTFS 只读、FAT32 4 GB 单文件限制与 FAT32/exFAT 非法字符，支持部分跳过并列出深层路径原因；仅在复制或移出 iCloud Drive 时跳过未下载占位文件。搬家/复制/改名/新建文件夹可在**搬家页右上角的「最近」**撤销（最多保留最近 50 次；撤销前核对文件身份，被动过的文件或已放入内容的文件夹不会撤销）。

### 开机与后台、存储日记、菜单栏与桌面小组件

- **开机与后台**：管理「登录时打开」的开关、添加与移除（含已删应用残留的失效登录项）。其他软件的后台服务仅对“程序已不存在”的项提供清理，仍在使用的折叠只读展示。软件在自身设置里登记的开机启动（系统后台任务账本 `sfltool dumpbtm`）因会触发管理员授权框，默认不自动读取；点击页面底部「读取」后缓存展示，如需关闭可跳转到系统设置。
- **概览工具与自动规则**：支持按目标体积分层挑选的「腾出空间」、概览页「清空废纸篓…」（确认后永久删除启动盘当前用户 `~/.Trash`）、删后 2 秒自动核对真实释放量（若实际少于预期会提示本地快照、APFS 克隆或占用进程原因）。存储日记按自然日保留最后一次扫描快照（最多 60 天，至少 2 天生成周变化），支持「较上次扫描变化」对比。自动规则仅在 Adieu 运行期间按小时检查（无常驻后台守护进程），6 条规则中默认只开 2 条提醒，涉及清理或归档的规则默认关闭，需手动开启。
- **菜单栏与桌面小组件**：菜单栏可选在图标旁显示剩余空间（低于 10% 加 `!`），面板里可直接执行开发缓存清理、已装安装包删除和启动副本删掉。桌面小组件提供小、中、大三种尺寸（沙盒只读 `~/Library/Application Support/Adieu/widget.json`）：剩余空间每 30 分钟实时读取 `/` 更新，分类分布与清理建议来自上次扫描结果，点击小组件通过 `adieu://open` 唤起主窗口。
- **8 种界面语言**：简体中文、繁体中文、English、日本語、한국어、Español、Français、Deutsch，可在「设置 → 通用 → 语言」切换（需重启生效；简中、繁中与英文完整覆盖，其余 5 种少量近期新增文案会回退默认语言）。

---

## 让 Agent 调用 Adieu（MCP）

在「设置 → 通用」打开 **允许 agent 连接**（默认关闭）后，可点击「复制提示」发给任意支持 MCP 的客户端（Claude Code、Codex、Antigravity、Cursor、Claude Desktop 等），让它自行登记并自检，也可以手动注册。例如在 Claude Code 中：

```bash
claude mcp add --scope user adieu -- /Applications/Adieu.app/Contents/MacOS/adieu-mcp
```

同页还内置 **官方 `adieu` Skill 安装器**（可选）：列出 Codex、Claude Code、Antigravity、Kiro、DeepSeek Harness 五个客户端，默认预选本机已检测到的客户端并支持自由勾选，写入 `~/.agents/skills/adieu/SKILL.md` 后软链到所选客户端。

已开启开关且非示例模式时，Adieu 未运行也可在 Agent 首次调用时于后台自动拉起。31 个 MCP 工具按风险分三档：

1. **查看（17 个只读）**：`disk_overview`、`list_apps`、`app_detail`、`scan_leftovers`、`scan_files`、`dev_spaces`（只读查看，不直接替你跑开发清理命令）、`launch_items`、`list_volumes`、`list_dir`、`search_files`、`agent_skills`、`cloud_drive`、`recent_moves`、`rescan`、`diary`、`history`、`agent_audit`。支持冷启动等待并返回 `scan_meta`（标识扫描是否完成与权限是否受限）。
2. **改动（7 个）**：`move`、`copy`、`rename`、`create_folder`、`set_login_item`、`set_skill`（支持 5 个客户端）、`undo`。首次调用只返回预览和 10 分钟有效的确认编号，携带相同参数和编号再次调用前会重新核对预览，文件有变化则拒绝执行并给出新预览。
3. **删除（7 个及高危升级项）**：`uninstall_app`、`clean_app_data`、`delete_items`、`empty_trash`、`remove_cloud_download`（移除本机下载，云端保留）、`remove_worktree`、`uninstall_skill`，以及会替换同名项的 `move` / `copy` 和会删除新建/复制结果的 `undo`。除预览与确认编号外，执行前 **必须在 Adieu 窗口弹出的清单里由你亲手点击“删除”**，Agent 无法代点；取消或 10 分钟未处理即放弃。输入法与正在运行的应用不允许通过 MCP 卸载。

通信只走本机 Unix 套接字（`~/Library/Application Support/Adieu/agent.sock`，权限 `0600`，通过 `getpeereid` 校验同用户，不开网络端口）。每次调用记入本地审计日志 `agent-audit.json`（`0600`，最多 300 条，仅记录工具、结果与目标路径，不记文件内容），可在设置页随时查看或清空。

详细图文步骤见 **[使用手册](https://adieu.lijunyu.com.cn/manual/)**，软件内按 `⌘?` 或点侧边栏底部 `?` 也可直达。

---

## 安装与升级

1. 前往 [GitHub Releases](https://github.com/lijunyu726/adieu/releases) 下载 `Adieu-版本号.dmg`，将 Adieu 拖入「应用程序」文件夹（直接从挂载的 DMG 盘运行时不支持原地自更新）。
2. 首次打开若被系统拦截（尚未经 Apple 公证），请到 **系统设置 › 隐私与安全性** 点击 **仍要打开**。

Adieu 仅在 GitHub Releases 分发，目前不提供 Mac App Store 或 Homebrew 安装。程序启动时和常驻每 24 小时检查一次 GitHub Releases，也可在「设置 → 关于」手动检查；确认更新后自动下载并核对 Bundle ID 与版本号，备份替换并重启，替换失败时自动回滚回旧版。

自 0.1.14 起，官方安装包使用同一张自签证书重签，版本升级后完全磁盘访问与自动化权限通常无需重新允许（从 0.1.13 及更早版本升级、更换签名证书或本地临时签名编译仍需重授；登录自启项升级后也可能需在系统设置重新允许）。

> [!WARNING]
> **删除边界与恢复限制**：Adieu 的所有删除均为**直接永久删除，不进废纸篓，无法通过废纸篓恢复**（「最近」里的“放回原处”仅兼容早期旧版留在废纸篓的旧记录）。
> - **始终弹窗确认**：卸载应用、清空废纸篓、搬家删除与替换、开发缓存与 worktree 清理、卸载技能、移除 iCloud 下载、腾出空间执行、文件页 `⌘⌫` 与「逐个看」、概览删签名副本、MCP 三档删除。
> - **默认确认（可在「设置 → 安全」关闭）**：文件列表/预览删除、残留文件删除、应用「只清理数据」。
> - **点击即执行**：菜单栏面板里的当场清理/删除/删掉操作、开机与后台页清理已失效后台程序；手动开启自动清理规则后也会按计划静默执行。

**默认保护名单与安全护栏**：默认双向保护 `~/.ssh`、`~/.gnupg`、`~/Library/Keychains`、`~/Library/Mobile Documents`、`~/Pictures/Photos Library.photoslibrary`（可在「设置 → 安全」增删或恢复默认）。删除路径须通过白名单深度限制、大小写与 NFC/NFD 归一化保护检查、祖先非软链防穿越校验，并在删除前做 `fileIdentity` 二次核验。

<details>
<summary><b>权限说明</b></summary>

<br>

| 权限 | 触发方式 | 用途 |
|---|---|---|
| 完全磁盘访问权限 | 推荐授予 | 读取其他应用容器与废纸篓。未授予时应用数据统计会偏小并被归入“系统与其他”，残留也会遗漏；授权后按 `⌘R` 重新扫描 |
| 自动化（System Events） | 按需 | 读取和移除「登录时打开」项目 |
| 通知 | 开启提醒规则时 | 发送自动规则提醒 |
| 管理员密码 | 按需 | 删除归属 root 的 App Store 应用或 `/Library` 下失效后台 plist / 输入法；通过系统授权框输入，不支持 Touch ID，Adieu 不接触密码 |
| 其他按需系统授权 | 手动触发 | 在开机与后台页点「读取」软件自设开机启动会触发 `sfltool dumpbtm` 授权；在搬家页访问外接硬盘时可能需要允许「文件与文件夹 → 可移除宗卷」 |

</details>

<details>
<summary><b>已知限制与未实现项</b></summary>

<br>

- **系统级后台程序**：`/Library/LaunchAgents` 与 `/Library/LaunchDaemons` 仅在目标程序已不存在时清理单个 plist。
- **Docker**：Docker 未运行时无法统计和清理。
- **运行中的应用**：卸载确认框会提示应用仍在运行，提供「取消」和「强制退出并卸载」；「只清理数据」会提示应用未退出。强制退出会丢失未保存内容，如需保存请先取消并自行退出。
- **第三方输入法**：`/Library/Input Methods` 与 `~/Library/Input Methods` 列在已安装应用中，卸载前先停用；装在 `/Library` 下的需管理员密码，删除后需注销或重启一次输入法菜单才会彻底移除。
- **应用数据与残留匹配边界**：卸载按主包及包内扩展/辅助程序 Bundle ID、声明的共享组匹配，同时在 `Application Support`、`Caches`、`HTTPStorages`、`Logs` 中按应用包英文名精确匹配（含去空格、换 `-`/`_`、去 Beta 等版本后缀，限纯 ASCII 且 ≥ 5 字符、排除通用词及与其他已装应用重名），标记“按名字找到”并默认勾选；残留扫描仍只认标识符，同开发者或仅按名字匹配的残留不列出。
- **签名与分发现状**：尚未实现 Apple 公证、Mac App Store 分发与 Homebrew Cask；本地 Xcode 直接编译使用临时签名，每次重编后系统可能重新询问权限；管理员提权授权框不支持 Touch ID。
- **明确不做**：废纸篓回滚开关、内置 AI 聊天、重复文件、深色模式、常驻后台守护进程。

</details>

---

## 从源码构建

<details>
<summary><b>展开查看构建、调试参数、测试脚本与目录结构</b></summary>

<br>

需要支持 macOS 26 SDK 与 Swift 6 的 Xcode（已在 Xcode 27.3 验证）和 [XcodeGen](https://github.com/yonaskolb/XcodeGen)：

```bash
brew install xcodegen
xcodegen generate              # 新增或删除 Swift 文件后重新生成
xcodebuild -project Adieu.xcodeproj -scheme Adieu -configuration Debug \
  -derivedDataPath scratch/DerivedData build
open scratch/DerivedData/Build/Products/Debug/Adieu.app
```

### 调试与截图启动参数

macOS 会自动将命令行参数读入 UserDefaults：

```bash
# 跳过欢迎页、直接打开指定页面并使用示例数据（示例模式下不扫描、不联网、不改真实文件）
open -n scratch/DerivedData/Build/Products/Debug/Adieu.app --args \
  -didOnboard YES -AdieuSection apps -AdieuSample YES
```

- 导航与视图：`-AdieuSection <AppSection>`（全部 11 个入口见 `Adieu/App/RootView.swift`）、`-AdieuExpand <categoryId>`（概览页展开某分类，如 `system`）、`-AdieuSheet goal|history|diary|menuBar|onboarding`、`-AdieuFileMode grid|list|cards`、`-AdieuWorktrees YES|NO`、`-AdieuAgentSkills YES`、`-AdieuSettingsTab safety|rules|general|permissions|about`。
- 应用与调试：`-AdieuSearch <名称>`（预填应用搜索，常配合 `-AdieuUninstall YES` 打开指定应用卸载确认）、`-AdieuLaunchHidden YES`（模拟登录后台静默启动）、`-AdieuUpdatePreview YES`（预览更新进度条，不下载不替换）、`-AdieuHangLog YES`（主线程阻塞 >100 ms 诊断日志）、`-agentAccess YES`（本地测试开启 MCP socket）。

### 命令行验证测试

所有测试均在 `scratch/` 内创建临时环境，不卸载真实应用、不清理真实缓存：

- `scripts/test-trash-service.sh`：保护名单大小写/NFC-NFD 归一化、双向保护、深度边界、祖先软链穿越与 SIP/不可变标记校验。
- `scripts/test-app-scanner.sh`：应用组件、共享组、脚本目录与残留归属校验。
- `scripts/test-agent-skills.sh`：5 个 Agent 客户端的技能发现、启停、调用策略、软链保护与卸载校验。
- `scripts/test-file-mover.sh`：同盘/跨盘移动、核对、取消、重名策略、逐字节核对、FAT32 限制、批量改名与撤销（临时挂载两个 40 MB 磁盘映像并在测后卸载）。
- `scripts/test-worktrees.sh`：Git worktree 扫描、移除与缓存/扫描竞态（同时运行 `Tests/WorktreeTests.swift` 与 `Tests/WorktreeCacheTests.swift`）。
- `scripts/test-worktree-model.sh`：删除后文件分类、侧边栏计数、建议与扫描竞态校验。

### 打包安装包

需要 [uv](https://docs.astral.sh/uv/)（通过固定版本 `dmgbuild==1.6.5` 排版安装窗口）。脚本仅构建 `arm64`（非 Universal）；若本机钥匙串存在 `"Adieu Self Signing"` 证书则依次重签小组件、`adieu-mcp` 与主程序，找不到时回退临时签名：

```bash
scripts/make-dmg.sh            # Release 编译，输出 scratch/Adieu-<版本>.dmg
```

### 技术栈与目录结构

SwiftUI + Swift 6，最低 macOS 26，WidgetKit 桌面小组件；工程由 XcodeGen 从 `project.yml` 生成（`Adieu.xcodeproj/` 不进仓库）；主程序不开沙盒（卸载需读写 `~/Library` 与 `/Applications`），桌面小组件独立开沙盒；无第三方 Swift 依赖，仅在检查更新时访问 GitHub Releases。

```text
project.yml            XcodeGen 工程配置
Adieu/App/             入口、导航、全局状态、自动更新、文件夹监听与多语言
Adieu/Design/          共享界面组件与主题样式
Adieu/Data/            数据模型、示例数据、建议规则与腾出空间算法
Adieu/Scan/            只读扫描（磁盘、应用、残留、文件、后台项、开发工具、worktree、技能、iCloud、配置引用）
Adieu/Actions/         文件改动与安全护栏（永久删除、搬家、iCloud、worktree、技能设置、历史、日记、规则、权限）
Adieu/Agent/           MCP 本机 socket 服务、31 个工具实现、删除确认弹窗、审计日志与官方 Skill 安装器
Adieu/Features/        各功能页面与设置窗口
Adieu/AppIcon.icon/    应用图标（Icon Composer 格式）
AdieuMCP/              打包进 Contents/MacOS/adieu-mcp 的 stdio MCP 转发进程
AgentShared/           主程序与 adieu-mcp 共用的工具清单与 socket 路径定义
AdieuWidget/           桌面小组件（小、中、大三种尺寸）
Shared/                主程序与小组件共用的数据快照结构
Tests/                 7 个命令行测试源文件
scripts/               打包脚本、安装窗口素材与 6 个验证脚本
docs/adieu-skill/      官方 adieu Skill 规范文档
docs/media/            README 首图、三组场景对照图与静音演示视频/动图
docs/images/           图标、下载按钮与早期示例截图素材
```

</details>

## 许可

[MIT](LICENSE) © 2026 李俊宇
