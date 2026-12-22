import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: DashboardModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(model.t(.settings))
                .font(.system(size: 18, weight: .semibold))

            VStack(alignment: .leading, spacing: 8) {
                Text(model.t(.language))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.muted)
                Picker(model.t(.language), selection: languageBinding) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.label).tag(language)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 260)
            }

            Toggle(isOn: launchBinding) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.t(.launchAtLogin))
                    Text(model.t(.launchAtLoginHint))
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.muted)
                }
            }
            .toggleStyle(.switch)
            .frame(maxWidth: 420, alignment: .leading)

            VStack(alignment: .leading, spacing: 8) {
                Text(model.t(.accessFolders))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.muted)
                Text(model.t(.accessScanNote))
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
                Button(model.t(.editAccess)) { model.editAccess() }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.amber)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(model.t(.leftoversNote))
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
                Text(model.t(.cacheHint))
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
            }

            HStack(spacing: 16) {
                Button(model.t(.openTrash)) { model.openTrash() }
                Button(model.t(.emptyTrash)) { model.confirmEmptyTrash = true }
                Button(model.t(.openActivityMonitor)) { model.openActivityMonitor() }
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.amber)

            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var languageBinding: Binding<AppLanguage> {
        Binding(
            get: { model.language },
            set: { model.setLanguage($0) }
        )
    }

    private var launchBinding: Binding<Bool> {
        Binding(
            get: { model.launchAtLogin },
            set: { model.setLaunchAtLogin($0) }
        )
    }
}
