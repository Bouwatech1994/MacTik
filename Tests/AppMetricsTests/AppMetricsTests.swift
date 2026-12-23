import XCTest
@testable import AppMetrics

private final class ProgressBox: @unchecked Sendable {
    var snapshots: [ScanProgress] = []
    func append(_ snapshot: ScanProgress) { snapshots.append(snapshot) }
}

final class AppMetricsTests: XCTestCase {
    func testParseCreatorPID() {
        XCTAssertEqual(GPUMetrics.parseCreatorPID("pid 1130, Google Chrome He"), 1130)
        XCTAssertEqual(GPUMetrics.parseCreatorPID("pid 403, WindowServer"), 403)
        XCTAssertNil(GPUMetrics.parseCreatorPID("WindowServer"))
        XCTAssertNil(GPUMetrics.parseCreatorPID("pid , nope"))
    }

    func testCPUPercentFromNanosecondDelta() {
        // 0.5s of CPU over 1.0s wall = 50%
        let percent = SamplerMath.cpuPercent(cpuDeltaNs: 500_000_000, wallDeltaNs: 1_000_000_000)
        XCTAssertEqual(percent, 50, accuracy: 0.001)
    }

    func testCPUPercentCanExceedOneCore() {
        let percent = SamplerMath.cpuPercent(cpuDeltaNs: 2_500_000_000, wallDeltaNs: 1_000_000_000)
        XCTAssertEqual(percent, 250, accuracy: 0.001)
    }

    func testCPUPercentZeroWallIsZero() {
        XCTAssertEqual(SamplerMath.cpuPercent(cpuDeltaNs: 10, wallDeltaNs: 0), 0)
    }

    func testGPUPercentFromAccumulatedTime() {
        // 250ms GPU over 1s wall = 25%
        let percent = SamplerMath.gpuPercent(gpuDeltaNs: 250_000_000, wallDeltaNs: 1_000_000_000)
        XCTAssertEqual(percent, 25, accuracy: 0.001)
    }

    func testDiskRateBytesPerSecond() {
        let rate = SamplerMath.perSecond(delta: 2_097_152, wallDeltaNs: 1_000_000_000)
        XCTAssertEqual(rate, 2_097_152, accuracy: 0.1)
    }

    func testBundleURLWalksHelpersToParentApp() {
        let chrome = AppIdentity.bundleURL(
            forExecutable: "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Versions/159.0.8154.113/Helpers/Google Chrome Helper (Aperitif).app/Contents/MacOS/Google Chrome Helper (Aperitif)"
        )
        XCTAssertEqual(chrome?.path, "/Applications/Google Chrome.app")

        let cursor = AppIdentity.bundleURL(
            forExecutable: "/Applications/Cursor.app/Contents/Frameworks/Cursor Helper (Renderer).app/Contents/MacOS/Cursor Helper (Renderer)"
        )
        XCTAssertEqual(cursor?.path, "/Applications/Cursor.app")
    }

    func testBundleURLNilForPlainBinary() {
        XCTAssertNil(AppIdentity.bundleURL(forExecutable: "/usr/sbin/cfprefsd"))
    }

