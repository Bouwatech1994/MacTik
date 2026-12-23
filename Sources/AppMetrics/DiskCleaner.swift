import AppKit
import Foundation

public enum CleanTier: String, CaseIterable, Sendable, Identifiable {
    case safe, apps, simulators, dev
    public var id: String { rawValue }
}

public enum CleanAction: String, Sendable {
    case emptyContents
    case removePath
    case eraseSimulators
    case keep
}

public enum CleanMode: Sendable {
    case simulate
    case apply
}

public struct CleanCandidate: Identifiable, Sendable, Equatable {
    public var id: String { "\(tier.rawValue)|\(action.rawValue)|\(path)" }
    public var tier: CleanTier
    public var name: String
    public var path: String
    public var bytes: UInt64
    public var action: CleanAction
    public var blockedReason: String?
    public var note: String?

    public init(
        tier: CleanTier,
        name: String,
        path: String,
        bytes: UInt64,
        action: CleanAction,
        blockedReason: String? = nil,
        note: String? = nil
    ) {
        self.tier = tier
        self.name = name
        self.path = path
        self.bytes = bytes
        self.action = action
        self.blockedReason = blockedReason
        self.note = note
    }

    public var isCleanable: Bool {
        action != .keep && blockedReason == nil && bytes > 0
    }
}

public struct CleanPlan: Sendable, Equatable {
    public var candidates: [CleanCandidate]
    public var diskFreeBytes: UInt64
    public var diskTotalBytes: UInt64
    public var analyzedAt: Date

    public init(
        candidates: [CleanCandidate],
        diskFreeBytes: UInt64,
        diskTotalBytes: UInt64,
        analyzedAt: Date = Date()
    ) {
        self.candidates = candidates
        self.diskFreeBytes = diskFreeBytes
        self.diskTotalBytes = diskTotalBytes
        self.analyzedAt = analyzedAt
    }

    public static let empty = CleanPlan(candidates: [], diskFreeBytes: 0, diskTotalBytes: 0)

    public func items(for tier: CleanTier) -> [CleanCandidate] {
        candidates.filter { $0.tier == tier }.sorted { $0.bytes > $1.bytes }
    }

    public func reclaimableBytes(for tier: CleanTier? = nil) -> UInt64 {
        candidates
            .filter { candidate in
                candidate.isCleanable && (tier == nil || candidate.tier == tier)
            }
            .reduce(0) { $0 + $1.bytes }
    }
}

public struct CleanResult: Sendable, Equatable {
    public var simulated: Bool
    public var plannedBytes: UInt64
    public var cleaned: [CleanCandidate]
    public var refused: [CleanCandidate]

    public init(simulated: Bool, plannedBytes: UInt64, cleaned: [CleanCandidate], refused: [CleanCandidate]) {
        self.simulated = simulated
        self.plannedBytes = plannedBytes
        self.cleaned = cleaned
        self.refused = refused
    }
}

public struct VerifyCheck: Identifiable, Sendable, Equatable {
    public var id: String { title }
    public var title: String
    public var detail: String
    public var ok: Bool
    public var warning: Bool

    public init(title: String, detail: String, ok: Bool, warning: Bool = false) {
        self.title = title
        self.detail = detail
        self.ok = ok
        self.warning = warning
    }
}

public struct VerifyReport: Sendable, Equatable {
    public var diskFreeBytes: UInt64
    public var snapshotCount: Int
    public var checks: [VerifyCheck]

    public init(diskFreeBytes: UInt64, snapshotCount: Int, checks: [VerifyCheck]) {
        self.diskFreeBytes = diskFreeBytes
        self.snapshotCount = snapshotCount
        self.checks = checks
    }

    public var failedCount: Int { checks.filter { !$0.ok && !$0.warning }.count }
    public var warningCount: Int { checks.filter(\.warning).count }
}

