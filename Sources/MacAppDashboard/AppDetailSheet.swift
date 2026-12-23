import AppKit
import AppMetrics
import SwiftUI

struct UsageDetailSheet: View {
    @EnvironmentObject private var model: DashboardModel
    let app: AppUsage

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                AppIconView(path: app.bundlePath)
                    .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text(app.name)
                        .font(.system(size: 20, weight: .semibold))
                    Text(app.bundlePath)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Palette.muted)
                        .textSelection(.enabled)
                }
                Spacer()
            }

            detailGrid([
                ("CPU", Formatters.percent(app.cpuPercent)),
                ("GPU", Formatters.percent(app.gpuPercent)),
                ("RAM", Formatters.bytes(app.ramBytes)),
                (model.t(.disk), app.diskBytes == 0 ? "…" : Formatters.bytes(app.diskBytes)),
                (model.t(.processes), "\(app.processCount)"),
                (model.t(.diskRate), Formatters.bytesPerSecond(app.diskReadBytesPerSecond + app.diskWriteBytesPerSecond)),
            ])

            if !app.pids.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.t(.processIDs).uppercased())
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Palette.muted)
                    Text(app.pids.map(String.init).joined(separator: ", "))
                        .font(.system(size: 12, design: .monospaced))
                        .textSelection(.enabled)
                }
            }

            HStack {
                Button(model.t(.reveal)) { model.reveal(app.bundlePath) }
                Spacer()
                Button(model.t(.close)) { model.selectedUsage = nil }
                    .keyboardShortcut(.cancelAction)
                Button(model.t(.stop)) {
                    model.selectedUsage = nil
                    model.pendingStop = app
                }
                .disabled(!AppControl.canStop(bundlePath: app.bundlePath))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 520)
        .background(Palette.panel)
        .foregroundStyle(Palette.text)
    }
}

struct InstalledDetailSheet: View {
    @EnvironmentObject private var model: DashboardModel
    let app: InstalledApp

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                AppIconView(path: app.bundlePath)
                    .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text(app.name)
                        .font(.system(size: 20, weight: .semibold))
                    Text(app.bundlePath)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Palette.muted)
                        .textSelection(.enabled)
                }
                Spacer()
            }

            detailGrid([
                (model.t(.status), app.isRunning ? model.t(.running) : model.t(.idle)),
                (model.t(.disk), app.diskBytes == 0 ? "…" : Formatters.bytes(app.diskBytes)),
            ])

            HStack {
                Button(model.t(.reveal)) { model.reveal(app.bundlePath) }
                Spacer()
                Button(model.t(.close)) { model.selectedInstalled = nil }
                    .keyboardShortcut(.cancelAction)
                Button(model.t(.uninstall)) {
                    model.selectedInstalled = nil
                    model.pendingUninstall = app
                }
                .disabled(!app.canUninstall)
            }
        }
        .padding(22)
        .frame(width: 520)
        .background(Palette.panel)
        .foregroundStyle(Palette.text)
    }
}

private func detailGrid(_ rows: [(String, String)]) -> some View {
    VStack(spacing: 8) {
        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
            HStack {
                Text(row.0)
                    .foregroundStyle(Palette.muted)
                Spacer()
                Text(row.1)
                    .font(.system(size: 13, design: .monospaced))
            }
        }
    }
    .padding(12)
    .background(Palette.background.opacity(0.55))
    .clipShape(RoundedRectangle(cornerRadius: 10))
}