    func testGroupHelpersUnderParentApp() {
        let processes = [
            ProcessSample(pid: 1124, name: "Google Chrome", executablePath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", cpuNs: 0, ramBytes: 100, diskReadBytes: 10, diskWriteBytes: 5, gpuNs: 0),
            ProcessSample(pid: 1130, name: "Google Chrome Helper", executablePath: "/Applications/Google Chrome.app/Contents/Frameworks/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper", cpuNs: 0, ramBytes: 50, diskReadBytes: 2, diskWriteBytes: 1, gpuNs: 9),
            ProcessSample(pid: 1, name: "launchd", executablePath: "/sbin/launchd", cpuNs: 0, ramBytes: 10, diskReadBytes: 0, diskWriteBytes: 0, gpuNs: 0),
        ]

        let apps = AppIdentity.group(processes)
        XCTAssertEqual(apps.count, 1)
        XCTAssertEqual(apps[0].name, "Google Chrome")
        XCTAssertEqual(apps[0].bundlePath, "/Applications/Google Chrome.app")
        XCTAssertEqual(apps[0].pids.sorted(), [1124, 1130])
        XCTAssertEqual(apps[0].ramBytes, 150)
        XCTAssertEqual(apps[0].gpuNs, 9)
        XCTAssertEqual(apps[0].diskReadBytes, 12)
    }

    func testListedAppsKeepChromeAndCursor() {
        XCTAssertTrue(AppIdentity.isListedApp("/Applications/Google Chrome.app"))
        XCTAssertTrue(AppIdentity.isListedApp("/Applications/Cursor.app"))
        XCTAssertFalse(AppIdentity.isListedApp("/System/Library/PrivateFrameworks/IMCore.framework/imagent.app"))
    }

    func testCanStopUserAppsButNotFinder() {
        XCTAssertTrue(AppControl.canStop(bundlePath: "/Applications/Google Chrome.app"))
        XCTAssertTrue(AppControl.canStop(bundlePath: "/Applications/Cursor.app"))
        XCTAssertFalse(AppControl.canStop(bundlePath: "/System/Library/CoreServices/Finder.app"))
        XCTAssertFalse(AppControl.canStop(bundlePath: "/System/Library/CoreServices/Dock.app"))
    }

    func testCanUninstallOnlyUserApplicationFolders() {
        XCTAssertTrue(AppControl.canUninstall(bundlePath: "/Applications/Google Chrome.app"))
        XCTAssertFalse(AppControl.canUninstall(bundlePath: "/System/Applications/Photos.app"))
        XCTAssertFalse(AppControl.canUninstall(bundlePath: "/System/Library/CoreServices/Finder.app"))
    }

    func testInstalledAppsIncludesChromeIfPresent() {
        let apps = AppControl.installedApps(runningPaths: ["/Applications/Google Chrome.app"], diskSize: { _ in 42 })
        if FileManager.default.fileExists(atPath: "/Applications/Google Chrome.app") {
            XCTAssertTrue(apps.contains { $0.bundlePath == "/Applications/Google Chrome.app" && $0.isRunning && $0.diskBytes == 42 })
        }
        XCTAssertFalse(apps.contains { $0.bundlePath.contains("Finder.app") })
    }

    func testPathGuardAllowsHomeAndApplicationsButNotSystem() {
        let homeFile = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads/demo.bin").path
        XCTAssertTrue(PathGuard.canTrash(homeFile))
        XCTAssertTrue(PathGuard.canTrash("/Applications/Google Chrome.app"))
        XCTAssertFalse(PathGuard.canTrash("/"))
        XCTAssertFalse(PathGuard.canTrash("/System/Library/CoreServices/Finder.app"))
        XCTAssertFalse(PathGuard.canTrash(FileManager.default.homeDirectoryForCurrentUser.path))
    }

    func testDiskScannerFindsNestedLargeFileAndFolder() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("macscope-scan-\(UUID().uuidString)")
        let nested = root.appendingPathComponent("Projects/Archive")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let payload = Data(repeating: 7, count: 4_096)
        try payload.write(to: nested.appendingPathComponent("clip.bin"))
        try Data(repeating: 1, count: 128).write(to: nested.appendingPathComponent("tiny.txt"))

        let report = DiskScanner.scan(
            home: root,
            extraCacheRoots: [],
            largeFileBytes: 1_024,
            largeFolderBytes: 2_048
        )

        XCTAssertTrue(report.largeFiles.contains { $0.name == "clip.bin" && $0.bytes == 4_096 })
        XCTAssertFalse(report.largeFiles.contains { $0.name == "tiny.txt" })
        let projects = root.appendingPathComponent("Projects").resolvingSymlinksInPath().path
        let archive = nested.resolvingSymlinksInPath().path
        XCTAssertTrue(report.largeFolders.contains { $0.path == archive || $0.path == projects })
    }

    func testDiskScannerReportsTaskProgressAndSkipsPhotosLibrary() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("mactik-scan-\(UUID().uuidString)")
        let photos = root.appendingPathComponent("Pictures/Photos Library.photoslibrary")
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data(repeating: 3, count: 4_096).write(to: photos.appendingPathComponent("hidden.bin"))
        try Data(repeating: 9, count: 4_096).write(to: root.appendingPathComponent("visible.bin"))

