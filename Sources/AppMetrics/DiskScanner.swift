import Foundation

public enum ScanKind: String, Sendable {
    case file, folder, cache
}

public enum ScanTaskID: String, Sendable, CaseIterable {
    case files, folders, caches
}

public struct ScanItem: Identifiable, Sendable, Equatable {
    public var id: String { path }
    public var name: String
    public var path: String
    public var bytes: UInt64
    public var kind: ScanKind

    public init(name: String, path: String, bytes: UInt64, kind: ScanKind) {
        self.name = name
        self.path = path
        self.bytes = bytes
        self.kind = kind
    }
}

public struct ScanReport: Sendable, Equatable {
    public var largeFiles: [ScanItem]
    public var largeFolders: [ScanItem]
    public var caches: [ScanItem]
    public var cleanPlan: CleanPlan
    public var scannedAt: Date

    public init(
        largeFiles: [ScanItem],
        largeFolders: [ScanItem],
        caches: [ScanItem],
        cleanPlan: CleanPlan = .empty,
        scannedAt: Date = Date()
    ) {
        self.largeFiles = largeFiles
        self.largeFolders = largeFolders
        self.caches = caches
        self.cleanPlan = cleanPlan
        self.scannedAt = scannedAt
    }

    public var reclaimableCacheBytes: UInt64 {
        caches.reduce(0) { $0 + $1.bytes }
    }
}

public struct ScanTaskProgress: Identifiable, Sendable, Equatable {
    public var id: String { task.rawValue }
    public var task: ScanTaskID
    public var fraction: Double
    public var currentPath: String
    public var finished: Bool

    public init(task: ScanTaskID, fraction: Double, currentPath: String, finished: Bool) {
        self.task = task
        self.fraction = fraction
        self.currentPath = currentPath
        self.finished = finished
    }
}

public struct ScanProgress: Sendable, Equatable {
    public var fraction: Double
    public var currentPath: String
    public var tasks: [ScanTaskProgress]
    public var partial: ScanReport

    public init(fraction: Double, currentPath: String, tasks: [ScanTaskProgress], partial: ScanReport) {
        self.fraction = fraction
        self.currentPath = currentPath
        self.tasks = tasks
        self.partial = partial
    }
}

public enum DiskScanner {
    public static let largeFileBytes: UInt64 = 50 * 1024 * 1024
    public static let largeFolderBytes: UInt64 = 200 * 1024 * 1024

