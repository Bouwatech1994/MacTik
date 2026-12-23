import AppKit
import AppMetrics
import SwiftUI

enum SortColumn: String, CaseIterable {
    case name, cpu, gpu, ram, disk
}

enum DashboardTab: String, CaseIterable, Identifiable {
    case usage, applications, scanner, search, settings
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .usage: return "gauge.with.dots.needle.67percent"
        case .applications: return "square.grid.2x2"
        case .scanner: return "internaldrive"
        case .search: return "magnifyingglass"
        case .settings: return "gearshape"
        }
    }

    func title(_ language: AppLanguage) -> String {
        switch self {
        case .usage: return L10n.t(.usage, language)
        case .applications: return L10n.t(.applications, language)
        case .scanner: return L10n.t(.scanner, language)
        case .search: return L10n.t(.search, language)
        case .settings: return L10n.t(.settings, language)
        }
    }
}

@MainActor
final class DashboardModel: ObservableObject {
    @Published var snapshot: DashboardSnapshot?
    @Published var installed: [InstalledApp] = []
    @Published var query = ""
    @Published var installedQuery = ""
    @Published var sort: SortColumn = .cpu
    @Published var sortAscending = false
    @Published var tab: DashboardTab = .usage
    @Published var pendingStop: AppUsage?
    @Published var pendingUninstall: InstalledApp?
    @Published var selectedUsage: AppUsage?
    @Published var selectedInstalled: InstalledApp?
    @Published var usageListHovered = false
    private var frozenUsageOrder: [String] = []
    @Published var pendingTrashPath: String?
    @Published var actionError: String?
    @Published var language: AppLanguage
    @Published var scanReport: ScanReport?
    @Published var isScanning = false
    @Published var scanProgress = ""
    @Published var scanState: ScanProgress?
    @Published var pendingCleanTier: CleanTier?
    @Published var lastCleanResult: CleanResult?
    @Published var verifyReport: VerifyReport?
    @Published var previewTier: CleanTier?
    @Published var searchQuery = ""
    @Published var searchHits: [SearchHit] = []
    @Published var isSearching = false
    @Published var isFullScreen = false
    @Published var launchAtLogin = false
    @Published var confirmEmptyTrash = false
    @Published var accessConfigured = AccessStore.isConfigured
    @Published var editingAccess = false

    private let sampler = DashboardSampler()
    private var timer: Timer?
    private let scanCancelled = ScanFlag()
    private var lastScanUIUpdate = Date.distantPast

    init() {
        if let stored = UserDefaults.standard.string(forKey: "mactik.language"),
           let language = AppLanguage(rawValue: stored) {
            self.language = language
        } else {
            self.language = .english
        }
    }

    func t(_ key: L10n.Key) -> String { L10n.t(key, language) }

    func setLanguage(_ language: AppLanguage) {
        self.language = language
        UserDefaults.standard.set(language.rawValue, forKey: "mactik.language")
    }

    var visibleApps: [AppUsage] {
        let filtered = filter(snapshot?.apps ?? [], query: query)
        if usageOrderLocked {
            return stableUsageOrder(filtered)
        }
        return filtered.sorted(by: compare)
    }

    var liveSelectedUsage: AppUsage? {
        guard let selectedUsage else { return nil }
        return snapshot?.apps.first(where: { $0.id == selectedUsage.id }) ?? selectedUsage
    }

    var liveSelectedInstalled: InstalledApp? {
        guard let selectedInstalled else { return nil }
        return installed.first(where: { $0.id == selectedInstalled.id }) ?? selectedInstalled
    }

    private var usageOrderLocked: Bool {
        usageListHovered || selectedUsage != nil || pendingStop != nil
    }