        let box = ProgressBox()
        let report = DiskScanner.scan(
            home: root,
            extraCacheRoots: [],
            largeFileBytes: 1_024,
            largeFolderBytes: 2_048,
            progress: { snapshot in
                box.append(snapshot)
            }
        )

        XCTAssertTrue(report.largeFiles.contains { $0.name == "visible.bin" })
        XCTAssertFalse(report.largeFiles.contains { $0.path.contains("photoslibrary") })
        XCTAssertFalse(box.snapshots.isEmpty)
        XCTAssertEqual(Set(box.snapshots.flatMap(\.tasks).map(\.id)), Set(["files", "folders", "caches"]))
        XCTAssertEqual(box.snapshots.last?.fraction ?? 0, 1, accuracy: 0.001)
        XCTAssertTrue(box.snapshots.contains { $0.partial.largeFiles.contains { $0.name == "visible.bin" } })
    }

    func testDiskScannerWalksOnlySelectedRoots() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("mactik-roots-\(UUID().uuidString)")
        let documents = home.appendingPathComponent("Documents")
        let downloads = home.appendingPathComponent("Downloads")
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }

        try Data(repeating: 4, count: 4_096).write(to: documents.appendingPathComponent("keep.bin"))
        try Data(repeating: 5, count: 4_096).write(to: downloads.appendingPathComponent("skip.bin"))

        let report = DiskScanner.scan(
            home: home,
            roots: [documents],
            extraCacheRoots: [],
            largeFileBytes: 1_024,
            largeFolderBytes: 2_048
        )

        XCTAssertTrue(report.largeFiles.contains { $0.name == "keep.bin" })
        XCTAssertFalse(report.largeFiles.contains { $0.name == "skip.bin" })
        XCTAssertTrue(report.caches.isEmpty)
    }

    func testAccessCatalogDefaultFoldersStayInsideChosenRoots() {
        let home = URL(fileURLWithPath: "/Users/demo")
        let roots = AccessCatalog.fileScanRoots(from: AccessFolder.defaultSelection, home: home)
        XCTAssertEqual(
            Set(roots.map(\.path)),
            Set([
                home.appendingPathComponent("Desktop").path,
                home.appendingPathComponent("Documents").path,
                home.appendingPathComponent("Downloads").path,
            ])
        )
        XCTAssertFalse(roots.contains { $0.path.contains("Pictures") })
        XCTAssertEqual(
            AccessCatalog.cacheScanRoots(from: AccessFolder.defaultSelection, home: home).first?.path,
            home.appendingPathComponent("Library/Caches").path
        )
        XCTAssertTrue(AccessCatalog.cacheScanRoots(from: [.documents], home: home).isEmpty)
    }

    func testDeviceSearchFindsNamedFileUnderRoot() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("macscope-search-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let file = root.appendingPathComponent("Quarterly-Report-MacScope.txt")
        try "hello".write(to: file, atomically: true, encoding: .utf8)

        let hits = DeviceSearch.searchFiles(query: "quarterly-report", roots: [root], limit: 10)
        XCTAssertEqual(hits.map(\.name), ["Quarterly-Report-MacScope.txt"])
        XCTAssertTrue(DeviceSearch.searchFiles(query: "x", roots: [root]).isEmpty)
    }

    func testDeviceSearchSkipsSystemPaths() {
        XCTAssertTrue(DeviceSearch.isBlocked("/System/Library/CoreServices/Finder.app"))
        XCTAssertTrue(DeviceSearch.isBlocked("/usr/bin/swift"))
        XCTAssertFalse(DeviceSearch.isBlocked("/Applications/Google Chrome.app"))
        XCTAssertFalse(DeviceSearch.isBlocked(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/note.txt").path))
    }

    func testCleanGuardRefusesHomeSystemAndDotDot() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        XCTAssertNotNil(CleanGuard.refusal(for: home.path, home: home))
        XCTAssertNotNil(CleanGuard.refusal(for: home.appendingPathComponent("Documents").path, home: home))
        XCTAssertNotNil(CleanGuard.refusal(for: "/System/Library", home: home))
        XCTAssertNotNil(CleanGuard.refusal(for: home.appendingPathComponent("Library/Caches/../../.ssh").path, home: home))
        XCTAssertNil(CleanGuard.refusal(for: home.appendingPathComponent("Library/Caches/Homebrew").path, home: home))
    }

    func testCleanerAnalyzeAndSimulateDoNotDelete() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("mactik-clean-\(UUID().uuidString)")
        let cache = home.appendingPathComponent("Library/Caches/Homebrew")
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let payload = cache.appendingPathComponent("bottle.bin")
        try Data(repeating: 3, count: 2_048).write(to: payload)

        let plan = DiskCleaner.analyze(home: home, projectRoots: [], runningBundleIDs: [])
        XCTAssertTrue(plan.candidates.contains { $0.path.contains("Homebrew") && $0.bytes >= 2_048 && $0.tier == .safe })

        let simulated = DiskCleaner.run(plan, tier: .safe, mode: .simulate, confirmed: false, home: home, runningBundleIDs: [])
        XCTAssertTrue(simulated.simulated)
        XCTAssertTrue(simulated.cleaned.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: payload.path))

        let unconfirmed = DiskCleaner.run(plan, tier: .safe, mode: .apply, confirmed: false, home: home, runningBundleIDs: [])
        XCTAssertTrue(unconfirmed.simulated)
        XCTAssertTrue(FileManager.default.fileExists(atPath: payload.path))
    }

    func testCleanerSkipsActiveProjectsAndMissingMarkers() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("mactik-dev-\(UUID().uuidString)")
        let stale = home.appendingPathComponent("Documents/old-app")
        let active = home.appendingPathComponent("Documents/new-app")
        let unmarked = home.appendingPathComponent("Documents/loose")
        try FileManager.default.createDirectory(at: stale.appendingPathComponent("node_modules"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: active.appendingPathComponent("node_modules"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: unmarked.appendingPathComponent("node_modules"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }

        try "{}".write(to: stale.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)
        try "{}".write(to: active.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)
        try Data(repeating: 1, count: 1_024).write(to: stale.appendingPathComponent("node_modules/pkg.bin"))
        try Data(repeating: 1, count: 1_024).write(to: active.appendingPathComponent("node_modules/pkg.bin"))
        try Data(repeating: 1, count: 1_024).write(to: unmarked.appendingPathComponent("node_modules/pkg.bin"))
        try "now".write(to: active.appendingPathComponent("index.js"), atomically: true, encoding: .utf8)

        let old = Date().addingTimeInterval(-40 * 24 * 60 * 60)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: stale.appendingPathComponent("package.json").path)

        let plan = DiskCleaner.analyze(
            home: home,
            projectRoots: [home.appendingPathComponent("Documents")],
            staleDays: 30,
            runningBundleIDs: []
        )
        XCTAssertTrue(plan.candidates.contains { $0.path.contains("old-app/node_modules") })
        XCTAssertFalse(plan.candidates.contains { $0.path.contains("new-app/node_modules") })
        XCTAssertFalse(plan.candidates.contains { $0.path.contains("loose/node_modules") })
    }

    func testCleanerBlocksAppCachesWhileAppIsRunning() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("mactik-apps-\(UUID().uuidString)")
        let cache = home.appendingPathComponent("Library/Application Support/Cursor/Cache")
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        try Data(repeating: 8, count: 1_024).write(to: cache.appendingPathComponent("data.bin"))

        let plan = DiskCleaner.analyze(home: home, projectRoots: [], runningBundleIDs: ["com.todesktop.230313mzl4w4u92"])
        let item = plan.candidates.first { $0.path.contains("Cursor/Cache") }
        XCTAssertNotNil(item?.blockedReason)
        XCTAssertEqual(plan.reclaimableBytes(for: .apps), 0)
    }

    func testFormatters() {
        XCTAssertEqual(Formatters.percent(12.34), "12.3%")
        XCTAssertEqual(Formatters.percent(nil), "—")
        XCTAssertEqual(Formatters.bytes(512), "512 B")
        XCTAssertEqual(Formatters.bytes(1_572_864), "1.5 MB")
        XCTAssertEqual(Formatters.bytesPerSecond(2_097_152), "2.0 MB/s")
    }
}
