import AppKit
import SwiftUI

/// 最近操作：双栏清理账本（左侧可折叠时间轴 + 右侧固定详情/月度概览）
struct HistoryView: View {
    @Environment(AppModel.self) private var model

    @State private var filter: CategoryFilter = .all
    @State private var query = ""
    @State private var hideZero = false
    @State private var selectedRowID: String?
    @State private var showOverview = false
    @State private var collapsedSections: Set<String> = []
    @State private var didInitCollapse = false
    @State private var visibleLimit = 100
    @State private var copiedKey: String?

    // MARK: - 筛选分类

    private enum CategoryFilter: String, CaseIterable, Identifiable {
        case all = "全部"
        case apps = "应用"
        case files = "文件"
        case dev = "开发工具"
        case rules = "自动规则"
        case restorable = "可恢复"

        var id: String { rawValue }

        var color: Color {
            switch self {
            case .all: Theme.brand
            case .apps: Theme.brand
            case .files: .purple
            case .dev: .orange
            case .rules: .teal
            case .restorable: .blue
            }
        }

        var symbol: String {
            switch self {
            case .all: "clock.arrow.circlepath"
            case .apps: "square.grid.2x2"
            case .files: "doc.on.doc"
            case .dev: "hammer"
            case .rules: "sparkles"
            case .restorable: "arrow.uturn.backward"
            }
        }

        static func classify(_ entry: HistoryEntry) -> CategoryFilter {
            switch entry.source {
            case "已安装", "残留文件", "开机与后台", "Agent":
                return .apps
            case "开发工具", "Agent 技能":
                return .dev
            case "自动规则", "菜单栏", "空间分布":
                return .rules
            default:
                return .files
            }
        }
    }

    // MARK: - 列表行与日期分组模型

    /// 左侧列表的一行：同日连续同来源同标题的记录会折叠成一行，右侧详情里再逐次展开
    private struct HistoryRow: Identifiable, Hashable {
        let id: String
        let entries: [HistoryEntry]

        var primary: HistoryEntry { entries[0] }
        var isMerged: Bool { entries.count > 1 }
        var category: CategoryFilter { CategoryFilter.classify(primary) }
        var canRestore: Bool { entries.contains(where: \.canRestore) }

        /// 优先展示实测腾出空间，没有实测值时用预计值
        var freed: Double {
            entries.reduce(0) { $0 + ($1.actualFreed ?? $1.total) }
        }

        var estimatedTotal: Double {
            entries.reduce(0) { $0 + $1.total }
        }

        var fileCount: Int {
            entries.reduce(0) { $0 + $1.files.count }
        }
    }

    private struct HistorySection: Identifiable {
        let id: String
        let title: String
        let rows: [HistoryRow]

        var operationCount: Int { rows.reduce(0) { $0 + $1.entries.count } }
        var freed: Double { rows.reduce(0) { $0 + $1.freed } }
    }

    // MARK: - 数据计算

    private var hasRestorable: Bool {
        model.history.contains(where: \.canRestore)
    }

    private var availableFilters: [CategoryFilter] {
        hasRestorable ? CategoryFilter.allCases : CategoryFilter.allCases.filter { $0 != .restorable }
    }

    private func count(for cat: CategoryFilter) -> Int {
        switch cat {
        case .all: model.history.count
        case .restorable: model.history.filter(\.canRestore).count
        default: model.history.filter { CategoryFilter.classify($0) == cat }.count
        }
    }