    public static func scan(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        roots: [URL]? = nil,
        extraCacheRoots: [URL]? = nil,
        largeFileBytes: UInt64 = DiskScanner.largeFileBytes,
        largeFolderBytes: UInt64 = DiskScanner.largeFolderBytes,
        progress: (@Sendable (ScanProgress) -> Void)? = nil,
        isCancelled: (@Sendable () -> Bool)? = nil
    ) -> ScanReport {
        let scanRoots = (roots ?? [home]).filter { FileManager.default.fileExists(atPath: $0.path) }
        let cacheRoots = extraCacheRoots ?? (roots == nil ? defaultCacheRoots(home: home) : [])
        let startPath = scanRoots.first?.path ?? home.path
        var files: [ScanItem] = []
        var folders: [ScanItem] = []
        var caches: [ScanItem] = []
        var seenFiles = Set<String>()
        var seenFolders = Set<String>()
        var taskState: [ScanTaskID: ScanTaskProgress] = [
            .files: ScanTaskProgress(task: .files, fraction: 0, currentPath: startPath, finished: false),
            .folders: ScanTaskProgress(task: .folders, fraction: 0, currentPath: "", finished: false),
            .caches: ScanTaskProgress(task: .caches, fraction: 0, currentPath: "", finished: false),
        ]

        func emit(
            path: String,
            files: [ScanItem],
            folders: [ScanItem],
            caches: [ScanItem],
            taskState: [ScanTaskID: ScanTaskProgress]
        ) {
            let tasks = ScanTaskID.allCases.map { taskState[$0]! }
            let fraction = tasks.map(\.fraction).reduce(0, +) / Double(max(tasks.count, 1))
            progress?(
                ScanProgress(
                    fraction: fraction,
                    currentPath: path,
                    tasks: tasks,
                    partial: ScanReport(
                        largeFiles: files.sorted { $0.bytes > $1.bytes },
                        largeFolders: folders.sorted { $0.bytes > $1.bytes },
                        caches: caches.sorted { $0.bytes > $1.bytes },
                        cleanPlan: cleanPlan
                    )
                )
            )
        }

        var cleanPlan = DiskCleaner.analyze(home: home, isCancelled: isCancelled)
        emit(path: startPath, files: files, folders: folders, caches: caches, taskState: taskState)
        progress?(
            ScanProgress(
                fraction: 0.05,
                currentPath: startPath,
                tasks: ScanTaskID.allCases.map { taskState[$0]! },
                partial: ScanReport(largeFiles: [], largeFolders: [], caches: [], cleanPlan: cleanPlan)
            )
        )
        if scanRoots.isEmpty {
            taskState[.files] = ScanTaskProgress(task: .files, fraction: 1, currentPath: "", finished: true)
        } else {
            let rootCount = Double(scanRoots.count)
            for (index, root) in scanRoots.enumerated() {
                if isCancelled?() == true { break }
                walkFiles(
                    root,
                    largeFileBytes: largeFileBytes,
                    files: &files,
                    seen: &seenFiles,
                    isCancelled: isCancelled,
                    onProgress: { path, fraction, fileSnapshot in
                        let overall = (Double(index) + fraction) / rootCount
                        taskState[.files] = ScanTaskProgress(task: .files, fraction: overall, currentPath: path, finished: overall >= 1)
                        emit(path: path, files: fileSnapshot, folders: folders, caches: caches, taskState: taskState)
                    }
                )
            }
            taskState[.files] = ScanTaskProgress(task: .files, fraction: 1, currentPath: startPath, finished: true)
        }
        emit(path: startPath, files: files, folders: folders, caches: caches, taskState: taskState)

        collectLargeFolders(
            roots: scanRoots,
            home: home,
            largeFolderBytes: largeFolderBytes,
            folders: &folders,
            seen: &seenFolders,
            isCancelled: isCancelled,
            onProgress: { path, fraction, folderSnapshot in
                taskState[.folders] = ScanTaskProgress(task: .folders, fraction: fraction, currentPath: path, finished: fraction >= 1)
                emit(path: path, files: files, folders: folderSnapshot, caches: caches, taskState: taskState)
            }
        )
        taskState[.folders] = ScanTaskProgress(task: .folders, fraction: 1, currentPath: "", finished: true)

        caches = scanCaches(
            home: home,
            extraCacheRoots: cacheRoots,
            isCancelled: isCancelled,
            onProgress: { path, fraction, items in
                caches = items
                taskState[.caches] = ScanTaskProgress(task: .caches, fraction: fraction, currentPath: path, finished: fraction >= 1)
                emit(path: path, files: files, folders: folders, caches: caches, taskState: taskState)
            }
        )
        taskState[.caches] = ScanTaskProgress(task: .caches, fraction: 1, currentPath: "", finished: true)

        cleanPlan = DiskCleaner.analyze(home: home, isCancelled: isCancelled)
        let report = ScanReport(
            largeFiles: Array(files.sorted { $0.bytes > $1.bytes }.prefix(80)),
            largeFolders: Array(folders.sorted { $0.bytes > $1.bytes }.prefix(50)),
            caches: caches.sorted { $0.bytes > $1.bytes },
            cleanPlan: cleanPlan
        )
        emit(path: "", files: report.largeFiles, folders: report.largeFolders, caches: report.caches, taskState: taskState)
        return report
    }