    var visibleInstalled: [InstalledApp] {
        let apps = installed
        let trimmed = installedQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = trimmed.isEmpty ? apps : apps.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }
        return filtered
    }

    func start() {
        guard timer == nil else { return }
        launchAtLogin = LaunchAtLogin.isEnabled
        observeFullScreen()
        refresh()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 800_000_000)
            refresh()
        }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
    }

    func toggleSort(_ column: SortColumn) {
        if sort == column {
            sortAscending.toggle()
        } else {
            sort = column
            sortAscending = column == .name
        }
        frozenUsageOrder = []
        usageListHovered = false
    }

    func setUsageListHovered(_ hovering: Bool) {
        usageListHovered = hovering
        if hovering, frozenUsageOrder.isEmpty {
            frozenUsageOrder = visibleApps.map(\.id)
        }
        if !hovering, selectedUsage == nil, pendingStop == nil {
            frozenUsageOrder = []
        }
    }

    func confirmStop() {
        guard let app = pendingStop else { return }
        pendingStop = nil
        Task.detached {
            _ = AppControl.stop(pids: app.pids, bundlePath: app.bundlePath)
            await MainActor.run { self.refresh() }
        }
    }

    func confirmUninstall() {
        guard let app = pendingUninstall else { return }
        pendingUninstall = nil
        let pids = snapshot?.apps.first(where: { $0.bundlePath == app.bundlePath })?.pids ?? []
        Task.detached {
            do {
                try AppControl.uninstall(bundlePath: app.bundlePath, pids: pids, includeLeftovers: true)
                await MainActor.run { self.refresh() }
            } catch {
                await MainActor.run { self.actionError = error.localizedDescription }
            }
        }
    }

    func confirmTrash() {
        guard let path = pendingTrashPath else { return }
        pendingTrashPath = nil
        Task.detached {
            do {
                try PathGuard.trash(path)
                await MainActor.run { self.refreshScanIfNeeded() }
            } catch {
                await MainActor.run { self.actionError = error.localizedDescription }
            }
        }
    }

    func completeAccessSetup(_ folders: [AccessFolder]) {
        guard !folders.isEmpty else { return }
        AccessStore.save(folders)
        accessConfigured = true
        editingAccess = false
        Task.detached {
            AccessStore.probeSelected()
        }
    }

    func editAccess() {
        editingAccess = true
    }

    func openPrivacySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
        if let url {
            NSWorkspace.shared.open(url)
        }
    }

    func startScan() {
        guard !isScanning else { return }
        guard accessConfigured else {
            editingAccess = true
            return
        }
        isScanning = true
        scanCancelled.value = false
        scanProgress = t(.scanning)
        scanState = nil
        let cancelled = scanCancelled
        let roots = AccessStore.scanRoots()
        let cacheRoots = AccessStore.cacheRoots()
        Task.detached {
            let report = DiskScanner.scan(
                roots: roots,
                extraCacheRoots: cacheRoots,
                progress: { snapshot in
                    Task { @MainActor in
                        let now = Date()
                        let finished = snapshot.fraction >= 0.999
                        if !finished, now.timeIntervalSince(self.lastScanUIUpdate) < 0.12 {
                            return
                        }
                        self.lastScanUIUpdate = now
                        self.scanState = snapshot
                        self.scanProgress = snapshot.currentPath
                        self.scanReport = snapshot.partial
                    }
                },
                isCancelled: { cancelled.value }
            )
            await MainActor.run {
                if !cancelled.value {
                    self.scanReport = report
                    self.scanState = ScanProgress(
                        fraction: 1,
                        currentPath: "",
                        tasks: ScanTaskID.allCases.map {
                            ScanTaskProgress(task: $0, fraction: 1, currentPath: "", finished: true)
                        },
                        partial: report
                    )
                }
                self.isScanning = false
                self.scanProgress = ""
            }
        }
    }

    func cancelScan() {
        scanCancelled.value = true
        isScanning = false
        scanProgress = ""
    }

    func emptyCache(_ item: ScanItem) {
        Task.detached {
            do {
                try AppControl.emptyCacheFolder(item.path)
                await MainActor.run { self.startScan() }
            } catch {
                await MainActor.run { self.actionError = error.localizedDescription }
            }
        }
    }

    func previewClean(_ tier: CleanTier) {
        previewTier = tier
        guard let plan = scanReport?.cleanPlan else { return }
        lastCleanResult = DiskCleaner.run(plan, tier: tier, mode: .simulate, confirmed: false)
    }

    func requestClean(_ tier: CleanTier) {
        previewClean(tier)
        pendingCleanTier = tier
    }

    func confirmClean() {
        guard let tier = pendingCleanTier, let plan = scanReport?.cleanPlan else { return }
        pendingCleanTier = nil
        Task.detached {
            let result = DiskCleaner.run(plan, tier: tier, mode: .apply, confirmed: true)
            let verify = DiskCleaner.verify(cleaned: result.cleaned)
            await MainActor.run {
                self.lastCleanResult = result
                self.verifyReport = verify
                if !result.refused.isEmpty {
                    self.actionError = result.refused.compactMap(\.blockedReason).joined(separator: "\n")
                }
                self.startScan()
            }
        }
    }

    func verifyClean() {
        let cleaned = lastCleanResult?.cleaned ?? []
        Task.detached {
            let report = DiskCleaner.verify(cleaned: cleaned)
            await MainActor.run { self.verifyReport = report }
        }
    }

    func runSearch() {
        let query = searchQuery
        guard query.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 else {
            searchHits = []
            return
        }
        isSearching = true
        Task.detached {
            let hits = DeviceSearch.searchFiles(query: query, roots: AccessStore.searchRoots())
            await MainActor.run {
                self.searchHits = hits
                self.isSearching = false
            }
        }
    }

    func reveal(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func toggleFullScreen() {
        guard let window = NSApp.keyWindow ?? NSApp.windows.first(where: { $0.canBecomeKey }) else { return }
        window.toggleFullScreen(nil)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLogin.setEnabled(enabled)
            launchAtLogin = LaunchAtLogin.isEnabled
        } catch {
            launchAtLogin = LaunchAtLogin.isEnabled
            actionError = error.localizedDescription
        }
    }

    func openActivityMonitor() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
    }

    func openTrash() {
        let trash = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        NSWorkspace.shared.open(trash)
    }

    func emptyTrash() {
        let script = NSAppleScript(source: "tell application \"Finder\" to empty trash")
        var error: NSDictionary?
        script?.executeAndReturnError(&error)
        if let error {
            actionError = error.description
        }
    }

    func openDashboardWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { $0.title.contains("MacTik") || $0.isVisible }) {
            window.makeKeyAndOrderFront(nil)
        } else {
            NSApp.windows.first?.makeKeyAndOrderFront(nil)
        }
    }

    private func observeFullScreen() {
        let center = NotificationCenter.default
        center.addObserver(forName: NSWindow.didEnterFullScreenNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.isFullScreen = true }
        }
        center.addObserver(forName: NSWindow.didExitFullScreenNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.isFullScreen = false }
        }
    }

    private func refresh() {
        let next = sampler.sample()
        snapshot = next
        installed = sampler.installedApps(runningPaths: Set(next.apps.map(\.bundlePath)))
        if usageOrderLocked {
            if frozenUsageOrder.isEmpty {
                frozenUsageOrder = filter(next.apps, query: query).sorted(by: compare).map(\.id)
            }
        } else {
            frozenUsageOrder = []
        }
        if let selectedUsage {
            self.selectedUsage = next.apps.first(where: { $0.id == selectedUsage.id }) ?? selectedUsage
        }
        if let selectedInstalled {
            self.selectedInstalled = installed.first(where: { $0.id == selectedInstalled.id }) ?? selectedInstalled
        }
    }

    private func stableUsageOrder(_ apps: [AppUsage]) -> [AppUsage] {
        let map = Dictionary(uniqueKeysWithValues: apps.map { ($0.id, $0) })
        var ordered: [AppUsage] = []
        var seen = Set<String>()
        for id in frozenUsageOrder {
            if let app = map[id] {
                ordered.append(app)
                seen.insert(id)
            }
        }
        let newcomers = apps.filter { !seen.contains($0.id) }.sorted(by: compare)
        return ordered + newcomers
    }

    private func refreshScanIfNeeded() {
        if scanReport != nil { startScan() }
        if !searchQuery.isEmpty { runSearch() }
    }

    private func filter(_ apps: [AppUsage], query: String) -> [AppUsage] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return apps }
        return apps.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }
    }

    private func compare(_ lhs: AppUsage, _ rhs: AppUsage) -> Bool {
        let ordered: Bool
        switch sort {
        case .name:
            ordered = lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        case .cpu:
            ordered = lhs.cpuPercent < rhs.cpuPercent
        case .gpu:
            ordered = (lhs.gpuPercent ?? -1) < (rhs.gpuPercent ?? -1)
        case .ram:
            ordered = lhs.ramBytes < rhs.ramBytes
        case .disk:
            ordered = lhs.diskBytes < rhs.diskBytes
        }
        return sortAscending ? ordered : !ordered
    }
}

private final class ScanFlag: @unchecked Sendable {
    var value = false
}
