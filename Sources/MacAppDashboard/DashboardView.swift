import AppKit
import AppMetrics
import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var model: DashboardModel

    var body: some View {
        Group {
            if !model.accessConfigured || model.editingAccess {
                AccessSetupView()
            } else {
                HStack(spacing: 0) {
                    sidebar
                    Divider().overlay(Palette.line)
                    VStack(spacing: 0) {
                        header
                        Divider().overlay(Palette.line)
                        content
                    }
                }
            }
        }
        .background(Palette.background)
        .foregroundStyle(Palette.text)
        .environment(\.layoutDirection, model.language.layoutDirection)
        .frame(minWidth: 1040, minHeight: 620)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .alert(model.t(.stopTitle), isPresented: stopAlert) {
            Button(model.t(.cancel), role: .cancel) { model.pendingStop = nil }
            Button(model.t(.stop), role: .destructive) { model.confirmStop() }
        } message: {
            Text(model.t(.stopMessage))
        }
        .alert(model.t(.uninstallTitle), isPresented: uninstallAlert) {
            Button(model.t(.cancel), role: .cancel) { model.pendingUninstall = nil }
            Button(model.t(.moveToTrash), role: .destructive) { model.confirmUninstall() }
        } message: {
            Text(model.t(.uninstallMessage))
        }
        .alert(model.t(.moveToTrash), isPresented: trashAlert) {
            Button(model.t(.cancel), role: .cancel) { model.pendingTrashPath = nil }
            Button(model.t(.moveToTrash), role: .destructive) { model.confirmTrash() }
        }
        .alert(model.t(.actionFailed), isPresented: errorAlert) {
            Button(model.t(.ok), role: .cancel) { model.actionError = nil }
        } message: {
            Text(model.actionError ?? "")
        }
        .alert(model.t(.emptyTrashTitle), isPresented: $model.confirmEmptyTrash) {
            Button(model.t(.cancel), role: .cancel) { model.confirmEmptyTrash = false }
            Button(model.t(.emptyTrash), role: .destructive) { model.emptyTrash() }
        } message: {
            Text(model.t(.emptyTrashMessage))
        }
        .sheet(item: $model.selectedUsage) { app in
            UsageDetailSheet(app: model.liveSelectedUsage ?? app)
                .environmentObject(model)
        }
        .sheet(item: $model.selectedInstalled) { app in
            InstalledDetailSheet(app: model.liveSelectedInstalled ?? app)
                .environmentObject(model)
        }
    }

    private var stopAlert: Binding<Bool> {
        Binding(get: { model.pendingStop != nil }, set: { if !$0 { model.pendingStop = nil } })
    }

    private var uninstallAlert: Binding<Bool> {
        Binding(get: { model.pendingUninstall != nil }, set: { if !$0 { model.pendingUninstall = nil } })
    }

    private var trashAlert: Binding<Bool> {
        Binding(get: { model.pendingTrashPath != nil }, set: { if !$0 { model.pendingTrashPath = nil } })
    }

    private var errorAlert: Binding<Bool> {
        Binding(get: { model.actionError != nil }, set: { if !$0 { model.actionError = nil } })
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                AppLogoView()
                    .frame(width: 28, height: 28)
                Text(model.t(.appName))
                    .font(.system(size: 16, weight: .semibold))
            }
            .padding(.bottom, 12)

            ForEach(DashboardTab.allCases) { tab in
                Button {
                    model.tab = tab
                } label: {
                    HStack(spacing: 8) {
                        Capsule()
                            .fill(model.tab == tab ? Palette.amber : Color.clear)
                            .frame(width: 3, height: 16)
                        Image(systemName: tab.icon)
                            .frame(width: 16)
                        Text(tab.title(model.language))
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
                    .background(model.tab == tab ? Palette.amber.opacity(0.14) : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .foregroundStyle(model.tab == tab ? Palette.amber : Palette.text)
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(14)
        .frame(width: 196)
        .background(Palette.panel)
    }

    private var header: some View {
        let system = model.snapshot?.system
        return HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(system?.machineName ?? "Mac")
                    .font(.system(size: 20, weight: .semibold))
                Text(system?.chipName ?? model.t(.tagline))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Palette.muted)
            }
            Spacer()
            MeterTile(title: "CPU", value: Formatters.percent(system?.cpuPercent), fill: (system?.cpuPercent ?? 0) / 100, tint: Palette.cpu)
            MeterTile(title: "GPU", value: Formatters.percent(system?.gpuPercent), fill: (system?.gpuPercent ?? 0) / 100, tint: Palette.gpu)
            MeterTile(title: "RAM", value: ramLabel(system), fill: ramFill(system), tint: Palette.ram)
            MeterTile(title: "DISK", value: diskLabel(system), fill: diskFill(system), tint: Palette.disk)
            Picker(model.t(.language), selection: languageBinding) {
                ForEach(AppLanguage.allCases) { language in
                    Text(language.label).tag(language)
                }
            }
            .pickerStyle(.menu)
            .frame(width: 118)
            .labelsHidden()
            Button {
                model.toggleFullScreen()
            } label: {
                Image(systemName: model.isFullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(8)
                    .background(Palette.background.opacity(0.55))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.line, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help(model.isFullScreen ? model.t(.exitFullscreen) : model.t(.fullscreen))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Palette.panel)
    }

    @ViewBuilder
    private var content: some View {
        switch model.tab {
        case .usage: usagePane
        case .applications: InstalledAppsView()
        case .scanner: ScannerView()
        case .search: SearchView()
        case .settings: SettingsView()
        }
    }

    private var usagePane: some View {
        VStack(spacing: 0) {
            toolbar
            tableHeader
            if model.visibleApps.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.visibleApps) { app in
                            AppRow(app: app, language: model.language, onOpen: {
                                model.selectedUsage = app
                            }, onStop: {
                                model.pendingStop = app
                            })
                            Divider().overlay(Palette.line.opacity(0.6))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .onHover { hovering in
                    model.setUsageListHovered(hovering)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var toolbar: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.muted)
            TextField(model.t(.filterApps), text: $model.query)
                .textFieldStyle(.plain)
            Spacer()
            Text("\(model.visibleApps.count) \(model.t(.appsCount))")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Palette.muted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private var tableHeader: some View {
        HStack(spacing: 12) {
            Color.clear.frame(width: 28, height: 16)
            headerButton(model.t(.applications), column: .name, width: nil, alignment: .leading)
            headerButton("CPU", column: .cpu, width: 88, alignment: .trailing)
            headerButton("GPU", column: .gpu, width: 88, alignment: .trailing)
            headerButton("RAM", column: .ram, width: 100, alignment: .trailing)
            headerButton("Disk", column: .disk, width: 120, alignment: .trailing)
            Text(model.t(.stop).uppercased())
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.muted)
                .frame(width: 72, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 5)
        .background(Palette.panel.opacity(0.7))
        .fixedSize(horizontal: false, vertical: true)
    }

    private func headerButton(_ title: String, column: SortColumn, width: CGFloat?, alignment: Alignment) -> some View {
        Button {
            model.toggleSort(column)
        } label: {
            HStack(spacing: 4) {
                if alignment == .trailing { Spacer(minLength: 0) }
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(model.sort == column ? Palette.amber : Palette.muted)
                if model.sort == column {
                    Image(systemName: model.sortAscending ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Palette.amber)
                }
                if alignment == .leading { Spacer(minLength: 0) }
            }
            .frame(width: width, alignment: alignment)
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Spacer()
            Text(model.snapshot == nil ? model.t(.sampling) : model.t(.noApps))
                .foregroundStyle(Palette.muted)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func ramLabel(_ system: SystemUsage?) -> String {
        guard let system else { return "—" }
        return "\(Formatters.bytes(system.ramUsedBytes)) / \(Formatters.bytes(system.ramTotalBytes))"
    }

    private func diskLabel(_ system: SystemUsage?) -> String {
        guard let system else { return "—" }
        return "\(Formatters.bytes(system.diskUsedBytes)) / \(Formatters.bytes(system.diskTotalBytes))"
    }

    private func ramFill(_ system: SystemUsage?) -> Double {
        guard let system, system.ramTotalBytes > 0 else { return 0 }
        return Double(system.ramUsedBytes) / Double(system.ramTotalBytes)
    }

    private func diskFill(_ system: SystemUsage?) -> Double {
        guard let system, system.diskTotalBytes > 0 else { return 0 }
        return Double(system.diskUsedBytes) / Double(system.diskTotalBytes)
    }

    private var languageBinding: Binding<AppLanguage> {
        Binding(
            get: { model.language },
            set: { model.setLanguage($0) }
        )
    }
}

struct MeterTile: View {
    let title: String
    let value: String
    let fill: Double
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.muted)
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .lineLimit(1)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.line)
                    Capsule()
                        .fill(tint)
                        .frame(width: max(4, geo.size.width * min(max(fill, 0), 1)))
                }
            }
            .frame(height: 5)
        }
        .padding(8)
        .frame(width: 132, alignment: .leading)
        .background(Palette.background.opacity(0.55))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Palette.line, lineWidth: 1)
        )
    }
}

