import AppKit
import Darwin
import Foundation

public enum AppControl {
    public static let selfBundleIdentifier = "local.mactik"

    public static func canStop(bundlePath: String) -> Bool {
        let blocked = [
            "/System/Library/CoreServices/Finder.app",
            "/System/Library/CoreServices/Dock.app",
        ]
        if blocked.contains(bundlePath) { return false }
        if bundlePath.contains("Mac App Dashboard.app") || bundlePath.contains("MacScope.app") || bundlePath.contains("MacTik.app") { return false }
        if Bundle(url: URL(fileURLWithPath: bundlePath))?.bundleIdentifier == selfBundleIdentifier {
            return false
        }
        return bundlePath.hasSuffix(".app")
    }

    public static func canUninstall(bundlePath: String) -> Bool {
        let homeApps = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications").path
        let allowed = bundlePath.hasPrefix("/Applications/") || bundlePath.hasPrefix(homeApps + "/")
        guard allowed, bundlePath.hasSuffix(".app") else { return false }
        if bundlePath.contains("Mac App Dashboard.app") || bundlePath.contains("MacScope.app") || bundlePath.contains("MacTik.app") { return false }
        return canStop(bundlePath: bundlePath)
    }

    @discardableResult
    public static func stop(pids: [Int32], bundlePath: String) -> Int {
        guard canStop(bundlePath: bundlePath) else { return 0 }
        var stopped = 0
        let unique = Array(Set(pids))

        for pid in unique {
            if let app = NSRunningApplication(processIdentifier: pid) {
                if app.terminate() { stopped += 1 }
            } else if kill(pid, SIGTERM) == 0 {
                stopped += 1
            }
        }

        Thread.sleep(forTimeInterval: 0.4)

        for pid in unique where isAlive(pid) {
            if let app = NSRunningApplication(processIdentifier: pid) {
                _ = app.forceTerminate()
            } else {
                _ = kill(pid, SIGKILL)
            }
        }
        return stopped
    }

    public static func uninstall(bundlePath: String, pids: [Int32], includeLeftovers: Bool = true) throws {
        guard canUninstall(bundlePath: bundlePath) else {
            throw AppControlError.protectedApp
        }
        if !pids.isEmpty {
            _ = stop(pids: pids, bundlePath: bundlePath)
            Thread.sleep(forTimeInterval: 0.3)
        }
        try PathGuard.trash(bundlePath)
        if includeLeftovers {
            for leftover in AppLeftovers.paths(forBundle: bundlePath) where PathGuard.canTrash(leftover) {
                try? PathGuard.trash(leftover)
            }
        }
    }

    public static func emptyCacheFolder(_ path: String) throws {
        guard PathGuard.canTrash(path) else { throw AppControlError.protectedPath }
        let url = URL(fileURLWithPath: path)
        let children = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
        for child in children {
            try PathGuard.trash(child.path)
        }
    }

    public static func installedApps(runningPaths: Set<String>, diskSize: (String) -> UInt64) -> [InstalledApp] {
        let roots = [
            "/Applications",
            "/Applications/Utilities",
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path,
        ]
        var seen = Set<String>()
        var apps: [InstalledApp] = []

        for root in roots {
            guard let items = try? FileManager.default.contentsOfDirectory(atPath: root) else { continue }
            for item in items where item.hasSuffix(".app") {
                let path = (root as NSString).appendingPathComponent(item)
                if seen.contains(path) { continue }
                seen.insert(path)
                let url = URL(fileURLWithPath: path)
                apps.append(
                    InstalledApp(
                        name: AppIdentity.displayName(forBundle: url),
                        bundlePath: path,
                        diskBytes: diskSize(path),
                        isRunning: runningPaths.contains(path),
                        canUninstall: canUninstall(bundlePath: path)
                    )
                )
            }
        }

        return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func isAlive(_ pid: Int32) -> Bool {
        kill(pid, 0) == 0
    }
}

public enum AppControlError: LocalizedError {
    case protectedApp
    case protectedPath

    public var errorDescription: String? {
        switch self {
        case .protectedApp:
            return "This application is protected and cannot be removed."
        case .protectedPath:
            return "This path is protected and cannot be moved to the Trash."
        }
    }
}