public enum CleanGuard {
    public static func refusal(
        for path: String,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> String? {
        if path.contains("..") { return "path contains .." }
        let resolved = URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
        let homePath = home.resolvingSymlinksInPath().standardizedFileURL.path
        if resolved == homePath || resolved == homePath + "/" { return "refuses the home folder" }
        if resolved == "/" || resolved.hasPrefix("/System") || resolved.hasPrefix("/usr")
            || resolved.hasPrefix("/bin") || resolved.hasPrefix("/sbin") {
            return "refuses a system path"
        }

        let blockedRoots = [
            "Desktop", "Documents", "Downloads", "Pictures", "Movies", "Music",
            "Library", "Applications", ".ssh", ".gnupg",
        ].map { homePath + "/" + $0 }
        if blockedRoots.contains(resolved) { return "refuses a protected folder" }
        if resolved.hasPrefix(homePath + "/.ssh/") || resolved.hasPrefix(homePath + "/.gnupg/") {
            return "refuses a secrets folder"
        }
        if DiskScanner.isProtectedMedia(URL(fileURLWithPath: resolved)) {
            return "refuses a media library"
        }

        let allowed = resolved.hasPrefix(homePath + "/")
            || resolved.hasPrefix("/Library/Caches/")
            || resolved.hasPrefix("/Library/Developer/CoreSimulator")
        if !allowed { return "refuses a path outside the home folder" }
        return nil
    }

    public static func canClean(
        _ path: String,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> Bool {
        refusal(for: path, home: home) == nil
    }
}

public enum DiskCleaner {
    public static let staleDays = 30

    public static func diskSpace() -> (free: UInt64, total: UInt64) {
        let url = URL(fileURLWithPath: "/System/Volumes/Data")
        let values = try? url.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeTotalCapacityKey,
        ])
        let free = UInt64(values?.volumeAvailableCapacityForImportantUsage ?? 0)
        let total = UInt64(values?.volumeTotalCapacity ?? 0)
        return (free, total)
    }

    public static func analyze(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        projectRoots: [URL]? = nil,
        staleDays: Int = DiskCleaner.staleDays,
        runningBundleIDs: Set<String>? = nil,
        isCancelled: (@Sendable () -> Bool)? = nil
    ) -> CleanPlan {
        let running = runningBundleIDs ?? currentRunningBundleIDs()
        var candidates: [CleanCandidate] = []
        candidates.append(contentsOf: safeCandidates(home: home, isCancelled: isCancelled))
        candidates.append(contentsOf: appCandidates(home: home, running: running, isCancelled: isCancelled))
        candidates.append(contentsOf: simulatorCandidates(home: home, isCancelled: isCancelled))
        let roots = projectRoots ?? defaultProjectRoots(home: home)
        candidates.append(contentsOf: devCandidates(home: home, roots: roots, staleDays: staleDays, isCancelled: isCancelled))
        let space = diskSpace()
        return CleanPlan(
            candidates: candidates.filter { $0.bytes > 0 || $0.action == .keep || $0.blockedReason != nil },
            diskFreeBytes: space.free,
            diskTotalBytes: space.total
        )
    }

    public static func run(
        _ plan: CleanPlan,
        tier: CleanTier? = nil,
        mode: CleanMode,
        confirmed: Bool,
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        runningBundleIDs: Set<String>? = nil
    ) -> CleanResult {
        let selected = plan.candidates.filter { tier == nil || $0.tier == tier }
        let planned = selected.filter(\.isCleanable).reduce(UInt64(0)) { $0 + $1.bytes }
        if mode == .simulate || !confirmed {
            return CleanResult(simulated: true, plannedBytes: planned, cleaned: [], refused: selected.filter { $0.blockedReason != nil })
        }

        let running = runningBundleIDs ?? currentRunningBundleIDs()
        var cleaned: [CleanCandidate] = []
        var refused: [CleanCandidate] = []
        for candidate in selected {
            if candidate.action == .keep {
                continue
            }
            if let reason = CleanGuard.refusal(for: candidate.path, home: home) {
                var blocked = candidate
                blocked.blockedReason = reason
                refused.append(blocked)
                continue
            }
            if candidate.tier == .apps, appIsRunning(for: candidate.path, running: running) {
                var blocked = candidate
                blocked.blockedReason = "close the app before cleaning"
                refused.append(blocked)
                continue
            }
            do {
                try apply(candidate, home: home)
                cleaned.append(candidate)
            } catch {
                var blocked = candidate
                blocked.blockedReason = error.localizedDescription
                refused.append(blocked)
            }
        }
        return CleanResult(simulated: false, plannedBytes: planned, cleaned: cleaned, refused: refused)
    }