struct AppRow: View {
    let app: AppUsage
    let language: AppLanguage
    let onOpen: () -> Void
    let onStop: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    AppIconView(path: app.bundlePath)
                        .frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.name)
                            .font(.system(size: 14, weight: .medium))
                            .lineLimit(1)
                        Text("\(app.processCount) \(L10n.t(.processes, language))")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    metric(Formatters.percent(app.cpuPercent), width: 88, tint: Palette.cpu, fill: min(app.cpuPercent / 100, 1))
                    metric(Formatters.percent(app.gpuPercent), width: 88, tint: Palette.gpu, fill: min((app.gpuPercent ?? 0) / 100, 1))
                    Text(Formatters.bytes(app.ramBytes))
                        .font(.system(size: 13, design: .monospaced))
                        .frame(width: 100, alignment: .trailing)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(app.diskBytes == 0 ? "…" : Formatters.bytes(app.diskBytes))
                            .font(.system(size: 13, design: .monospaced))
                        Text(Formatters.bytesPerSecond(app.diskReadBytesPerSecond + app.diskWriteBytesPerSecond))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                    }
                    .frame(width: 120, alignment: .trailing)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(L10n.t(.stop, language), action: onStop)
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(AppControl.canStop(bundlePath: app.bundlePath) ? Palette.cpu : Palette.muted)
                .disabled(!AppControl.canStop(bundlePath: app.bundlePath))
                .frame(width: 72, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(hovering ? Palette.amber.opacity(0.16) : Color.clear)
        .onHover { hovering = $0 }
    }

    private func metric(_ text: String, width: CGFloat, tint: Color, fill: Double) -> some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text(text)
                .font(.system(size: 13, design: .monospaced))
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.line)
                    Capsule().fill(tint).frame(width: max(text == "—" ? 0 : 3, geo.size.width * fill))
                }
            }
            .frame(height: 3)
        }
        .frame(width: width)
    }
}

