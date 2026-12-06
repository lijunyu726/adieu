import CoreServices
import Foundation

/// 盯着装应用的几个文件夹（应用程序、输入法），有应用装进来、删掉、改名就回调。
/// FSEvents 默认按文件夹报变化，而且会递归：应用自己更新时改的是包里的文件，
/// 报上来的是 `某某.app/Contents/...`，这种不算，只认根目录本身和根目录下一层的普通文件夹（如“实用工具”），
/// 和 `AppBundleIndex.installed(in:depth: 1)` 列应用的深度一致。
final class AppFolderWatcher {
    private var stream: FSEventStreamRef?
    private let roots: [String]
    private let onChange: () -> Void

    /// 不存在的根目录（很多人没有 ~/Applications）不盯；回调在主线程
    init?(roots: [URL], onChange: @escaping () -> Void) {
        // 用 realpath 取真实路径，和 FSEvents 报的一致；resolvingSymlinksInPath 会把 /private/tmp 写成 /tmp，对不上
        let paths = roots.compactMap { url -> String? in
            guard let real = realpath(url.path, nil) else { return nil }
            defer { free(real) }
            return String(cString: real)
        }
        guard !paths.isEmpty else { return nil }
        self.roots = paths
        self.onChange = onChange

        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
            guard let info else { return }
            let watcher = Unmanaged<AppFolderWatcher>.fromOpaque(info).takeUnretainedValue()
            let list = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] ?? []
            let changed = (0..<min(count, list.count)).contains { watcher.matters(list[$0], flags: flags[$0]) }
            if changed { watcher.onChange() }
        }
        // 1 秒合并一次：拷一个大应用会连着报很多次
        guard let stream = FSEventStreamCreate(nil, callback, &context, paths as CFArray,
                                               FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1.0,
                                               FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes)) else { return nil }
        self.stream = stream
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }

    /// 这条变化会不会改变应用列表
    func matters(_ path: String, flags: FSEventStreamEventFlags) -> Bool {
        // 系统丢了事件、要求重扫子目录，或者根目录本身被换掉：都按变了处理
        let rescan = FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged)
        if flags & rescan != 0 { return true }
        let dir = path.hasSuffix("/") ? String(path.dropLast()) : path
        for root in roots {
            if dir == root { return true }
            guard dir.hasPrefix(root + "/") else { continue }
            let rest = dir.dropFirst(root.count + 1)
            // 根目录下一层的普通文件夹（实用工具之类）；应用包里面的变化不算
            return !rest.contains("/") && !rest.hasSuffix(".app")
        }
        return false
    }
}
