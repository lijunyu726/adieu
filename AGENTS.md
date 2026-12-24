# AGENTS.md

给智能体的项目约束。用途与构建方式见 README.md。

> **核心红线速查（不可违背，详则见下文与历史决策）**
> - **删除策略**：一律走 `TrashService.delete` 直接永久删除、不进废纸篓，不做“废纸篓回滚开关”；`check` 含白名单、大小写/NFC-NFD 双向保护名单、祖先非软链校验、`fileIdentity` 二次核验；MCP 删除必须经 `AgentConfirmView` 由用户亲手点击“删除”。
> - **克制边界**：只清可自动重建的缓存与明确有证据的项；SDK、AI 模型、工具链、Xcode Archives、Docker 数据卷只展示不清理；未验证版本的工具不提供一键清理。
> - **明确不做/禁止加回**：内置 AI 聊天、`⌘K`、快捷指令、重复文件、深色模式、首页方块图/环形图、常驻后台守护进程（Sentinel）、通用二进制瘦身、PKG BOM 系统级卸载。
> - **测试与构建**：`DerivedData` 必须放在 `scratch/`；新增/删除 Swift 文件后必须 `xcodegen generate`；修改核心逻辑需跑通 `scripts/test-*.sh`（含 `test-trash-service.sh`、`test-app-scanner.sh`、`test-agent-skills.sh`、`test-file-mover.sh`、`test-worktrees.sh`）。

## 沟通

- 和用户沟通一律用简体中文，包括进度短句、总结和提问；代码标识符、命令、路径保持原样
- 用户反馈过多次会话里不知不觉换成英文，写长篇总结时尤其要留意

## 技术约束

- SwiftUI + Swift 6，最低 macOS 26；不引入第三方 Swift 依赖，除非有明确理由
- 工程文件由 XcodeGen 生成：改结构改 `project.yml`，不要手改 `Adieu.xcodeproj`；新增或删除 Swift 文件后必须 `xcodegen generate`
- 不开沙盒、不开 Hardened Runtime（ad-hoc 签名，本地开发用）；将来分发需要开发者账号签名与公证

## 目录规范

- 页面放 `Adieu/Features/`，一页一个文件；跨页面复用的组件放 `Adieu/Design/Components.swift`
- 侧边栏入口由 `AppSection` 定义，面板由 `AppSheet` 定义（都在 `RootView.swift`）。四个文件类入口共用 `FileCategoryView`，数据在 `Sample.fileCategories`；新增一类文件只加数据和一个 `AppSection` case，不新建页面
- 数据模型放 `Adieu/Data/Models.swift`；示例数据只放 `SampleData.swift`，用于预览和 `-AdieuSample YES` 演示模式
- 真实数据读取放 `Adieu/Scan/`，只读；会改动文件的操作放 `Adieu/Actions/`。结果挂在 `AppModel`，页面不直接调用扫描函数。扫描函数不依赖界面，可以单独用 `swiftc -swift-version 6` 连同 `Models.swift`、`SampleData.swift` 编译成命令行程序验证
- 构建产物、截图放 `scratch/`（已在 .gitignore）

## 验证方式

- 编译：`xcodebuild ... -derivedDataPath scratch/DerivedData build`，要求零 error、零 warning
- 界面：用 `-didOnboard YES -AdieuSection <页面>` 启动（概览页加 `-AdieuExpand <类别 id>` 展开某一类，如 `system`），再用 `screencapture -l <窗口ID>` 截图检查；连续截图时必须等上一个进程完全退出，否则会截到旧窗口；从终端启动的窗口可能不在屏幕上（取不到窗口 ID），先用 System Events 把进程设为前台
- 截图用启动参数（调试与截图用，正常启动不受影响，界面上没有入口）：`-AdieuFileMode grid|list|cards` 文件页直接进某种查看方式（该页没有这种方式时忽略）；`-AdieuUninstall YES` 应用程序页直接打开第一个应用的卸载确认（加 `-AdieuSearch <名字>` 先搜好，就是这个应用）；`-AdieuSettingsTab safety|rules|general|permissions|about` 设置停在某一页；`-AdieuSheet menuBar|onboarding` 把菜单栏面板、欢迎页放在主窗口右边显示（`AppSheet.isPreview`，不走 sheet）；`-AdieuUpdatePreview YES` 只弹出更新进度条，不下载、不替换。官网手册（adieu-site 的 `website/manual/`）的图都这样截：`open -n -g <Debug 版> --args -didOnboard YES -AdieuSample YES …`，只 kill 自己开的那个 PID，不动 /Applications 里正在用的 Adieu
- 后台截图的坑：`CGEventPostToPid` 发的按键能送到后台实例（鼠标点击不行，后台窗口不响应）；窗口上挂着 sheet 或 alert 时 `screencapture -o -l` 一直截不到、不带 `-o` 也时好时坏，要先给该 PID 发几次 Shift 和鼠标移动唤醒，再不带 `-o` 截、按 alpha 裁掉阴影，必要时重开实例；启动时弹出的欢迎页 sheet 始终截不到，所以有了 `-AdieuSheet onboarding`。ScreenCaptureKit 截单窗口报 -3811，不可用
- 卡顿：`-AdieuHangLog YES` 让后台每 20 毫秒问一次主线程，接住超过 100 毫秒就往标准错误写“主线程停了 N ms”，并在扫描结束时写时间点（`HangLog.mark`）。配合 `-AdieuLaunchHidden YES` 从终端直接跑可执行文件（继承终端的完全磁盘访问），等到“扫描全部完成”再 kill 自己的 PID。2026-10-31 实测本机：改动前扫描中主线程停 0.3 / 2.8 / 1.6 秒，改动后扫描中不再停（启动瞬间偶尔 0.2 秒，改动前也有）
- **DerivedData 必须放在 `scratch/`（外置盘 S690）**：开发机系统盘只剩个位数 GB，默认的 `~/Library/Developer/Xcode/DerivedData` 会把系统盘挤满

## 安全边界（不可放松）