struct AppIconView: View {
    let path: String

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: path))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
    }
}

struct AppLogoView: View {
    private static var logoURL: URL? {
        if let url = Bundle.main.url(forResource: "logo", withExtension: "png") {
            return url
        }
        let nested = Bundle.main.resourceURL?
            .appendingPathComponent("MacAppDashboard_MacAppDashboard.bundle/logo.png")
        if let nested, FileManager.default.fileExists(atPath: nested.path) {
            return nested
        }
        return Bundle.module.url(forResource: "logo", withExtension: "png")
    }

    var body: some View {
        if let url = Self.logoURL,
           let image = NSImage(contentsOf: url) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        } else {
            Image(systemName: "scope")
                .foregroundStyle(Palette.amber)
        }
    }
}

enum Palette {
    static let background = Color(red: 0.07, green: 0.08, blue: 0.09)
    static let panel = Color(red: 0.10, green: 0.11, blue: 0.12)
    static let line = Color.white.opacity(0.08)
    static let text = Color(red: 0.93, green: 0.93, blue: 0.90)
    static let muted = Color.white.opacity(0.48)
    static let amber = Color(red: 0.93, green: 0.70, blue: 0.32)
    static let cpu = Color(red: 0.95, green: 0.55, blue: 0.28)
    static let gpu = Color(red: 0.42, green: 0.78, blue: 0.62)
    static let ram = Color(red: 0.45, green: 0.68, blue: 0.92)
    static let disk = Color(red: 0.78, green: 0.62, blue: 0.90)
}
