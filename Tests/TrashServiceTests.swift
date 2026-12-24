import Darwin
import Foundation

enum AppSection: String, CaseIterable, Identifiable, Hashable, Sendable {
    case home, apps, leftovers, launch, installers, captures, bigFiles, stale, cloudDrive, mover, devTools
    var id: String { rawValue }
}

/// TrashService 对抗性安全边界与核心保护单测
@main
struct TrashServiceTests {
    struct Fail: Error, CustomStringConvertible {
        let description: String
    }

    static func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        if !condition() { throw Fail(description: message) }
    }

    static func expectRefused(_ work: () throws -> Void, _ message: String) throws {
        do {
            try work()
            throw Fail(description: "应当被拒绝但放行了：\(message)")
        } catch is TrashService.Refusal {
            return
        }
    }

    static func main() throws {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.standardizedFileURL.resolvingSymlinksInPath()
        let base = URL(filePath: FileManager.default.currentDirectoryPath)
            .appending(path: "scratch/trash-service-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: base) }

        // 1. 保护名单双向与大小写 / Unicode 归一化
        let protected = ["~/Documents/SecretVault", "~/Library/Keychains"]
        let secretUpper = home.appending(path: "Documents/SECRETVAULT/key.pem").path
        try expect(TrashService.isProtected(secretUpper, protected: protected), "APFS 大小写不敏感应命中保护名单")
        let parentOfSecret = home.appending(path: "Documents").path
        try expect(TrashService.isProtected(parentOfSecret, protected: protected), "保护目录的父级应被双向保护")
        let siblingPrefix = home.appending(path: "Documents/SecretVault2/file.txt").path
        try expect(!TrashService.isProtected(siblingPrefix, protected: protected), "同前缀兄弟目录不应被误判为受保护")

        // Unicode NFC vs NFD（é）
        let nfc = "caf\u{00E9}"
        let nfd = "cafe\u{0301}"
        try expect(
            TrashService.isProtected(home.appending(path: "Documents/\(nfd)/a.txt").path,
                                     protected: ["~/Documents/\(nfc)"]),
            "Unicode NFC/NFD 应视为同一受保护路径"
        )

        // 2. 路径越界、.. 穿越、前缀碰撞
        try expectRefused({
            try TrashService.check(URL(filePath: "/System/Library/CoreServices"), protected: [])
        }, "/System 目录")

        try expectRefused({
            try TrashService.check(home, protected: [])
        }, "家目录本身")

        try expectRefused({
            try TrashService.check(home.appending(path: "Downloads"), protected: [])
        }, "家目录第一层 Downloads")

        try expectRefused({
            try TrashService.check(home.appending(path: "Library/Caches"), protected: [])
        }, "资源库第二层 Caches 本身")

        try expectRefused({
            try TrashService.check(URL(filePath: "/Volumes"), protected: [])
        }, "/Volumes 本身")

        // 3. 祖先符号链接穿越拦截（在允许的 /Volumes/.../scratch 下测试）
        let realTargetDir = base.appending(path: "real-dir", directoryHint: .isDirectory)
        try fm.createDirectory(at: realTargetDir, withIntermediateDirectories: true)
        let realFile = realTargetDir.appending(path: "payload.txt")
        try "hello".write(to: realFile, atomically: true, encoding: .utf8)

        let linkDir = base.appending(path: "link-dir")
        try fm.createSymbolicLink(at: linkDir, withDestinationURL: realTargetDir)
        let throughLink = linkDir.appending(path: "payload.txt")

        try expectRefused({
            try TrashService.check(throughLink, protected: [])
        }, "经过软链祖先目录的路径必须被拒绝")

        // 合法直达路径（在 /Volumes/S690/... 下 >= 3 层）应允许通过并可删除
        try TrashService.check(realFile, protected: [])
        let outcome = TrashService.delete([realFile], protected: [])
        try expect(outcome.done.count == 1 && outcome.failed.isEmpty, "合法临时文件应能正常删除")
        try expect(!fm.fileExists(atPath: realFile.path), "文件应已被删除")

        // 4. symbolicLinkOnly 仅删软链本身，不动目标
        let targetKeep = realTargetDir.appending(path: "keep.txt")
        try "keep".write(to: targetKeep, atomically: true, encoding: .utf8)
        let leafLink = base.appending(path: "leaf-link")
        try fm.createSymbolicLink(at: leafLink, withDestinationURL: targetKeep)
        let linkOutcome = TrashService.delete([leafLink], protected: [], symbolicLinkOnly: true)
        try expect(linkOutcome.done.count == 1 && linkOutcome.failed.isEmpty, "应仅删除叶子软链")
        try expect(fm.fileExists(atPath: targetKeep.path), "软链指向的目标文件必须保留")

        // 5. SIP / 不可变标志检测
        let immutableFile = realTargetDir.appending(path: "immutable.txt")
        try "lock".write(to: immutableFile, atomically: true, encoding: .utf8)
        try expect(!TrashService.isSystemProtected(immutableFile), "普通文件不应被判为系统保护")
        guard chflags(immutableFile.path, UInt32(UF_IMMUTABLE)) == 0 else {
            throw Fail(description: "无法设置 UF_IMMUTABLE")
        }
        defer { _ = chflags(immutableFile.path, 0) }
        try expect(TrashService.isSystemProtected(immutableFile), "带 UF_IMMUTABLE 标记的文件应被识别为不可删")

        print("TrashService adversarial security tests passed.")
    }
}