1. 所有删除都经过 `TrashService.delete`，**按用户要求一律直接删除**（卸载、文件、残留、开发缓存都不进废纸篓、不能放回，“最近”里只留记录）；删除前的确认（设置“删除前总是再确认一次”，默认开）是唯一的后悔机会，不要去掉默认确认。`restore` 只给旧版本留在废纸篓的记录用。权限不够的（App Store 应用归 root）通过 `osascript … with administrator privileges` 弹系统密码窗口，一次处理完，Adieu 不接触密码，路径照样先过 `check`；范围限定为家目录下至少 2 层（`~/Library` 内至少 3 层）、`/Applications/*`、`/Volumes/盘/x`，以及应用签名副本那一层（`CodeSignClones.isClone`：`/var/folders/…/X/<bundle id>.code_sign_clone/code_sign_clone.XXXXXX`，别的临时目录不放开），保护名单双向生效（本身、里面的、包含它的上级都不动）
2. 每个待删项必须带证据等级（`Evidence`）：只有“应用包 / 标识符完全匹配 / 同一开发者”可默认勾选，“名称相似 / 其他应用也在用”默认不勾
3. 卸载应用时默认全勾（含聊天记录等个人数据，用户 2026-10-17 决定），确认面板里逐项列出可取消；残留文件只列“应用已经不在了”一组，默认全勾；对应程序正在运行的不列，最近 30 天还有改动的列出但不勾（直接删除不能撤销，“找不到应用”不等于没人在用）
4. 开发者空间只调用各工具的官方清理命令，并原样展示；`docker volume prune` 等会删数据的命令列入“永不执行”
5. 开发者空间只覆盖本机实测过的工具；检测不到的工具不显示，版本未验证的只展示不提供一键清理

## 关键设计决策与踩坑

- 项目前身是 `/Volumes/S690/codes/sweep`（Node + Electron 版）。改用 SwiftUI 是为了原生质感与体积（本应用约 5 MB，Electron 版仅运行时就约 250 MB）。Sweep 这个名字已有同名商业软件，因此改名 Adieu；名字只做过初步查重，正式分发前需要查商标和 App Store
- 智能助手、⌘K 命令面板、快捷指令按产品决定**不做**（助手第一版不做，以后再议）
- 导航按“要处理的东西”（应用、文件、开发工具）分组，不按“处理方式”分组。逐个看、自动规则是各页面里的动作，腾出空间、最近操作、存储日记是面板。原因：按处理方式分入口时同一个文件会出现在好几处，用户反馈入口多、找不到功能（曾有 15 个入口）。改导航前先对照代码逐项盘点功能，别漏
- 大文件方块图已去掉：和首页长条图重复，具体文件由“大文件”列表回答
- 首页空间分布用长条图，不用环形图（用户比较后认为环形看不清）。顶部一整条按磁盘总量分段；下面每类一行，条以最大的一类为满格，否则小类几乎看不见
- 应用的数据目录只认 Bundle ID 完全匹配的位置（`AppScanner.dataLocations`，含 `Application Scripts`）；`AppBundleIndex` 从包内的扩展、辅助程序读真实标识符，从签名读声明的共享组，不遍历 Resources。索引包括正在运行应用的真实 bundle 路径（不限安装目录），残留扫描用同一份运行快照保护共享组。多个应用使用同一组件标识符或共享组时，其数据标为 shared、默认不勾；所有已知拥有者及声明共享组的组件 ID 保存在 `AppPart.ownerIDs`，统计大小时不能丢失。卸载时另按名字找数据（`AppBundleIndex.matchNames`）：只取 CFBundleName、可执行文件名、`.app` 文件名，限 ASCII、至少 5 个字符、去掉 `commonNames` 通用词，另试去空格、空格换成 `-`/`_`、去掉 `editionSuffixes`（Beta、Nightly 等）的写法，每种写法同样过这些门槛，只在 Application Support、Caches、HTTPStorages、Logs 下找整名相等（不分大小写）的文件夹，别的已装应用也有这个名字就不列；用户认为找不全比误报更糟，这类条目默认勾选，用 `.name` 标“按名字找到”。11-08 在本机 69 个应用上实测 39 处命中全部正确。残留文件只认标识符：曾有“同一开发者的残留”“无法确定归属”两组，按名字猜会误判（如两个字的“抖音”、开发商名“Citro Labs”），用户决定不显示这两组，不要加回来
- `AppItem.id` 是应用包路径，`bundleID` 才是 Bundle ID：同一个应用装两份（QQ 和 QQ 2，都是 `com.tencent.qq`）时按 Bundle ID 去重会只剩一份。运行状态和 `AppQuit` 也按应用包路径认，否则卸载一份会把另一份也关掉
- 退出应用统一走 `AppQuit`：应用开着时不先请它退出、也不等，让用户选“强制退出”或取消（用户 11-08 的决定）：卸载不要两步，确认框打开时查一次，开着就在确认框里提醒、主按钮换成“强制退出并卸载”；“只清理数据”弹“某某没有退出”；不要开着也照删（应用活着会把偏好、缓存写回去，正在写的数据库可能删坏）。卸载和“只清理数据”都这样；强制退出失败时要把刚停用的输入法 `InputMethods.enable` 回来。测“退不出”要用 `applicationShouldTerminate` 返回 `.terminateCancel` 的小程序（文本编辑会自动保存直接退出）
- 应用详情的数据行名字下有一句说明（`AppPart.hint`，按扫描 id 前缀分类），沙盒数据、应用支持文件、共享容器标为个人数据（`isPersonalData`，橙色），卸载确认里会提醒其中有几项个人数据
- 输入法：`InputMethods.roots` 同时加进应用列表和 `AppBundleIndex.roots`（后者让已安装输入法的数据不被当成残留）。`TrashService.check` 只放行 `/Library/Input Methods` 里的单个 `.app`，文件夹本身不放行。卸载前用 `TISDisableInputSource` 停用，只能在主线程调用，所以扫描时不判断是否启用；`com.apple.HIToolbox` 偏好里的 `AppleEnabledInputSources` 会漏掉已启用的输入法（微信输入法实测查不到），不要用它判断。运行中的程序如果在已列出的应用包内（如输入法的 FinderSync 扩展），不另算一个应用，否则它的数据会被误标为共享
- 系统自带应用（`com.apple.` 且没有 `Contents/_MASReceipt`）不列出；App Store 来的 Apple 应用（iMovie、Xcode 等）列出
- 应用大小先列表、后并行统计：77 个应用串行统计约 11 秒，所以列表先出，每算完一个更新一个
- 容量单位按 1000³ 字节为 1 GB（`bytesPerGB`），和访达、系统设置一致；用过 1024³，首页数字和系统设置对不上；可用空间取 `volumeAvailableCapacityForImportantUsage`，含可清除空间，和访达一致
- 开发机当前屏幕可能处在其他应用的全屏空间里，这时取不到 Adieu 窗口 ID；不要退而截整个屏幕（会截到用户的私人内容），改用命令行验证或请用户自己看
- 开发者空间里 Docker 自报的镜像大小会重复计算共享层（示例数据合计 76.5 GB，而磁盘实际占用 70.4 GB）；接入真实数据时，总量应以磁盘实际占用为准
- 测试开发工具清理时，用环境变量把缓存指到临时目录（如 `npm_config_cache`、`UV_CACHE_DIR`、`GOMODCACHE`、`HOMEBREW_CACHE`），不要动开发者真实缓存；Docker 用带专用 label 的测试镜像
- 有工具数据但没有命令行的情况真实存在（本机有 `~/.gradle` 却没有 `gradle`、有 VS Code 扩展却没有 `code`）：检测按“数据目录”与“命令”两层分别判断