    private var isSearchingOrFiltering: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || filter != .all || hideZero
    }

    private var filteredEntries: [HistoryEntry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return model.history.filter { e in
            switch filter {
            case .all: break
            case .restorable:
                if !e.canRestore { return false }
            default:
                if CategoryFilter.classify(e) != filter { return false }
            }
            if hideZero && (e.actualFreed ?? e.total) < 0.001 && !e.canRestore {
                return false
            }
            if !q.isEmpty {
                let hitTitle = e.title.lowercased().contains(q)
                let hitSource = e.source.lowercased().contains(q)
                let hitNote = e.commandNote?.lowercased().contains(q) == true
                let hitFile = e.files.contains {
                    $0.name.lowercased().contains(q) || $0.originalPath.lowercased().contains(q)
                }
                if !(hitTitle || hitSource || hitNote || hitFile) { return false }
            }
            return true
        }
    }

    private func buildSections(from entries: [HistoryEntry]) -> [HistorySection] {
        let cal = Calendar.current
        let now = Date.now
        let todayStart = cal.startOfDay(for: now)
        let sevenDaysAgo = cal.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
        let monthStart = cal.dateInterval(of: .month, for: now)?.start ?? todayStart
        let currentYear = cal.component(.year, from: now)

        func bucket(for date: Date) -> (id: String, title: String) {
            if cal.isDateInToday(date) {
                return ("today", String(localized: "今天"))
            }
            if cal.isDateInYesterday(date) {
                return ("yesterday", String(localized: "昨天"))
            }
            if date >= sevenDaysAgo {
                let day = cal.startOfDay(for: date)
                let key = "day-\(Int(day.timeIntervalSince1970))"
                return (key, date.formatted(.dateTime.month().day()))
            }
            if date >= monthStart {
                return ("this-month-earlier", String(localized: "本月更早"))
            }
            let comps = cal.dateComponents([.year, .month], from: date)
            let y = comps.year ?? currentYear
            let m = comps.month ?? 1
            let key = "month-\(y)-\(m)"
            let title = y == currentYear
                ? date.formatted(.dateTime.month())
                : date.formatted(.dateTime.year().month())
            return (key, title)
        }

        // 先按时间桶分组，保持原始倒序
        var orderedIDs: [String] = []
        var titles: [String: String] = [:]
        var grouped: [String: [HistoryEntry]] = [:]

        for entry in entries {
            let b = bucket(for: entry.date)
            if grouped[b.id] == nil {
                orderedIDs.append(b.id)
                titles[b.id] = b.title
                grouped[b.id] = []
            }
            grouped[b.id, default: []].append(entry)
        }

        // 每个分组内，将同日连续且同来源同标题的不可恢复记录合并为一行
        return orderedIDs.map { id in
            let list = grouped[id] ?? []
            var rows: [HistoryRow] = []
            for entry in list {
                if let last = rows.last,
                   !entry.canRestore, !last.canRestore,
                   cal.isDate(last.primary.date, inSameDayAs: entry.date),
                   last.primary.source == entry.source,
                   last.primary.title == entry.title {
                    var merged = last.entries
                    merged.append(entry)
                    rows[rows.count - 1] = HistoryRow(id: last.id, entries: merged)
                } else {
                    rows.append(HistoryRow(id: entry.id.uuidString, entries: [entry]))
                }
            }
            return HistorySection(id: id, title: titles[id] ?? id, rows: rows)
        }
    }

    private var monthEntries: [HistoryEntry] {
        let start = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .distantPast
        return model.history.filter { $0.date >= start && !$0.restored }
    }

    private var monthFreed: Double {
        monthEntries.reduce(0) { $0 + ($1.actualFreed ?? $1.total) }
    }

    private var totalFreedAllTime: Double {
        model.history.filter { !$0.restored }.reduce(0) { $0 + ($1.actualFreed ?? $1.total) }
    }

    private var stillInTrash: Double {
        model.history.filter(\.canRestore).flatMap(\.files).filter(\.isInTrash).compactMap(\.size).reduce(0, +)
    }

    // MARK: - 主视图

    var body: some View {
        let matched = filteredEntries
        let shownEntries = matched.count > visibleLimit ? Array(matched.prefix(visibleLimit)) : matched
        let sections = buildSections(from: shownEntries)
        let allRows = sections.flatMap(\.rows)
        let visibleRows = sections.flatMap { section in
            isSectionExpanded(section.id) ? section.rows : []
        }
        let selectedRow = showOverview ? nil : (allRows.first { $0.id == selectedRowID } ?? visibleRows.first)

        VStack(spacing: 0) {
            headerBar
            Divider().opacity(0.6)

            if model.history.isEmpty {
                ContentUnavailableView(
                    "还没有操作记录",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("在 Adieu 里删掉的东西，都会记在这里。")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    leftTimeline(sections: sections, totalMatched: matched.count, selectedRowID: selectedRow?.id)
                        .frame(width: 390)

                    Divider().opacity(0.6)

                    rightPane(selectedRow: selectedRow, allRows: allRows)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .onAppear {
            initializeCollapseIfNeeded(sections: sections)
            if selectedRowID == nil, let first = allRows.first {
                selectedRowID = first.id
            }
        }
        .onChange(of: filter) { _, _ in
            visibleLimit = 100
        }
        .onKeyPress(.upArrow) {
            moveSelection(by: -1, in: visibleRows, currentID: selectedRow?.id)
        }
        .onKeyPress(.downArrow) {
            moveSelection(by: 1, in: visibleRows, currentID: selectedRow?.id)
        }
    }

    // MARK: - 顶部控制栏

    private var headerBar: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("最近操作")
                        .font(.system(size: 22, weight: .bold))
                    Text("本月已腾出 \(monthFreed.gbText) · 共 \(model.history.count) 条记录")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Spacer(minLength: 12)

                // 搜索框
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("搜索文件名、命令或来源", text: $query)
                        .textFieldStyle(.plain)
                        .font(.callout)
                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(width: 230)
                .background(.background.opacity(0.85), in: .capsule)
                .overlay(Capsule().strokeBorder(.primary.opacity(0.08)))

                // 切换月度概览
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        showOverview.toggle()
                    }
                } label: {
                    Label("月度概览", systemImage: "chart.bar.xaxis")
                        .font(.callout.weight(.medium))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .foregroundStyle(showOverview ? .white : .primary)
                        .background(
                            showOverview ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(.background.opacity(0.8)),
                            in: .capsule
                        )
                }
                .buttonStyle(.plain)
                .help("查看本月清理统计与最大释放项")
            }

            // 筛选胶囊 + 隐藏 0 MB 开关
            HStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(availableFilters) { cat in
                            FilterChip(
                                text: Copy.text(cat.rawValue),
                                count: count(for: cat),
                                on: filter == cat
                            ) {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    filter = (filter == cat && cat != .all) ? .all : cat
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 8)

                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        hideZero.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: hideZero ? "eye.slash.fill" : "eye.slash")
                            .font(.caption2)
                        Text("隐藏 0 MB")
                            .font(.caption.weight(.medium))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .foregroundStyle(hideZero ? Theme.brand : .secondary)
                    .background(
                        hideZero ? Theme.brand.opacity(0.14) : Color.primary.opacity(0.05),
                        in: .capsule
                    )
                }
                .buttonStyle(.plain)
                .help("只看实际释放了空间的记录")
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 4)
        .padding(.bottom, 14)
    }

    // MARK: - 左栏时间轴

    private func leftTimeline(sections: [HistorySection], totalMatched: Int, selectedRowID: String?) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                if sections.isEmpty {
                    ContentUnavailableView(
                        "没有符合条件的记录",
                        systemImage: "line.3.horizontal.decrease.circle",
                        description: Text("试试换个筛选条件或清空搜索词。")
                    )
                    .frame(maxWidth: .infinity, minHeight: 320)
                } else {
                    LazyVStack(alignment: .leading, spacing: 14, pinnedViews: [.sectionHeaders]) {
                        ForEach(sections) { section in
                            let expanded = isSectionExpanded(section.id)
                            Section {
                                if expanded {
                                    VStack(spacing: 0) {
                                        ForEach(Array(section.rows.enumerated()), id: \.element.id) { idx, row in
                                            rowButton(row, isSelected: row.id == selectedRowID)
                                                .id(row.id)
                                            if idx < section.rows.count - 1 {
                                                Divider().padding(.leading, 34).opacity(0.55)
                                            }
                                        }
                                    }
                                    .background(.background, in: .rect(cornerRadius: 14, style: .continuous))
                                    .shadow(color: Theme.brand.opacity(0.08), radius: 10, y: 4)
                                }
                            } header: {
                                sectionHeader(section, expanded: expanded)
                            }
                        }

                        if totalMatched > visibleLimit {
                            Button {
                                visibleLimit += 100
                            } label: {
                                Text("加载更早的 \(totalMatched - visibleLimit) 条记录")
                                    .font(.callout.weight(.medium))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(.bordered)
                            .padding(.top, 4)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                }
            }
            .onChange(of: selectedRowID) { _, newID in
                guard let newID else { return }
                withAnimation(.easeInOut(duration: 0.14)) {
                    proxy.scrollTo(newID, anchor: .center)
                }
            }
        }
    }

    private func sectionHeader(_ section: HistorySection, expanded: Bool) -> some View {
        Button {
            toggleSection(section.id)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(expanded ? 90 : 0))
                    .animation(.easeInOut(duration: 0.15), value: expanded)

                Text(section.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()

                HStack(spacing: 6) {
                    Text("\(section.operationCount) 次")
                    if section.freed >= 0.001 {
                        Text("·")
                        Text(section.freed.gbText)
                            .fontWeight(.semibold)
                            .foregroundStyle(.primary)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }

    private func rowButton(_ row: HistoryRow, isSelected: Bool) -> some View {
        let e = row.primary
        let significant = row.freed >= 0.01 // >= 10 MB 视觉加权
        let isTodayOrYesterday = Calendar.current.isDateInToday(e.date) || Calendar.current.isDateInYesterday(e.date)
        let timeText = isTodayOrYesterday
            ? e.date.formatted(.dateTime.hour().minute())
            : e.date.formatted(.dateTime.month().day().hour().minute())

        return Button {
            withAnimation(.easeInOut(duration: 0.12)) {
                showOverview = false
                selectedRowID = row.id
            }
        } label: {
            HStack(spacing: 10) {
                // 来源/状态色点
                Circle()
                    .fill(row.canRestore ? Color.blue : row.category.color.opacity(significant ? 0.9 : 0.45))
                    .frame(width: 8, height: 8)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(e.title)
                            .font(.callout.weight(isSelected || significant ? .semibold : .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        if row.isMerged {
                            Text("×\(row.entries.count)")
                                .font(.caption2.weight(.semibold))
                                .monospacedDigit()
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .foregroundStyle(.secondary)
                                .background(.quaternary.opacity(0.8), in: .capsule)
                        }
                    }

                    HStack(spacing: 4) {
                        Text(Copy.text(e.source))
                        Text("·")
                        Text(timeText)
                        if row.fileCount > 1 {
                            Text("·")
                            Text("\(row.fileCount) 项")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(sizeLabel(for: row))
                        .font(.callout.weight(significant ? .semibold : .regular))
                        .monospacedDigit()
                        .foregroundStyle(significant ? .primary : .secondary)
                    if row.canRestore {
                        Text("可恢复")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.blue)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                isSelected ? Theme.brand.opacity(0.12) : Color.clear
            )
            .overlay(alignment: .leading) {
                if isSelected {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Theme.brand)
                        .frame(width: 3)
                        .padding(.vertical, 6)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 右栏（详情 / 月度概览）

    @ViewBuilder
    private func rightPane(selectedRow: HistoryRow?, allRows: [HistoryRow]) -> some View {
        if let row = selectedRow, !showOverview {
            detailView(row)
        } else {
            overviewPane(allRows: allRows)
        }
    }

    private func detailView(_ row: HistoryRow) -> some View {
        let e = row.primary
        let badge = stateBadge(for: e)

        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // 详情头部
                HStack(alignment: .top, spacing: 14) {
                    detailIcon(for: row)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(e.title)
                                .font(.title3.weight(.bold))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            Chip(text: badge.0, tint: badge.1)
                        }

                        HStack(spacing: 6) {
                            Text(Copy.text(e.source))
                            Text("·")
                            if row.isMerged {
                                Text("当日合并 \(row.entries.count) 次 · 最近一次 \(e.date.formatted(.dateTime.month().day().hour().minute()))")
                            } else {
                                Text(e.date.formatted(.dateTime.year().month().day().hour().minute()))
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
                .padding(18)
                .card()

                // 空间核对卡（有释放量或有实测值时显示）
                if row.entries.contains(where: { $0.actualFreed != nil }) || row.freed > 0 || row.estimatedTotal > 0 {
                    spaceCheckCard(for: row)
                }

                // 单条 vs 合并多条明细
                if row.isMerged {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("包含的 \(row.entries.count) 次操作")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)

                        ForEach(row.entries) { item in
                            mergedEntryCard(item)
                        }
                    }
                } else {
                    if let note = e.commandNote {
                        commandCard(note: note, freed: e.total, copyID: e.id.uuidString)
                    }
                    if !e.files.isEmpty {
                        filesCard(files: e.files)
                    }
                }

                // 底部说明与旧版恢复操作
                footerCard(for: row)
            }
            .padding(22)
        }
    }

    @ViewBuilder
    private func detailIcon(for row: HistoryRow) -> some View {
        if let appFile = row.primary.files.first(where: { $0.originalPath.hasSuffix(".app") }) {
            FileIcon(path: appFile.originalPath, folder: false, size: 42)
        } else {
            SymbolTile(symbol: row.category.symbol, tint: row.category.color, size: 40)
        }
    }

    private func spaceCheckCard(for row: HistoryRow) -> some View {
        let actualValues = row.entries.compactMap(\.actualFreed)
        let hasActual = !actualValues.isEmpty
        let actualSum = actualValues.reduce(0, +)
        let shortfalls = row.entries.flatMap { $0.shortfall ?? [] }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(hasActual ? "实际腾出" : (row.primary.commandNote != nil ? "约腾出空间" : "涉及大小"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text((hasActual ? actualSum : row.freed).gbText)
                        .font(.system(size: 24, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle((hasActual ? actualSum : row.freed) >= 0.01 ? Theme.brand : .primary)
                }

                if hasActual {
                    Divider().frame(height: 32)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("删前预计")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(row.estimatedTotal.gbText)
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if row.fileCount > 0 {
                    VStack(alignment: .trailing, spacing: 3) {
                        Text("项目数")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("\(row.fileCount) 项")
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                    }
                }
            }

            if !shortfalls.isEmpty {
                Divider().opacity(0.6)
                VStack(alignment: .leading, spacing: 5) {
                    Label("为什么实际腾出比预计少", systemImage: "info.circle")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                    ForEach(Array(shortfalls.enumerated()), id: \.offset) { _, reason in
                        Text("· \(reason)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(16)
        .card()
    }

    private func commandCard(note: String, freed: Double, copyID: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("执行的命令", systemImage: "terminal")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    copyToPasteboard(note, key: "cmd-\(copyID)")
                } label: {
                    Label(copiedKey == "cmd-\(copyID)" ? "已复制" : "复制",
                          systemImage: copiedKey == "cmd-\(copyID)" ? "checkmark" : "doc.on.doc")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
            }

            Text(note)
                .font(.callout.monospaced())
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.45), in: .rect(cornerRadius: 10, style: .continuous))
        }
        .padding(16)
        .card()
    }

    private func filesCard(files: [TrashedFile]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("项目清单（\(files.count)）")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }

            VStack(spacing: 0) {
                ForEach(Array(files.enumerated()), id: \.offset) { idx, file in
                    HStack(spacing: 10) {
                        FileIcon(path: file.originalPath, folder: file.folder, size: 22)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(file.name)
                                .font(.callout.weight(.medium))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Text(file.originalPath)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .help(file.originalPath)

                        Spacer(minLength: 8)

                        Text(file.size.gbText)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()

                        Button {
                            copyToPasteboard(file.originalPath, key: "path-\(file.originalPath)-\(idx)")
                        } label: {
                            Image(systemName: copiedKey == "path-\(file.originalPath)-\(idx)" ? "checkmark" : "doc.on.doc")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("复制路径")
                    }
                    .padding(.vertical, 8)

                    if idx < files.count - 1 {
                        Divider().padding(.leading, 32).opacity(0.5)
                    }
                }
            }
        }
        .padding(16)
        .card()
    }

    private func mergedEntryCard(_ item: HistoryEntry) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(item.date.formatted(.dateTime.hour().minute()))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                Spacer()
                Text((item.actualFreed ?? item.total).gbText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            if let note = item.commandNote {
                Text(note)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !item.files.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(item.files.enumerated()), id: \.offset) { _, f in
                        HStack(spacing: 8) {
                            FileIcon(path: f.originalPath, folder: f.folder, size: 18)
                            Text(f.name)
                                .font(.caption)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Text(f.size.gbText)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        .help(f.originalPath)
                    }
                }
            }
        }
        .padding(14)
        .card()
    }

    private func footerCard(for row: HistoryRow) -> some View {
        let e = row.primary
        let canRestore = row.canRestore
        let noteText: String = {
            if e.deleted == true { return "直接删除，没有进废纸篓" }
            if e.restored { return "已放回原来的文件夹" }
            if canRestore { return "还在废纸篓里，清空之前随时可以放回" }
            if e.files.isEmpty { return "工具命令直接清理，不经过废纸篓，需要时会重新下载" }
            return "废纸篓已经清空，不能再放回"
        }()

        return HStack(spacing: 10) {
            Image(systemName: canRestore ? "arrow.uturn.backward.circle.fill" : "info.circle")
                .foregroundStyle(canRestore ? Color.blue : .secondary)
            Text(Copy.text(noteText))
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            if canRestore, let restorable = row.entries.first(where: \.canRestore) {
                Button("放回原处") {
                    withAnimation { model.restore(restorable.id) }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.background.opacity(0.55), in: .rect(cornerRadius: 12, style: .continuous))
    }

    // MARK: - 右栏月度概览

    private func overviewPane(allRows: [HistoryRow]) -> some View {
        let categories: [CategoryFilter] = [.apps, .files, .dev, .rules]
        let breakdown: [(cat: CategoryFilter, freed: Double, count: Int)] = categories.map { cat in
            let items = monthEntries.filter { CategoryFilter.classify($0) == cat }
            let sum = items.reduce(0) { $0 + ($1.actualFreed ?? $1.total) }
            return (cat, sum, items.count)
        }
        let maxCat = breakdown.map(\.freed).max() ?? 0
        let topRows = Array(
            allRows
                .filter { $0.freed > 0 }
                .sorted { $0.freed > $1.freed }
                .prefix(5)
        )

        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // 核心指标卡
                HStack(spacing: 12) {
                    StatTile(value: monthFreed.gbText, label: "本月通过 Adieu 腾出", tint: Theme.brand)
                    StatTile(value: "\(monthEntries.count) 次", label: "本月操作次数")
                    StatTile(value: totalFreedAllTime.gbText, label: "记录累计腾出")
                }

                if stillInTrash > 0 {
                    HStack(spacing: 8) {
                        Image(systemName: "trash")
                            .foregroundStyle(.blue)
                        Text("以前移到废纸篓的还有 \(stillInTrash.gbText) 没清空，可切到「可恢复」筛选查看")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                }

                // 按来源分布（复用 Adieu 长条图语言）
                VStack(alignment: .leading, spacing: 14) {
                    Text("本月腾出分布")
                        .font(.headline)

                    SegmentBar(
                        segments: breakdown.filter { $0.freed > 0 }.map {
                            .init(value: $0.freed, color: $0.cat.color)
                        },
                        height: 10
                    )

                    VStack(spacing: 10) {
                        ForEach(breakdown, id: \.cat.id) { item in
                            HStack(spacing: 10) {
                                Circle().fill(item.cat.color).frame(width: 8, height: 8)
                                Text(Copy.text(item.cat.rawValue))
                                    .font(.callout)
                                    .frame(width: 68, alignment: .leading)
                                GeometryReader { geo in
                                    let ratio = maxCat > 0 ? item.freed / maxCat : 0
                                    Capsule()
                                        .fill(item.cat.color.opacity(0.75))
                                        .frame(width: max(item.freed > 0 ? 6 : 0, geo.size.width * ratio), height: 6)
                                        .frame(maxHeight: .infinity, alignment: .center)
                                }
                                .frame(height: 14)
                                Text("\(item.count) 次")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                    .frame(width: 44, alignment: .trailing)
                                Text(item.freed.gbText)
                                    .font(.callout.weight(.medium))
                                    .monospacedDigit()
                                    .frame(width: 72, alignment: .trailing)
                            }
                        }
                    }
                }
                .padding(18)
                .card()

                // 释放最多的前 5 次操作
                if !topRows.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("腾出空间最多")
                            .font(.headline)

                        VStack(spacing: 0) {
                            ForEach(Array(topRows.enumerated()), id: \.element.id) { idx, row in
                                Button {
                                    withAnimation(.easeInOut(duration: 0.14)) {
                                        selectedRowID = row.id
                                        showOverview = false
                                    }
                                } label: {
                                    HStack(spacing: 10) {
                                        Circle().fill(row.category.color).frame(width: 8, height: 8)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(row.primary.title)
                                                .font(.callout.weight(.medium))
                                                .lineLimit(1)
                                            Text("\(Copy.text(row.primary.source)) · \(row.primary.date.formatted(.dateTime.month().day()))")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Text(row.freed.gbText)
                                            .font(.callout.weight(.semibold))
                                            .monospacedDigit()
                                        Image(systemName: "chevron.right")
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(.vertical, 9)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if idx < topRows.count - 1 {
                                    Divider().padding(.leading, 18).opacity(0.5)
                                }
                            }
                        }
                    }
                    .padding(18)
                    .card()
                }
            }
            .padding(22)
        }
    }

    // MARK: - 辅助逻辑

    private func initializeCollapseIfNeeded(sections: [HistorySection]) {
        guard !didInitCollapse else { return }
        didInitCollapse = true
        // 默认只展开最近 2 个时间分组，更早的自动折叠
        if sections.count > 2 {
            collapsedSections = Set(sections.dropFirst(2).map(\.id))
        }
    }

    private func isSectionExpanded(_ id: String) -> Bool {
        // 搜索或筛选时自动展开全部匹配分组
        if isSearchingOrFiltering { return true }
        return !collapsedSections.contains(id)
    }

    private func toggleSection(_ id: String) {
        withAnimation(.easeInOut(duration: 0.16)) {
            if collapsedSections.contains(id) {
                collapsedSections.remove(id)
            } else {
                collapsedSections.insert(id)
            }
        }
    }

    private func moveSelection(by delta: Int, in rows: [HistoryRow], currentID: String?) -> KeyPress.Result {
        guard !rows.isEmpty else { return .ignored }
        let idx = rows.firstIndex { $0.id == currentID } ?? 0
        let next = max(0, min(rows.count - 1, idx + delta))
        withAnimation(.easeInOut(duration: 0.12)) {
            showOverview = false
            selectedRowID = rows[next].id
        }
        return .handled
    }

    private func sizeLabel(for row: HistoryRow) -> String {
        if row.primary.commandNote != nil && row.primary.actualFreed == nil {
            return "约 \(row.freed.gbText)"
        }
        return row.freed.gbText
    }

    private func stateBadge(for e: HistoryEntry) -> (String, Color) {
        let canRestore = e.canRestore
        if e.deleted == true { return ("已删除", .secondary) }
        if e.restored { return ("已放回", .secondary) }
        if canRestore { return ("可恢复", .blue) }
        if e.files.isEmpty && e.commandNote != nil { return ("命令清理", .orange) }
        return ("已清空", .red)
    }

    private func copyToPasteboard(_ text: String, key: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedKey = key
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            if copiedKey == key { copiedKey = nil }
        }
    }
}