    public static func verify(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        cleaned: [CleanCandidate] = []
    ) -> VerifyReport {
        let space = diskSpace()
        var checks: [VerifyCheck] = []
        let snapshots = localSnapshotCount()
        if snapshots > 0 {
            checks.append(VerifyCheck(
                title: "APFS snapshots",
                detail: "\(snapshots) local snapshot(s) may hold deleted space",
                ok: true,
                warning: true
            ))
        } else {
            checks.append(VerifyCheck(title: "APFS snapshots", detail: "No local snapshot is holding deleted space", ok: true))
        }

        for candidate in cleaned where candidate.action == .removePath {
            let project = URL(fileURLWithPath: candidate.path).deletingLastPathComponent()
            let marker = reinstallMarker(forArtifact: URL(fileURLWithPath: candidate.path).lastPathComponent, project: project)
            if FileManager.default.fileExists(atPath: candidate.path) {
                checks.append(VerifyCheck(title: candidate.name, detail: "Artifact is still present", ok: false))
            } else if let marker {
                checks.append(VerifyCheck(title: candidate.name, detail: "Removed; \(marker) is still there to reinstall", ok: true))
            } else {
                checks.append(VerifyCheck(title: candidate.name, detail: "Removed, but no reinstall marker was found", ok: true, warning: true))
            }
        }

        let npm = home.appendingPathComponent(".npm/_cacache")
        if FileManager.default.fileExists(atPath: npm.path) {
            checks.append(VerifyCheck(title: "npm cache", detail: "Cache folder is present and can refill", ok: true))
        } else {
            checks.append(VerifyCheck(title: "npm cache", detail: "Cache is empty and will refill on next install", ok: true))
        }

        if commandExists("xcrun") {
            checks.append(VerifyCheck(title: "Xcode tools", detail: "xcrun is available", ok: true))
        }

        return VerifyReport(diskFreeBytes: space.free, snapshotCount: snapshots, checks: checks)
    }

    private static func apply(_ candidate: CleanCandidate, home: URL) throws {
        switch candidate.action {
        case .keep:
            return
        case .emptyContents:
            try AppControl.emptyCacheFolder(candidate.path)
        case .removePath:
            try PathGuard.trash(candidate.path)
        case .eraseSimulators:
            try eraseSimulators()
        }
        _ = home
    }

    private static func safeCandidates(home: URL, isCancelled: (@Sendable () -> Bool)?) -> [CleanCandidate] {
        let entries: [(String, String)] = [
            (".cache/uv", "uv packages"),
            (".npm/_cacache", "npm"),
            (".npm/_npx", "npx"),
            (".npm/_logs", "npm logs"),
            ("Library/Caches/pnpm", "pnpm"),
            (".bun/install/cache", "bun"),
            ("Library/Caches/pip", "pip"),
            ("Library/Caches/node-gyp", "node-gyp"),
            ("Library/Caches/CocoaPods", "CocoaPods"),
            ("Library/Caches/Homebrew", "Homebrew"),
            ("Library/Caches/ms-playwright", "Playwright"),
            (".cache/puppeteer", "Puppeteer"),
            (".cache/selenium", "Selenium"),
            (".cache/huggingface/hub", "HuggingFace models"),
            (".cache/huggingface/datasets", "HuggingFace datasets"),
            ("Library/Logs", "App logs"),
            ("Library/Caches/typescript", "TypeScript"),
            (".Trash", "Trash"),
        ]
        return entries.compactMap { relative, name in
            measure(
                home.appendingPathComponent(relative),
                tier: .safe,
                name: name,
                action: .emptyContents,
                home: home,
                isCancelled: isCancelled
            )
        }
    }