- 应用自管的目录（CapCut、剪映等的素材缓存）不进文件类扫描：删了会让应用里的项目损坏
- 腾出空间用“分层 best-fit”：每层（安全 → 需要看一眼）里先找不小于缺口的最小一项，找不到就取最大的继续补，避免为了 5 GB 动 60 GB
- 自动规则没有后台守护进程，只在 Adieu 运行时（含仅菜单栏）检查；默认只开提醒类，会动文件的规则必须用户自己打开
- 开机自启（设置里“登录时打开 Adieu”，`SMAppService.mainApp`）时不弹主窗口：`AppDelegate` 从启动时的“打开应用”Apple 事件里认出 `keyAELaunchedAsLogInItem`，关掉 SwiftUI 摆出来的主窗口，并直接调 `scanAll()`——扫描原本挂在窗口内容的 `.task` 上，窗口关了它就不跑，自动规则的计时器（在扫描结束时启动）也就起不来。`AppModel` 因此改由 `AppDelegate` 持有。`scanAll` 用 `scanInFlight` 防止后台扫描还没完时打开窗口又开一遍。真正的登录启动只能重启验证；`-AdieuLaunchHidden YES` 走同一条路径，用来验证“不弹窗口”
- 没有完全磁盘访问权限时，其他应用的容器读不到：应用数据合计会明显偏小（本机实测 99.5 GB 对命令行 155.7 GB），差额算进“系统与其他”
- “macOS 系统与其他”（系统设置里的“系统数据”）的细分都不用管理员权限：`diskutil apfs list -plist` 取启动盘所在容器（同时有 System 和 Data 角色的那个）的 System、Preboot+Recovery、VM（交换文件）卷大小；`/private/var/vm/sleepimage`；日志 = `/private/var/db/diagnostics` + `uuidtext` + `/private/var/log`；临时文件 = `DARWIN_USER_TEMP_DIR` 的上级里的 T 和 C；系统素材 = `/System/Library/AssetsV2`（部分子目录读不到，偏小）。加起来以外的记作“其他”。每项的说明写清是什么、会不会自己变小、能不能删；只有签名副本给删除按钮
- Chrome 签名副本（code_sign_clone）是“系统数据”忽大忽小的主要来源：Chrome 每次启动把自己整个克隆到 `X/com.google.Chrome.code_sign_clone/` 下，正常退出会删，被强制结束（自动化测试）就留下，本机一天攒到 262 份。副本是 APFS 克隆、和复制时的本体共用存储块，`du` 和 `totalFileAllocatedSize` 都按完整大小算（262 份显示 556 GB，实际约 0）。所以 `CodeSignClones` 按版本去重：和已安装版本相同的算 0，其他版本每个版本算一份（同版本的副本之间也共用）。没进程打开副本里的文件（`lsof` 查不到），正在用哪份只能按时间判断：应用开着时，晚于它最早一次启动前 60 秒的副本留着，其余都可删；应用没开就全部可删。不只 Chrome，`X/` 下所有 `*.code_sign_clone` 都按 bundle id 处理。入口：概览“今日建议”里单独一张卡（能删的 ≥10 份才出，不占前三张名额，能腾出不到 100 MB 时不写大小，点“删掉”照样先确认）；“设置与规则”里的“清掉应用留下的启动副本”规则（默认关，开了每天一次，安静地删、不响声不弹提示，记在“最近”）。放在细分里没人点开，放“开发工具”也不合适（用户 11-01 的意见）
- 删后核对：`perform` 和卸载在删除前后各读一次 `DiskInfo.current().free`（含可清除空间，和访达一致），等 2 秒（APFS 释放有延迟）再比，结果写进记录的 `actualFreed`，窗口右下角弹 `FreedToast`。实际比预计少 0.1 GB 以上且不到八成时列原因（有本地快照的先说个数，再说 APFS 克隆共用存储、文件还被打开着），这种提示不自动消失。同时在删别的东西时数字会混在一起，只是“约”；开发工具的命令清理仍按工具自己前后的占用算（`commandFreed`），不走这里
- 截图验证只截 Adieu 自己的窗口（`CGWindowListCopyWindowInfo` 取窗口号再 `screencapture -l`），**禁止截整屏**；`pkill` 后立刻 `open` 会报 LaunchServices -600，要等进程完全退出再隔几秒
- 小组件必须开沙盒（`com.apple.security.app-sandbox`）：0.1.13 以前 entitlements 是空的，`pluginkit` 根本不登记它，组件列表里看不到。剩余空间组件自己现读 `/`；分类、能腾出多少、可清理的几项由主程序扫描完、删完、清完开发缓存后写到 `~/Library/Application Support/Adieu/widget.json`（`Shared/WidgetFeed.swift`，两个 target 共用），再 `WidgetCenter.reloadAllTimelines()`。组件靠 `temporary-exception.files.home-relative-path.read-only` 只读这一个文件夹；沙盒里 `homeDirectoryForCurrentUser` 是容器，所以用 `getpwuid` 取真实主目录。没写过就只显示剩余空间和“打开 Adieu 扫描一次”
- 自动重扫和检查更新（用户 11-01 定的间隔）：全量扫描要半分钟、读盘多，不定时硬扫，按 `lastFullScan` 判断。窗口回到前台（`didBecomeActive`）先刷新剩余空间，上次扫完超过 1 小时才后台 `scanAll(force: true)`；每小时的规则计时器里，超过 6 小时就重扫（只在菜单栏时也算），否则只跑规则；检查更新除了启动时一次，计时器里距上次（`lastUpdateCheck`）超过 24 小时再查。第一次扫描没完成前 `scanIsStale` 返回假，避免叠加
- 应用文件夹监听（12-06）：`AppFolderWatcher` 用 FSEvents 盯 `/Applications`、`~/Applications` 和两个输入法文件夹，Adieu 开着（含只在菜单栏）就一直在盯，装进、删掉、改名应用后等 2 秒调 `refreshAppList()`：只重列应用，没变的沿用已算好的大小，并重扫残留（刚装回来的应用的数据不能再当残留默认勾着）。FSEvents 会递归报包内变化（应用自己更新），只认根目录和下一层普通文件夹；根路径要用 `realpath` 取，`resolvingSymlinksInPath` 会把 `/private/tmp` 写成 `/tmp`，和事件路径对不上。不在这几个文件夹里的应用（装到别处的）仍靠全量重扫
- 菜单栏面板（11-01 用户选的方案 A）：剩多少和这周变化、“现在最值得做”一张、其余建议各一行、一小时内删过的“实际腾出”。建议和概览“今日建议”同一套（`Data/Suggestions.swift` 的 `Suggestion.make`，`kind` 决定能不能当场做）：开发缓存“清理”、已装好的安装包“删除”、启动副本“删掉”在菜单栏点了就做；大文件、久未打开、残留“去看看”打开主窗口。图标旁写剩余 GB（设置“图标旁显示剩余空间”，默认开；菜单栏文字只能单色，空间低于 10% 时加“!”）
- 签名：`scripts/make-dmg.sh` 用登录钥匙串里的自签证书“Adieu Self Signing”重签（先 appex 和 `adieu-mcp`，后主程序，`--preserve-metadata=identifier,entitlements`）。临时签名（`-`）的指定要求是 cdhash，每次编译都变，系统把每个新版本当成新应用，完全磁盘访问、自动化等要重新允许；固定证书的指定要求是“标识符 + 证书指纹”，版本之间不变。证书 2026-11-01 在这台 Mac 上用 openssl 生成（CN=Adieu Self Signing，codeSigning 用途，20 年），私钥只在钥匙串里、不进仓库；钥匙串里显示“不受信任”是正常的，不影响签名。换电脑打包要把这张证书连私钥导出再导入，否则重新生成会换指纹、用户又要重新授权一次；找不到证书时脚本退回临时签名并提示。Xcode 里直接编译（DerivedData）的仍是临时签名
- 在用户这台 Mac 上运行测试版或 PR 版本前，先用“Adieu Self Signing”重签（同 make-dmg.sh 的顺序），不要直接运行 DerivedData 里的临时签名版：它和正式版同为 `com.ljy.adieu`，系统会当成未授权的 Adieu 再弹权限，用户以为是更新把权限弄丢了（11-08 审 PR #5 时发生过）。截图前要退出已安装的 Adieu，否则测试版不开主窗口；看完再打开已安装的
- 阻塞的磁盘读取和命令一律用 `blocking { }`（GCD 线程），不要用 `Task.detached` 或任务组直接跑：协作线程池只有 CPU 核数个线程，77 个应用的大小统计曾把它占满，文件扫描和开发工具扫描排队超过 75 秒（命令行单独跑只要 3 秒），页面一直显示“没有找到”。应用大小统计同时最多 6 个
- 主线程只做界面。扫描、删除都会卡住所有窗口（用户反馈 M1 Max 上设置和扫描时略卡，根源都在这里），已挪到后台的：文件分类（`categorize()`，一次 1.5 秒，用 `categorizeRun` 丢掉过期结果；扫完才把 `filesLoading` 置假，否则先闪“空”）；应用列表的大小统计结果攒着、最多每 300 毫秒写回一次 `apps`（每写一次整页重画）；删除（`TrashService.delete` 在 `blocking` 里，`deleting` 防止同一路径被并发删两次）；`launchctl bootout`；历史和存储日记写盘走串行队列（`HistoryStore.saveLater`，退出时 `flush()`），日记读一次就缓存；“整理桌面截图”规则的个数扫描完才数一次，页面读 `oldShotCount`。登录项不用 `NSAppleScript`（只能在主线程，冷启动“系统事件”要 0.6 秒），改用 `/usr/bin/osascript` 在 `blocking` 里跑，参数用 `on run argv` 传；删除按读出来的名字（随系统语言，如“計算機”），不是按 .app 名。应用被删后系统不会去掉它的登录项，路径读出来变成 `missing value`（`list()` 换成空字符串），所以卸载时要在删除之前按路径找出指向它的登录项（`LoginItems.names(pointingInto:)`，没有自动化权限就跳过、不弹窗），删成功后再按名字移除；“开机与后台”把路径为空或不存在的标成“应用已经不在了”，给“移除”按钮。设置里的权限、登录启动状态不在 `@State` 初值里现查（视图每次重建都会查），用静态缓存，`onAppear` 后台刷新
- “开机与后台”的“登录时打开”列出所有已装软件（用户 2026-10-31 定：开关状态跟着各软件自己的设置走，不单独分一块）：普通登录项直接开关；没开的打开就加成登录项（等于“添加应用”，按钮仍保留，给不在已装列表里的）；软件自己登记的标“软件自己设置的”，拨开关只提示并打开系统设置；开着的排前面。软件自己登记的那部分来源：读 `sfltool dumpbtm`（系统设置“登录项与扩展”的后台任务账本）。从终端启动的 Adieu 调它不弹窗，但从访达或登录项打开的 Adieu 调它，系统每次都弹管理员授权框（用户 0.1.13 反馈“每次点开机与后台都弹”）。所以不自动读：页面底部给“读取”，用户点了才读，结果存到 `~/Library/Application Support/Adieu/registered-items.json`，以后打开页面、拨开关都只用存下的（应用在不在按现在重新判断），点“重新读取”再更新；取消授权就保留旧结果，只看当前用户那一段，取 `login item`、`agent`（应用包里自带的，`legacy agent` 是 LaunchAgents 里的 plist，归下面“其他软件的后台程序”）和已登记的 `app`（和“登录时打开”路径重复的不列）。路径里的用户目录写成 `/Users/<uid>/`，要换回真实目录。Disposition 里 enabled 是软件登记了，allowed 是系统设置允许。这些只有软件自己或系统设置能改；应用文件已经不在的记录不列（起不来，系统也不能单独删，`sfltool` 只有清空整本账的 `resetbtm`）；“−”删选中的：登录项直接移除，软件自己设置的打开系统设置；输出没有公开格式，读不到就整块不显示（`RegisteredItems`）
- Git worktree 移除只走 `/usr/bin/git worktree remove`，入口仅 `TrashService.delete(worktree:)`。版本按下限判断（`WorktreeScanner.minimumVersion`，低于或认不出的只展示）：不写死单个版本，否则命令行工具一更新，移除就对所有人失效。已实测 Apple Git 2.50.1、2.54.0；验证用 `scripts/test-worktrees.sh`、`scripts/test-worktree-model.sh`
- 长列表用 `LazyVStack`（残留、历史、按天分组）；`ForEach` 的 id 要稳定，模型里不要放 `UUID()` 当 id（`SegmentBar` 曾因此每次重画都重建全部分段）；`body` 里不要反复调用有开销的计算属性，先 `let` 一次
- 页面的“没有找到”必须同时判断对应的 loading 标志；`model.scanning` 为真时，“0 MB”“空”都不可信
- 文件扫描跳过 `.photoslibrary`：一读里面就弹“照片”权限，而且图库内部文件不能单独删
- 界面语言：简体中文、繁体中文、英语、日语、韩语、西班牙语、法语、德语。没在设置里选过时跟随系统。设置「通用 › 语言」写入 `AppleLanguages`，重新打开后整个界面换成那种语言。判断用的状态（「已安装」、分组名、分类名）在数据里是固定简体词，嵌进句子前先换成当前语言，界面上不出现中文词
- 安装包、压缩包、图片、视频按后缀认。安装包 `dmg` / `pkg` / `mpkg` / `xip`，压缩包 `zip` / `rar` / `7z` / `tar` / `gz` / `tgz` / `bz2` / `xz`，只在桌面、文稿、下载。图片 `png` / `jpg` / `jpeg` / `heic` / `gif`，视频 `mov` / `mp4`，六个个人文件夹都查（所以这一页叫“图片与视频”：实际收的是这些文件夹里所有这类文件，真正的截图往往只占很少，代码里仍沿用 `captures` / `isScreenCapture` 这些名字）。大文件不看后缀，50 MB 以上。文件列表不定时重扫：启动时一遍，⌘R、授权完全磁盘、腾出空间之后再扫；每小时只查自动规则和剩余空间

