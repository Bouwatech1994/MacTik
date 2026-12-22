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
                }
                Spacer()
                if model.scanReport?.caches.isEmpty == false, !model.isScanning {
                    Button(model.t(.emptyAllCaches)) { model.emptyAllCaches() }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.cpu)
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
                    summaryTile(model.t(.largeFolders), "\(report.largeFolders.count)", Palette.disk)
                    summaryTile(model.t(.largeFiles), "\(report.largeFiles.count)", Palette.ram)
                    summaryTile(model.t(.cacheTotal), Formatters.bytes(report.reclaimableCacheBytes), Palette.cpu)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 10)

                Text(model.t(.scanResults).uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.muted)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        scanSection(model.t(.largeFolders), report.largeFolders, cacheActions: false)
                        scanSection(model.t(.largeFiles), report.largeFiles, cacheActions: false)
                        scanSection(model.t(.caches), report.caches, cacheActions: true)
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