    public static func folderSize(_ url: URL, isCancelled: (@Sendable () -> Bool)? = nil) -> UInt64 {
        if isProtectedMedia(url) { return 0 }
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey],
            options: [.skipsPackageDescendants]
        ) else { return 0 }

        var total: UInt64 = 0
        for case let fileURL as URL in enumerator {
            if isCancelled?() == true { break }
            if isProtectedMedia(fileURL) {
                enumerator.skipDescendants()
                continue
            }
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey]) else {
                continue
            }
            if values.isSymbolicLink == true { continue }
            if values.isRegularFile == true {
                total += UInt64(values.fileSize ?? 0)
            }
        }
        return total
    }

    public static func isProtectedMedia(_ url: URL) -> Bool {
        let path = url.path
        let name = url.lastPathComponent.lowercased()
        return name.hasSuffix(".photoslibrary")
            || name.hasSuffix(".musiclibrary")
            || name.hasSuffix(".tvlibrary")
            || path.contains("/Library/Photos")
            || path.contains(".photoslibrary/")
    }

    private static func walkFiles(
        _ root: URL,
        largeFileBytes: UInt64,
        files: inout [ScanItem],
        seen: inout Set<String>,
        isCancelled: (@Sendable () -> Bool)?,
        onProgress: @escaping (String, Double, [ScanItem]) -> Void
    ) {
        guard FileManager.default.fileExists(atPath: root.path) else {
            onProgress(root.path, 1, files)
            return
        }

        var children = (try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        children = children.filter { !isProtectedMedia($0) }
        if children.isEmpty {
            onProgress(root.path, 1, files)
            return
        }

        for (index, child) in children.enumerated() {
            if isCancelled?() == true { return }
            let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey])
            if values?.isSymbolicLink == true { continue }
            if values?.isRegularFile == true {
                considerFile(child, largeFileBytes: largeFileBytes, files: &files, seen: &seen)
            } else if values?.isDirectory == true {
                let base = Double(index) / Double(children.count)
                let span = 1 / Double(children.count)
                walkDirectory(
                    child,
                    largeFileBytes: largeFileBytes,
                    files: &files,
                    seen: &seen,
                    isCancelled: isCancelled,
                    progressBase: base,
                    progressSpan: span,
                    onProgress: onProgress
                )
            }
            onProgress(child.path, Double(index + 1) / Double(children.count), files)
        }
    }

    private static func walkDirectory(
        _ root: URL,
        largeFileBytes: UInt64,
        files: inout [ScanItem],
        seen: inout Set<String>,
        isCancelled: (@Sendable () -> Bool)?,
        progressBase: Double = 0,
        progressSpan: Double = 0,
        onProgress: ((String, Double, [ScanItem]) -> Void)? = nil
    ) {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey, .isDirectoryKey],
            options: [.skipsPackageDescendants]
        ) else { return }

        var visited = 0
        for case let url as URL in enumerator {
            if isCancelled?() == true { return }
            if isProtectedMedia(url) {
                enumerator.skipDescendants()
                continue
            }
            considerFile(url, largeFileBytes: largeFileBytes, files: &files, seen: &seen)
            visited += 1
            if visited % 250 == 0 {
                onProgress?(url.path, min(progressBase + progressSpan * 0.85, 0.99), files)
            }
        }
    }

    private static func considerFile(
        _ url: URL,
        largeFileBytes: UInt64,
        files: inout [ScanItem],
        seen: inout Set<String>
    ) {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey]) else {
            return
        }
        if values.isSymbolicLink == true { return }
        guard values.isRegularFile == true else { return }
        let bytes = UInt64(values.fileSize ?? 0)
        guard bytes >= largeFileBytes else { return }
        let path = url.resolvingSymlinksInPath().path
        if seen.insert(path).inserted {
            files.append(ScanItem(name: url.lastPathComponent, path: path, bytes: bytes, kind: .file))
        }
    }

    private static func collectLargeFolders(
        roots: [URL],
        home: URL,
        largeFolderBytes: UInt64,
        folders: inout [ScanItem],
        seen: inout Set<String>,
        isCancelled: (@Sendable () -> Bool)?,
        onProgress: (String, Double, [ScanItem]) -> Void
    ) {
        var candidates: [URL] = []
        let homePath = home.resolvingSymlinksInPath().path

        for root in roots {
            let rootPath = root.resolvingSymlinksInPath().path
            if rootPath != homePath {
                candidates.append(root)
            }
            guard let children = try? FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else { continue }
            for child in children {
                if isProtectedMedia(child) { continue }
                let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                if values?.isSymbolicLink == true { continue }
                if values?.isDirectory == true {
                    candidates.append(child)
                }
            }
        }

        let allowedPrefixes = roots.map { $0.resolvingSymlinksInPath().path }
        candidates.append(contentsOf: knownHeavyFolders(home: home).filter { heavy in
            let path = heavy.resolvingSymlinksInPath().path
            return allowedPrefixes.contains { path == $0 || path.hasPrefix($0 + "/") }
        })
        var unique: [URL] = []
        var seenCandidates = Set<String>()
        for candidate in candidates {
            let path = candidate.resolvingSymlinksInPath().path
            if seenCandidates.insert(path).inserted {
                unique.append(candidate)
            }
        }
        candidates = unique
        let total = max(candidates.count, 1)

        for (index, folder) in candidates.enumerated() {
            if isCancelled?() == true { return }
            let path = folder.resolvingSymlinksInPath().path
            onProgress(path, Double(index) / Double(total), folders)
            guard FileManager.default.fileExists(atPath: path) else { continue }
            if seen.contains(path) || isProtectedMedia(folder) { continue }
            let size = folderSize(folder, isCancelled: isCancelled)
            if size >= largeFolderBytes, seen.insert(path).inserted {
                folders.append(ScanItem(name: folder.lastPathComponent, path: path, bytes: size, kind: .folder))
            }
            onProgress(path, Double(index + 1) / Double(total), folders)
        }
    }

    private static func knownHeavyFolders(home: URL) -> [URL] {
        [
            home.appendingPathComponent("Library/Developer/Xcode/DerivedData"),
            home.appendingPathComponent("Library/Developer/Xcode/Archives"),
            home.appendingPathComponent("Library/Developer/CoreSimulator"),
            home.appendingPathComponent("Library/Application Support/MobileSync/Backup"),
            home.appendingPathComponent("Library/Containers"),
            home.appendingPathComponent(".npm"),
            home.appendingPathComponent(".cache"),
            home.appendingPathComponent("Library/Caches/Homebrew"),
            home.appendingPathComponent("Library/Caches/pip"),
            home.appendingPathComponent("Library/Caches/CocoaPods"),
        ]
    }

    private static func scanCaches(
        home: URL,
        extraCacheRoots: [URL]?,
        isCancelled: (@Sendable () -> Bool)?,
        onProgress: (String, Double, [ScanItem]) -> Void
    ) -> [ScanItem] {
        let roots = extraCacheRoots ?? defaultCacheRoots(home: home)
        var work: [URL] = []
        for root in roots {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory) else { continue }
            if isDirectory.boolValue, root.lastPathComponent != "Caches", root.lastPathComponent != "Logs" {
                work.append(root)
                continue
            }
            let children = (try? FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )) ?? []
            work.append(contentsOf: children)
        }

        var items: [ScanItem] = []
        var seen = Set<String>()
        let total = max(work.count, 1)
        if work.isEmpty {
            onProgress("", 1, items)
            return items
        }

        for (index, child) in work.enumerated() {
            if isCancelled?() == true { return items }
            onProgress(child.path, Double(index) / Double(total), items)
            let size = folderSize(child, isCancelled: isCancelled)
            let path = child.resolvingSymlinksInPath().path
            if size > 0, seen.insert(path).inserted {
                items.append(ScanItem(name: child.lastPathComponent, path: path, bytes: size, kind: .cache))
            }
            onProgress(child.path, Double(index + 1) / Double(total), items)
        }
        return items
    }

    private static func defaultCacheRoots(home: URL) -> [URL] {
        [
            home.appendingPathComponent("Library/Caches"),
            home.appendingPathComponent("Library/Logs"),
            URL(fileURLWithPath: "/Library/Caches"),
            home.appendingPathComponent("Library/Developer/Xcode/DerivedData"),
            home.appendingPathComponent(".npm"),
            home.appendingPathComponent("Library/Caches/Homebrew"),
            home.appendingPathComponent("Library/Caches/pip"),
        ]
    }
}