- 图标（蒲公英：种子是小方块，被风吹走）和安装窗口背景（浅蓝渐变，左右两个白框对应 settings.py 里的图标位置）都是图像生成（codex）出的实色图，不用透明玻璃风格（和界面不统一，用户否决过）；用户明确不要代码绘制的图标。图标用 `.icon` 格式，图层是一整张满版图（主体在中间约 76% 内），关掉了图层自身的玻璃、投影和半透明，圆角、边缘高光由系统加。改图标后用 `NSWorkspace.icon(forFile:)` 渲染出来看实际效果
- 安装窗口布局用 dmgbuild 直接写 .DS_Store，不用 AppleScript 驱动访达（后者要自动化权限、在无界面环境会失败）；图标坐标要对准背景里的两块空位
- Agent 技能（来自 PR #7，2026-11-16 修过软链接问题）：用户的很多技能是软链接，指向自己的 Git 仓库（clip、hack、teach-clip 等）。改调用方式不能顺着链接写源文件：Claude Code 只写 `settings.json` 的 `skillOverrides`（`ClaudeSkillOverrides`，官方开关，和 `/skills` 菜单同一个；写入时保留原文件权限，读写之间文件变了就不覆盖）；Codex / DeepSeek Harness 要改文件时，文件不在该 agent 技能目录里就拒绝（`ChangeError.external`）。改回自动是删掉那一项，不写 `false`/`true`，Codex 策略文件空了就删掉。给链接技能多开一个 agent 时建链接，不复制。测试见 `scripts/test-agent-skills.sh`
- 搬家页（`FileMover`、`MoverModel`、`Places`，2026-11-16）：跨盘移动不用 `FileManager.moveItem`（中途失败可能已删一部分原件），自己按“复制到 `.adieu-moving-…` 临时名字 → `FileMover.summary` 核对普通文件数、字节数、链接数、文件夹数 → `renamex_np(RENAME_EXCL)` 改成正式名字 → `TrashService.delete` 删原件”走；临时名字记在 UserDefaults `AdieuPendingMoves`，中断后下次提示清理。同盘复制先试 `clonefile`。能搬的范围特意和 `TrashService.check` 一致（主目录至少 2 层且不在资源库、`/Volumes/盘/x`），否则跨盘移动会复制成功却删不掉原件。目标盘剩余空间留 min(200 MB, 容量 2%) 余量，小 U 盘不能一刀切留 200 MB。撤销记录在 `moves.json`（最近 50 次），撤销前核对目标的 `fileIdentity`，变了就不动。测试 `scripts/test-file-mover.sh` 会临时创建并挂载两个 40 MB 磁盘映像（APFS、FAT32，`-nobrowse`，测完卸掉）；隐藏卷不在 `Places.list()` 里，测试手动补

