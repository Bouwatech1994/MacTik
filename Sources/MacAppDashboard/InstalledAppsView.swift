import AppMetrics
import SwiftUI

struct InstalledAppsView: View {
    @EnvironmentObject private var model: DashboardModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Palette.muted)
                TextField(model.t(.filterInstalled), text: $model.installedQuery)
                    .textFieldStyle(.plain)
                Spacer()
                Text("\(model.visibleInstalled.count) \(model.t(.installedCount))")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)

            Text(model.t(.leftoversNote))
                .font(.system(size: 11))
                .foregroundStyle(Palette.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 6)

            HStack(spacing: 12) {
                Color.clear.frame(width: 28, height: 16)
                Text(model.t(.applications).uppercased())
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(model.t(.status).uppercased())
                    .frame(width: 90, alignment: .trailing)
                Text(model.t(.disk).uppercased())
                    .frame(width: 90, alignment: .trailing)
                Text("")
                    .frame(width: 110)
            }
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .foregroundStyle(Palette.muted)
            .padding(.horizontal, 16)
            .padding(.vertical, 5)
            .background(Palette.panel.opacity(0.7))
            .fixedSize(horizontal: false, vertical: true)

            if model.visibleInstalled.isEmpty {
                Spacer()
                Text(model.t(.noInstalled))
                    .foregroundStyle(Palette.muted)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.visibleInstalled) { app in
                            InstalledAppRow(app: app, language: model.language, onOpen: {
                                model.selectedInstalled = app
                            }, onUninstall: {
                                model.pendingUninstall = app
                            })
                            Divider().overlay(Palette.line.opacity(0.6))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

struct InstalledAppRow: View {
    let app: InstalledApp
    let language: AppLanguage
    let onOpen: () -> Void
    let onUninstall: () -> Void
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
                        Text(app.bundlePath)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(app.isRunning ? L10n.t(.running, language) : L10n.t(.idle, language))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(app.isRunning ? Palette.gpu : Palette.muted)
                        .frame(width: 90, alignment: .trailing)
                    Text(app.diskBytes == 0 ? "…" : Formatters.bytes(app.diskBytes))
                        .font(.system(size: 13, design: .monospaced))
                        .frame(width: 90, alignment: .trailing)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(L10n.t(.uninstall, language), action: onUninstall)
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(app.canUninstall ? Palette.cpu : Palette.muted)
                .disabled(!app.canUninstall)
                .frame(width: 110, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(hovering ? Palette.amber.opacity(0.16) : Color.clear)
        .onHover { hovering = $0 }
    }
}
