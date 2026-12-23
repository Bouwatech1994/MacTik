import AppMetrics
import SwiftUI

struct ScannerView: View {
    @EnvironmentObject private var model: DashboardModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.t(.scanner))
                        .font(.system(size: 18, weight: .semibold))
                    Text(model.t(.scanHint))
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.muted)
                    Text(model.t(.simulationHint))
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.amber)
                }
                Spacer()
                if model.scanReport != nil, !model.isScanning {
                    Button(model.t(.verifyClean)) { model.verifyClean() }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.ram)
                }
                if model.isScanning {
                    Button(model.t(.cancelScan)) { model.cancelScan() }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.muted)
                }
                Button(model.isScanning ? model.t(.scanning) : model.t(.scanNow)) {
                    model.startScan()
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Palette.amber.opacity(0.18))
                .foregroundStyle(Palette.amber)
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .disabled(model.isScanning)
            }
            .padding(16)

            if model.isScanning || model.scanState != nil {
                progressPanel
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }

            if let report = model.scanReport {
                HStack(spacing: 10) {
                    summaryTile(model.t(.diskFree), Formatters.bytes(report.cleanPlan.diskFreeBytes), Palette.disk)
                    summaryTile(model.t(.reclaimable), Formatters.bytes(report.cleanPlan.reclaimableBytes()), Palette.cpu)
                    summaryTile(model.t(.largeFolders), "\(report.largeFolders.count)", Palette.ram)
                    summaryTile(model.t(.largeFiles), "\(report.largeFiles.count)", Palette.gpu)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 10)

                if let result = model.lastCleanResult {
                    Text(result.simulated
                         ? "\(model.t(.simulation)): \(Formatters.bytes(result.plannedBytes))"
                         : "\(model.t(.cleaned)): \(Formatters.bytes(result.cleaned.reduce(0) { $0 + $1.bytes }))")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Palette.muted)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                }

                if let verify = model.verifyReport {
                    verifyPanel(verify)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 10)
                }

                Text(model.t(.scanResults).uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.muted)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(CleanTier.allCases) { tier in
                            cleanTierSection(tier, report.cleanPlan)
                        }
                        scanSection(model.t(.largeFolders), report.largeFolders, cacheActions: false)
                        scanSection(model.t(.largeFiles), report.largeFiles, cacheActions: false)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
            } else if !model.isScanning {
                Spacer()
                Text(model.t(.noScanYet))
                    .foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .alert(model.t(.cleanConfirmTitle), isPresented: cleanAlert) {
            Button(model.t(.cancel), role: .cancel) { model.pendingCleanTier = nil }
            Button(model.t(.applyClean), role: .destructive) { model.confirmClean() }
        } message: {
            Text(model.t(.cleanConfirmMessage))
        }
    }

    private var cleanAlert: Binding<Bool> {
        Binding(get: { model.pendingCleanTier != nil }, set: { if !$0 { model.pendingCleanTier = nil } })
    }

    private var progressPanel: some View {
        let state = model.scanState
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(model.t(.scanOverall).uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.amber)
                Spacer()
                Text(percent(state?.fraction ?? 0))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Palette.muted)
            }
            progressBar(state?.fraction ?? 0, tint: Palette.amber)
            if let path = state?.currentPath, !path.isEmpty {
                Text(path)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
            }

            Text(model.t(.scanTasks).uppercased())
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.muted)
                .padding(.top, 4)

            ForEach(state?.tasks ?? defaultTasks) { task in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(taskTitle(task.task))
                            .font(.system(size: 12, weight: .medium))
                        Spacer()
                        Text(task.finished ? model.t(.scanDone) : percent(task.fraction))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(task.finished ? Palette.gpu : Palette.muted)
                    }
                    progressBar(task.fraction, tint: taskTint(task.task))
                    if !task.currentPath.isEmpty, !task.finished {
                        Text(task.currentPath)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(12)
        .background(Palette.panel)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.line, lineWidth: 1))
    }

    private var defaultTasks: [ScanTaskProgress] {
        ScanTaskID.allCases.map { ScanTaskProgress(task: $0, fraction: 0, currentPath: "", finished: false) }
    }

    private func progressBar(_ fraction: Double, tint: Color) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.line)
                Capsule()
                    .fill(tint)
                    .frame(width: max(4, geo.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 7)
    }

    private func percent(_ fraction: Double) -> String {
        "\(Int((min(max(fraction, 0), 1) * 100).rounded()))%"
    }

    private func taskTitle(_ task: ScanTaskID) -> String {
        switch task {
        case .files: return model.t(.largeFiles)
        case .folders: return model.t(.largeFolders)
        case .caches: return model.t(.caches)
        }
    }

    private func taskTint(_ task: ScanTaskID) -> Color {
        switch task {
        case .files: return Palette.ram
        case .folders: return Palette.disk
        case .caches: return Palette.cpu
        }
    }

    private func summaryTile(_ title: String, _ value: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.muted)
            Text(value)
                .font(.system(size: 16, weight: .semibold, design: .monospaced))
                .foregroundStyle(tint)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.panel)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.line, lineWidth: 1))
    }

    private func cleanTierSection(_ tier: CleanTier, _ plan: CleanPlan) -> some View {
        let items = plan.items(for: tier)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(tierTitle(tier).uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.amber)
                Spacer()
                Text(Formatters.bytes(plan.reclaimableBytes(for: tier)))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Palette.muted)
                Button(model.t(.previewClean)) { model.previewClean(tier) }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.ram)
                    .disabled(model.isScanning)
                Button(model.t(.applyClean)) { model.requestClean(tier) }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.cpu)
                    .disabled(model.isScanning || plan.reclaimableBytes(for: tier) == 0)
            }
            Text(tierHint(tier))
                .font(.system(size: 11))
                .foregroundStyle(Palette.muted)
            if items.isEmpty {
                Text("—")
                    .foregroundStyle(Palette.muted)
            } else {
                ForEach(items) { item in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .lineLimit(1)
                            Text(item.path)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(Palette.muted)
                                .lineLimit(1)
                            if let reason = item.blockedReason ?? item.note {
                                Text(reason)
                                    .font(.system(size: 11))
                                    .foregroundStyle(item.blockedReason == nil ? Palette.muted : Palette.cpu)
                            }
                        }
                        Spacer()
                        Text(Formatters.bytes(item.bytes))
                            .font(.system(size: 12, design: .monospaced))
                            .frame(width: 80, alignment: .trailing)
                        Button(model.t(.reveal)) { model.reveal(item.path) }
                            .buttonStyle(.plain)
                            .foregroundStyle(Palette.ram)
                    }
                    .padding(.vertical, 5)
                    Divider().overlay(Palette.line.opacity(0.6))
                }
            }
        }
    }

    private func verifyPanel(_ report: VerifyReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.t(.verifyTitle).uppercased())
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.amber)
            Text("\(model.t(.diskFree)): \(Formatters.bytes(report.diskFreeBytes))")
                .font(.system(size: 12, design: .monospaced))
            ForEach(report.checks) { check in
                Text("\(check.ok ? "✓" : "✗") \(check.title) — \(check.detail)")
                    .font(.system(size: 12))
                    .foregroundStyle(check.warning ? Palette.amber : (check.ok ? Palette.gpu : Palette.cpu))
            }
        }
        .padding(12)
        .background(Palette.panel)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.line, lineWidth: 1))
    }

    private func tierTitle(_ tier: CleanTier) -> String {
        switch tier {
        case .safe: return model.t(.tierSafe)
        case .apps: return model.t(.tierApps)
        case .simulators: return model.t(.tierSimulators)
        case .dev: return model.t(.tierDev)
        }
    }

    private func tierHint(_ tier: CleanTier) -> String {
        switch tier {
        case .safe: return model.t(.tierSafeHint)
        case .apps: return model.t(.tierAppsHint)
        case .simulators: return model.t(.tierSimulatorsHint)
        case .dev: return model.t(.tierDevHint)
        }
    }

    private func scanSection(_ title: String, _ items: [ScanItem], cacheActions: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.amber)
            if items.isEmpty {
                Text("—")
                    .foregroundStyle(Palette.muted)
            } else {
                ForEach(items) { item in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .lineLimit(1)
                            Text(item.path)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(Palette.muted)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(Formatters.bytes(item.bytes))
                            .font(.system(size: 12, design: .monospaced))
                            .frame(width: 80, alignment: .trailing)
                        Button(model.t(.reveal)) { model.reveal(item.path) }
                            .buttonStyle(.plain)
                            .foregroundStyle(Palette.ram)
                        if cacheActions {
                            Button(model.t(.emptyCache)) { model.emptyCache(item) }
                                .buttonStyle(.plain)
                                .foregroundStyle(Palette.cpu)
                                .disabled(model.isScanning)
                        } else {
                            Button(model.t(.trash)) { model.pendingTrashPath = item.path }
                                .buttonStyle(.plain)
                                .foregroundStyle(Palette.cpu)
                                .disabled(!PathGuard.canTrash(item.path) || model.isScanning)
                        }
                    }
                    .padding(.vertical, 5)
                    Divider().overlay(Palette.line.opacity(0.6))
                }
            }
        }
    }
}