- 搬家页第二批（2026-11-16）：iCloud Drive 也是一个位置（`Place.Kind.cloud`）。`TrashService` 的保护名单默认包含整个 `~/Library/Mobile Documents`，搬家里删原件、撤销时用 `FileMover.cloudProtected` 去掉“包含 iCloud 根目录”的那几条再删（只放开 iCloud Drive 本身，不放开资源库）；iCloud 里的改名、删除走 `NSFileCoordinator`。只在云端的文件（`st_flags` 带 `0x40000000`）复制时会触发下载或读失败，预检直接跳过并提示先下载。单项不合格（格式限制、只在云端）只跳过那一项，全部不合格才拒绝整批。替换同名项目是直接删除原有的，界面上单独确认；agent 调用时归删除档
- `ContainerOwner`：`~/Library/Containers` 里 UUID 命名的容器（如 B 站离线缓存）读 `.com.apple.containermanagerd.metadata.plist` 的 `MCMMetadataIdentifier` 认主人，应用数据和残留扫描都用它；结果按资源库路径缓存 60 秒，免得每个应用都重读一遍
- 处理分级 `Safety`（稳妥 / 看一眼 / 别手删）只是提示，不决定默认勾选，默认勾选仍按证据等级。“这些大户在别处处理”（`SpaceScanner.hotspots`）只列 ≥ 0.5 GB 的，只给处理办法和“在访达中显示”，不提供删除：这些目录内部有引用关系（备份之间共用文件、照片图库、Docker.raw），直接删会坏。Docker.raw 是稀疏文件，大小按实际分配算，另写逻辑大小。待装系统更新按快照名含 `os.update` / `MSUPrepareUpdate` 和 `AssetsV2/com_apple_MobileAsset_MacSoftwareUpdate` 判断
- iCloud Drive 页（PR #8，xuyusapphire，2026-11-16 合并）按文件夹浏览；合并后补了每个文件夹的本机占用（`CloudDriveScan.folderBytes`，含各层子文件夹，"" 是整个 iCloud Drive）和顶部总占用：这一页的本意是看空间，按文件夹浏览后深层的大下载不显眼了。这一页做轻量整理和移除下载，大批量、跨盘的整理在搬家页，两页之间有入口
- MCP（2026-11-16）：`adieu-mcp`（`AdieuMCP/main.swift`，命令行目标，打包进 `Contents/MacOS`）只做 stdio 和本机套接字之间的转发，所有逻辑在 Adieu 里（`Adieu/Agent/`）：这样删除能用同一套确认、保护名单、“最近”记录，也能在 Adieu 窗口里弹清单。工具清单 `AgentShared/AgentCatalog.swift` 两个目标共用。套接字 `~/Library/Application Support/Adieu/agent.sock`，建时 umask 0177 再 chmod 0600，每个连接用 `getpeereid` 核对是同一用户；一行 JSON 请求、一行回复。设置“允许 agent 连接”（`agentAccess`）默认关，关着时不开套接字；示例数据模式不开。三档：只读直接做；改动先回预览和 8 位确认编号（10 分钟，绑定工具名和参数；执行前重新算预览，去掉大小、是否在运行这类会自己变的字段后比较，对不上就不执行、给新预览）；删除在此之上还要用户在 Adieu 窗口的 `AgentConfirmView` 里点“删除”（10 分钟不点算取消）。这一步是安全的关键，agent 无法替用户点，不要为了方便去掉。输入法、正在运行的应用不让 agent 卸载。测 MCP：Debug 版重签后带 `-agentAccess YES` 启动，用 Python 往 `Contents/MacOS/adieu-mcp` 的标准输入写 JSON-RPC；测试文件放 `scratch/`，`moves.json` 测试时可用 `MoveLog.override` 指到临时位置
- 搬家页的删除走 `AppModel.perform`（`TrashRequest.fromMover`），底层用 `FileMover.delete`：iCloud Drive 里的放开对 iCloud 根的保护并经文件协调删，其余等同普通删除；这样记进全应用的“最近”、权限不够弹系统密码。删除确认不管设置怎样都弹，列每项绝对路径和大小
- 搬家页常用位置存在 UserDefaults `moverFavorites`（绝对路径数组）。盘拔了不删收藏，只在菜单里变灰（`MoverModel.reachable`）
- 小组件点开：`.widgetURL(adieu://open)`，主程序在 Info 里注册 `adieu` 链接；`WindowGroup` 用 `handlesExternalEvents(matching: ["*"])`、`RootView` 用 `handlesExternalEvents(preferring:allowing:)`，有主窗口就调到前面、没有（只在菜单栏）就开一个。不加的话，点小组件只激活应用，窗口关着时什么也不出来
- 编译整个 Adieu 目录的测试脚本（`test-agent-skills.sh`、`test-worktree-model.sh`）源文件要包括 `AgentShared`

