import AppKit
import AppMetrics
import SwiftUI

struct MenuBarPanel: View {
    @EnvironmentObject private var model: DashboardModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(model.t(.appName).uppercased())
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(Palette.amber)
                Spacer()
                Text(model.snapshot?.system.chipName ?? "")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Palette.muted)
            }

            HStack(spacing: 8) {
                miniMeter("CPU", Formatters.percent(model.snapshot?.system.cpuPercent), Palette.cpu)
                miniMeter("GPU", Formatters.percent(model.snapshot?.system.gpuPercent), Palette.gpu)
                miniMeter("RAM", ramLabel, Palette.ram)
                miniMeter("SSD", diskLabel, Palette.disk)
            }

            Divider().overlay(Palette.line)

            Text(model.t(.topApps))
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.muted)

            ForEach((model.snapshot?.apps ?? []).prefix(6)) { app in
                HStack(spacing: 8) {
                    AppIconView(path: app.bundlePath)
                        .frame(width: 18, height: 18)
                    Text(app.name)
                        .lineLimit(1)
                    Spacer()
                    Text(Formatters.percent(app.cpuPercent))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Palette.cpu)
                    Text(Formatters.bytes(app.ramBytes))
                        .font(.system(size: 11, design: .monospaced))
                        .frame(width: 58, alignment: .trailing)
                }
            }

            Divider().overlay(Palette.line)

            HStack {
                Button(model.t(.openDashboard)) {
                    model.openDashboardWindow()
                }
                Spacer()
                Button(model.t(.quit)) {
                    NSApp.terminate(nil)
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.amber)
        }
        .padding(14)
        .frame(width: 320)
        .background(Palette.background)
        .foregroundStyle(Palette.text)
        .environment(\.layoutDirection, model.language.layoutDirection)
    }

    private var ramLabel: String {
        guard let system = model.snapshot?.system else { return "—" }
        return Formatters.bytes(system.ramUsedBytes)
    }

    private var diskLabel: String {
        guard let system = model.snapshot?.system, system.diskTotalBytes > 0 else { return "—" }
        let percent = Int((Double(system.diskUsedBytes) / Double(system.diskTotalBytes) * 100).rounded())
        return "\(percent)%"
    }

    private func miniMeter(_ title: String, _ value: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.muted)
            Text(value)
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Palette.panel)
    }
}