    private static func appCandidates(
        home: URL,
        running: Set<String>,
        isCancelled: (@Sendable () -> Bool)?
    ) -> [CleanCandidate] {
        let apps: [(String, String, [String])] = [
            ("Cursor", "com.todesktop.230313mzl4w4u92", [
                "Library/Application Support/Cursor/CachedData",
                "Library/Application Support/Cursor/Cache",
                "Library/Application Support/Cursor/GPUCache",
                "Library/Application Support/Cursor/Code Cache",
                "Library/Application Support/Cursor/DawnGraphiteCache",
                "Library/Application Support/Cursor/DawnWebGPUCache",
                "Library/Application Support/Cursor/CachedExtensionVSIXs",
                "Library/Application Support/Cursor/logs",
                "Library/Caches/Cursor",
            ]),
            ("Google Chrome", "com.google.Chrome", [
                "Library/Caches/Google/Chrome",
                "Library/Application Support/Google/Chrome/OptGuideOnDeviceModel",
            ]),
            ("Microsoft Edge", "com.microsoft.edgemac", [
                "Library/Caches/Microsoft Edge",
            ]),
            ("Visual Studio Code", "com.microsoft.VSCode", [
                "Library/Application Support/Code/CachedData",
                "Library/Application Support/Code/Cache",
            ]),
        ]

        var items: [CleanCandidate] = []
        for (appName, bundleID, paths) in apps {
            let blocked = running.contains(bundleID) || running.contains(where: { $0.hasPrefix(bundleID) })
                ? "Close \(appName) before cleaning"
                : nil
            for relative in paths {
                if var item = measure(
                    home.appendingPathComponent(relative),
                    tier: .apps,
                    name: "\(appName) · \(URL(fileURLWithPath: relative).lastPathComponent)",
                    action: relative.hasSuffix("OptGuideOnDeviceModel") ? .removePath : .emptyContents,
                    home: home,
                    isCancelled: isCancelled
                ) {
                    item.blockedReason = blocked
                    items.append(item)
                }
            }
        }
        return items
    }

    private static func simulatorCandidates(home: URL, isCancelled: (@Sendable () -> Bool)?) -> [CleanCandidate] {
        var items: [CleanCandidate] = []
        let devices = home.appendingPathComponent("Library/Developer/CoreSimulator/Devices")
        if var item = measure(devices, tier: .simulators, name: "iOS simulators", action: .eraseSimulators, home: home, isCancelled: isCancelled) {
            item.note = "Devices stay; their contents are erased"
            items.append(item)
        }
        let extras: [(String, String, CleanAction)] = [
            ("Library/Developer/Xcode/DerivedData", "Xcode DerivedData", .emptyContents),
            ("Library/Developer/Xcode/iOS DeviceSupport", "iOS DeviceSupport", .emptyContents),
            ("Library/Developer/CoreSimulator/Caches", "Simulator caches", .emptyContents),
            (".gradle/caches", "Gradle caches", .emptyContents),
            (".android/cache", "Android cache", .emptyContents),
        ]
        for (relative, name, action) in extras {
            if let item = measure(home.appendingPathComponent(relative), tier: .simulators, name: name, action: action, home: home, isCancelled: isCancelled) {
                items.append(item)
            }
        }
        let archives = home.appendingPathComponent("Library/Developer/Xcode/Archives")
        if var item = measure(archives, tier: .simulators, name: "Xcode Archives", action: .keep, home: home, isCancelled: isCancelled) {
            item.note = "Kept: these are shippable builds"
            items.append(item)
        }
        return items
    }

    private static func defaultProjectRoots(home: URL) -> [URL] {
        ["Desktop", "Documents", "AndroidStudioProjects"].map { home.appendingPathComponent($0) }
    }

    private static func devCandidates(
        home: URL,
        roots: [URL],
        staleDays: Int,
        isCancelled: (@Sendable () -> Bool)?
    ) -> [CleanCandidate] {
        let artifacts: [(String, [String])] = [
            ("node_modules", ["package.json"]),
            (".venv", ["requirements.txt", "pyproject.toml", "setup.py"]),
            ("venv", ["requirements.txt", "pyproject.toml", "setup.py"]),
            (".next", ["package.json"]),
            ("target", ["Cargo.toml", "pom.xml"]),
            ("__pycache__", []),
        ]
        var items: [CleanCandidate] = []
        var seen = Set<String>()
        for root in roots where FileManager.default.fileExists(atPath: root.path) {
            guard let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else { continue }
            for case let url as URL in enumerator {
                if isCancelled?() == true { return items }
                let name = url.lastPathComponent
                if name == ".git" || name == "Library" {
                    enumerator.skipDescendants()
                    continue
                }
                guard artifacts.contains(where: { $0.0 == name }) else { continue }
                enumerator.skipDescendants()
                let path = url.resolvingSymlinksInPath().path
                if path.contains("/node_modules/") { continue }
                guard seen.insert(path).inserted else { continue }
                let project = url.deletingLastPathComponent()
                let markers = artifacts.first { $0.0 == name }?.1 ?? []
                if name != "__pycache__", !markers.contains(where: { FileManager.default.fileExists(atPath: project.appendingPathComponent($0).path) }) {
                    continue
                }
                if !projectIsStale(project, days: staleDays) { continue }
                let bytes = DiskScanner.folderSize(url, isCancelled: isCancelled)
                guard bytes > 0, CleanGuard.canClean(path, home: home) else { continue }
                items.append(CleanCandidate(tier: .dev, name: "\(project.lastPathComponent)/\(name)", path: path, bytes: bytes, action: .removePath))
            }
        }
        return items
    }