## 开源与配套站点

- 本仓库是公开的开源仓库（MIT），只放软件本身。官网和宣传片在私有仓库 lijunyu726/adieu-site（本机 `/Volumes/S690/codes/adieu-site`），不要把它们、服务器地址或部署细节提交到这里。README 里的宣传片是上传成 GitHub 附件（user-attachments，单个视频不超过 10 MB）后贴的链接，视频文件不进本仓库
- README 截图在 `docs/images/`，只能用 `-AdieuSample YES` 演示数据截，不能出现用户自己的应用和文件
- 发版：`scripts/make-dmg.sh` 打包后，`gh release create v<版本> scratch/Adieu-<版本>.dmg`；官网下载的 dmg 由 adieu-site 的部署脚本从本仓库 `scratch/` 取

## 回退

- 远端是 GitHub 公开仓库 lijunyu726/adieu；开源前的完整私有历史（含官网）备份在本机 `scratch/adieu-private-history-20261018.bundle`，可 `git clone` 它找回旧提交
- 用 `git revert` 回退，不要改写已公开的历史
- `xcodegen generate` 可随时重建工程文件
- 视觉统一走 `Components.swift`：`Theme`（取自图标的玻璃蓝、天空蓝、暖光）、`PageBackground`（浅蓝渐变）、`PageHeader(section, …)`（大标题，不带图标块）、`.card()`（白底圆角 14、淡蓝投影）、胶囊形 `Chip` / `FilterChip`。侧边栏用单色系统图标。开发工具页不再用终端风格，和其他页面一致；命令仍原样展示
- 文件类页面的勾选、筛选都在 `FileCategoryView` 里；`FileItem.modified` 有时是状态说明（“微信已安装”），筛选和精确时间用 `date`，位置筛选用 `root`（location 第一段）
- 文件页交互（用户 2026-10-21 认可的原型）：鼠标指着哪个，右边预览栏（`FilePreviewPane`，内嵌 `QLPreviewView`）就显示哪个，停 150 ms 才切换，免得划过时一路刷新；预览栏开关存在 `filePreviewPane`，页面窄于 900 点自动收起，这时原因改写在每一行里。整行（整张缩略图）都是勾选目标，没有眼睛、放大镜按钮（在右键菜单和预览栏里）。拖动连选靠 `RowFrames` 记下每行在 `files` 坐标空间里的位置，按下那一行的原状态决定这一笔是勾还是取消；`RowFrames` 是普通 class，改它不触发刷新
- 列表有焦点时：空格快速查看当前项（不勾选），↑↓ 换当前项，回车勾选或取消当前项，⌘A 全选显示中的（已经全勾上时再按一次全不选），esc 全部取消，⌘⌫ 删除已勾选。删除键在 `onKeyPress` 里要同时认 `.delete`（U+0008）和 U+007F：Mac 键盘的删除键发的是后者，只写 `.delete` 时 ⌘⌫ 完全没反应（曾经这样上线过）。可以用 `CGEventPostToPid` 给 `open -n -g` 开的示例实例发按键，再 `screencapture -l` 截它的窗口来验证，不打扰前台。⌘⌫ 和“逐个看”攒下的一批一律走 `AppModel.confirmTrash`，不管设置里关没关确认：访达里 ⌘⌫ 是进废纸篓，这里是直接删除
- 快捷键要画在页面上（用户反馈记不住）：键帽用 `Components.swift` 里的 `KeyCap` / `KeyHint`，按钮自带的快捷键用 `ShortcutLabel` 写在按钮文字后面（全选 ⌘A、删除 ⌘⌫）。预览栏底部常驻空格、↑↓、回车、⌘A、esc、⌘⌫；底栏没勾东西时写 ⇧ 连选和鼠标用法，预览栏收起时再加空格、方向键和回车，“清除”按钮带 esc，放不下用 `ViewThatFits` 依次省掉；“逐个看”在三个按钮下面一排键帽，没勾东西时不显示底栏。新增快捷键时同步加提示
- 每页顶上的建议卡只是一键勾上，规则在 `FileSuggestion`（首页“今日建议”共用这一份，两边数字对得上），规则保守：安装包页勾“应用已经装好 / 已经解压过”，图片与视频页不给建议（收的是所有图片和视频，不只是截图，按天只留一张会勾上自己的照片和项目图片，用户 2026-10-26 决定去掉），大文件页勾安装包和系统镜像，久未打开页只勾能重新下载的。分组：安装包按 `FileItem.group`（`FileCategorizer` 里三组），图片与视频按天（全都没日期的示例数据不分天），久未打开按 `idleDays`；大文件不分组，从大到小一列
- 文件页的筛选、排序、分组、各维个数都在 `FileListing` 里算，`FileListing.Memo` 只在文件或条件变了时重算。页面鼠标每指到一张新的缩略图（`hovered` / `current`）、每勾一下都会重画整页，以前每次重画都把整页重新过一遍：一万多张图片时一次 400 多毫秒，划过缩略图一卡一卡。上万条中文路径算一遍哈希就要几十毫秒，所以按路径查的表、快速查看的 URL 列表都是用到时才建，重画时不要对整页文件做 `Set` / `contains`；按天分组的外层用 `LazyVStack`
- 首页“今日建议”：开发工具最大的可回收项、四个文件页的建议、默认勾选的残留，按大小取前三；同一个文件可能同时在安装包、大文件、久未打开里，和已列出的有重叠就跳过。文件类的按钮是“去 X 勾选”：设 `AppModel.pickOnOpen`，那一页 `onAppear` 时替人按一下建议按钮（逐个看模式会切回列表），删不删还是用户自己点
- 使用手册在官网 `https://adieu.lijunyu.com.cn/manual/`（`URL.adieuManual`，定义在 `AdieuApp.swift`）：帮助菜单“Adieu 使用手册”（⌘?，替换系统默认的帮助项）、侧边栏底部系统样式的“?”按钮（`HelpLink`）、设置的“关于”页。官网改路径时这里要一起改。手册交给浏览器打开
- 内存：系统图标（`NSWorkspace.icon`）和 Quick Look 预览图一律按显示大小生成：图标经 `NSImage.bitmap(pixels:)` 画成 2 倍像素的小位图再缓存（`FileIcon.image(path, size:)`，`AppIcon`、开机与后台页也走它），缩略图的 `pixels` 要和 frame 一致（列表 46×34、菜单栏 24×24、逐个看 560×280）；缩略图缓存按像素计、上限 48 MB。扫描完、退到后台一分钟后调用 `releaseFreedMemory()`（`malloc_zone_pressure_relief`）把扫描用过的空闲页还给系统，后台一分钟还清空缩略图缓存，回来再生成。主窗口真正关掉时 SwiftUI 会释放整套界面（实测关窗后约 30 MB）；窗口只是在别的桌面或被挡住时界面一直在内存里
- 检查更新只问 GitHub Releases，不上传、不打开浏览器。打开后自动看一次：有新版本才问。同意后下载该版本的 `Adieu-版本号.dmg`（只收 `github.com/lijunyu726/adieu/releases/download/` 上同名文件），进度条在单独小窗口里：总长度未知时先转圈，知道字节数后下载占前 80%，然后挂载、核对 `com.ljy.adieu` 和版本号，再换上正在运行的这一份并重新打开。先复制到旁边，再挪开旧的；复制或换上失败会把旧的放回去并重新打开。下载还没完成时可以取消。选“以后再说”下次打开再问。设置「关于」的“检查更新”有没有新版本都告诉你。`-AdieuSample YES` 不检查。从安装盘（`/Volumes`）打开、或所在文件夹不能写时不换。ad-hoc 签名每次构建都变，换上之后第一次打开可能再次要到系统设置点“仍要打开”，完全磁盘访问权限也可能要重新允许
- 存储日记（`DiaryStore`）：每次扫描完记当天快照，留 60 天。“谁用掉了空间”先列应用（新进前 30 名的写“可能是新装的”，消失且已不在本机的写“卸载了”），再列文件夹（`parts`：只记“你的文件”和“隐藏文件与开发缓存”的细分，不记“其他”），分类只报文件夹解释不了的那部分。`parts` 从 2026-10-21 起才有，旧快照没有：对照日晚于这周第一天时写明“从 X 起”，分类照旧整段报、不相减。首页记录不到两天时只留一行字，不放空卡片
- 自定义 `Layout`（`FlowLayout`）量最小尺寸时宽度会给 0，若照常换行会算出极高的最小高度，把整个窗口内容顶出窗口；已按一行处理，详情区也加了 `minHeight: 0` 兜底
- 扫描卡在 `open()` 不动时，多半是系统权限弹窗在等用户（ad-hoc 签名重编译后会重新问）。可用 `CGWindowListCopyWindowInfo` 只看窗口所属进程名（`UserNotificationCenter`）确认，不要截整屏，也不要替用户点
- 用户明确要求所有删除“直接删除，不进垃圾桶”，也不要多一个勾选框：不要改回废纸篓、不要加“撤销”
- 已经不存在的文件（如卸载时某个数据目录早没了）直接跳过，不算失败，不然完成页会出现“文件已经不在了”这种吓人的失败项
- 已移除“搬到外置盘”和“重复文件”：用户认为这两个功能用起来麻烦，决定不要。不要再加回来
- 开机与后台只面向普通用户：登录项是主角（开关、添加应用）；其他软件的后台程序只清理程序已不存在的，还在用的折叠起来只展示，不提供逐个移除
- 开发工具只清“删了会自动重新下载或重新生成”的缓存；SDK、模型、工具链、Xcode 归档、能用的模拟器是用户的东西，只显示大小（`kept`）不清理。Conda 只在找得到 conda 命令时用 `conda clean --all -y` 清，pkgs 里有环境硬链接的文件，不能直接删目录。新增条目前先确认路径能通过 `TrashService.check`（主目录下至少两层，资源库下至少三层）
- 开发工具里 `bun pm cache rm` 要求当前目录有 package.json，从 Adieu 里运行会报错、什么也不删，所以 bun 缓存改为直接删除缓存目录
- Homebrew 可回收量以 `brew cleanup -s -n` 的 “approximately …” 为准，没有这一行就是 0；缓存目录里的 api、bootsnap 是 Homebrew 自己的索引，清完也会留着，不能拿目录大小当可回收量（曾因此清完仍显示 64 MB）
- 管理员操作走 `osascript … with administrator privileges`。据苹果 DTS 在开发者论坛的说法，这种授权框只给苹果签名的进程提供指纹，Adieu 的密码框不会有指纹选项（本机未实测）。已决定保持输密码：走访达删除会进废纸篓，与“直接删除”冲突；特权助手需要 Developer ID 签名，等有开发者账号再考虑
- 安装窗口背景是 1800×1200 点的大图，布局只占左上角 660×400，右边和下边延伸同色渐变：Finder 不缩放背景，窗口拉大会露出白底
- 换图标后替换安装仍显示旧图标：程序坞和聚焦搜索的图标缓存按“标识符 + 构建号”认，重启程序坞没用。make-dmg.sh 每次用时间做构建号（CURRENT_PROJECT_VERSION），并 touch .app
- 文件类页面的汇总数字、侧边栏数字、首页建议都来自 `fileCategories`，`removedKeys`（删掉的路径）一变就 `rebuildFileCategories()`（排除已删的）；曾经只在列表里隐藏，汇总一直不变
- `FileReviewDeck` 进入时固定一份列表：页面列表会随删除变短，按序号翻页会跳过下一个。→ 只是标成待删（和列表共用 `selected`），看完列出待删的再确认删除；⌘Z 退回上一张时按记录恢复这一项原来的勾选状态。以前按 → 直接删、不确认，删了找不回
- `uv cache clean` 遇到别的 uv 进程开着（正在跑的 Python 程序、编辑器插件）会无限等待，界面一直“正在清理”。`Shell.run` 看到 stderr 里的 `Cache is currently in-use` 就停掉命令并标记 `busy`，提示用户关掉占用的程序再试；不加 `--force`，它会弄坏正在运行的环境
- 开发工具可以同时清多个（`devRunning` 是集合），同一个工具不会重复开始；“清出多少”按该工具清理前后的统计差算，不再用磁盘可用空间的差，否则并行时会互相算进去
- 文件图标和访达一致：能预览用 Quick Look 预览图，否则用文件自己的图标；一律完整显示（`scaledToFit`），不裁切、不垫底色。用户要求所有文件都保留原来的图标预览
- 列表里要删的东西（卸载详情的相关文件、卸载确认、残留文件、“最近”记录）都用访达里的图标（`FileIcon`），不用 SF Symbols 色块。文件已经删掉时：卸载掉的应用用删之前存下的图标（`IconStore`，`~/Library/Application Support/Adieu/icons/<应用包名>.png`，在 `TrashService.delete` 删之前存），文件夹用文件夹图标（删除记录里的 `folder`），其余按扩展名取系统类型图标；没有扩展名或扩展名系统不认识的（`com.tencent.xinWeChat`）按文件夹处理
- 删除音效默认“清空废纸篓”（用户要求，卸载、删文件、删残留、清开发缓存都响同一声，只跑了清理命令的也响）；设置里可换
- 完全磁盘访问的检测是"读得开受保护的文件就算有权限"：用户级 TCC 库、系统级 TCC 库、Safari `CloudTabs.db` 任一可读即可。三个文件不是每台机器都有（macOS 27 上没有用户级 TCC 库，不用 Safari 的人没有 CloudTabs.db），不要只留一个