    private static func measure(
        _ url: URL,
        tier: CleanTier,
        name: String,
        action: CleanAction,
        home: URL,
        isCancelled: (@Sendable () -> Bool)?
    ) -> CleanCandidate? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        if action != .keep, let reason = CleanGuard.refusal(for: url.path, home: home) {
            return CleanCandidate(tier: tier, name: name, path: url.path, bytes: 0, action: action, blockedReason: reason)
        }
        let bytes = DiskScanner.folderSize(url, isCancelled: isCancelled)
        guard bytes > 0 else { return nil }
        return CleanCandidate(tier: tier, name: name, path: url.path, bytes: bytes, action: action)
    }

    private static func projectIsStale(_ project: URL, days: Int) -> Bool {
        let cutoff = Date().addingTimeInterval(TimeInterval(-days * 24 * 60 * 60))
        guard let enumerator = FileManager.default.enumerator(
            at: project,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return true }
        var depthGuard = 0
        for case let url as URL in enumerator {
            depthGuard += 1
            if depthGuard > 400 { break }
            let name = url.lastPathComponent
            if ["node_modules", ".venv", "venv", ".git", "build", "dist", "target", ".next", "__pycache__"].contains(name) {
                enumerator.skipDescendants()
                continue
            }
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
            if values?.isRegularFile == true, let date = values?.contentModificationDate, date > cutoff {
                return false
            }
        }
        return true
    }

    private static func reinstallMarker(forArtifact name: String, project: URL) -> String? {
        let markers: [String]
        switch name {
        case "node_modules", ".next": markers = ["package.json"]
        case ".venv", "venv": markers = ["requirements.txt", "pyproject.toml", "setup.py"]
        case "target": markers = ["Cargo.toml", "pom.xml"]
        default: return nil
        }
        return markers.first { FileManager.default.fileExists(atPath: project.appendingPathComponent($0).path) }
    }

    private static func currentRunningBundleIDs() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }

    private static func appIsRunning(for path: String, running: Set<String>) -> Bool {
        if path.contains("/Cursor/") || path.contains("/Caches/Cursor") {
            return running.contains { $0.contains("cursor") || $0.contains("todesktop") }
        }
        if path.contains("/Chrome") || path.contains("Google/Chrome") {
            return running.contains("com.google.Chrome")
        }
        if path.contains("Microsoft Edge") {
            return running.contains("com.microsoft.edgemac")
        }
        if path.contains("/Code/") {
            return running.contains("com.microsoft.VSCode")
        }
        return false
    }

    private static func eraseSimulators() throws {
        let shutdown = Process()
        shutdown.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        shutdown.arguments = ["simctl", "shutdown", "all"]
        try shutdown.run()
        shutdown.waitUntilExit()
        let erase = Process()
        erase.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        erase.arguments = ["simctl", "erase", "all"]
        try erase.run()
        erase.waitUntilExit()
        if erase.terminationStatus != 0 {
            throw AppControlError.protectedPath
        }
    }

    private static func localSnapshotCount() -> Int {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tmutil")
        process.arguments = ["listlocalsnapshots", "/"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return 0
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let text = String(data: data, encoding: .utf8) ?? ""
        return text.split(separator: "\n").filter { $0.contains("com.apple") }.count
    }

    private static func commandExists(_ name: String) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        process.arguments = [name]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }
}
