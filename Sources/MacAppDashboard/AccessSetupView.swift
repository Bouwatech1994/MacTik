import AppKit
import AppMetrics
import SwiftUI

struct AccessSetupView: View {
    @EnvironmentObject private var model: DashboardModel
    @State private var selected: Set<AccessFolder> = Set(AccessStore.selectedFolders())

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                AppLogoView()
                    .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.t(.accessTitle))
                        .font(.system(size: 22, weight: .semibold))
                    Text(model.t(.accessHint))
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.muted)
                }
                Spacer()
                Picker(model.t(.language), selection: languageBinding) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.label).tag(language)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 130)
                .labelsHidden()
            }

            Text(model.t(.accessPermissions).uppercased())
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.muted)

            VStack(alignment: .leading, spacing: 10) {
                permissionRow(model.t(.permFolders), model.t(.permFoldersHint))
                permissionRow(model.t(.permFinder), model.t(.permFinderHint))
                HStack(alignment: .top, spacing: 10) {
                    permissionRow(model.t(.permFullDisk), model.t(.permFullDiskHint))
                    Spacer()
                    Button(model.t(.openPrivacySettings)) { model.openPrivacySettings() }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.amber)
                }
            }
            .padding(14)
            .background(Palette.panel)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            HStack {
                Text(model.t(.accessFolders).uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.muted)
                Spacer()
                Button(model.t(.selectAllFolders)) {
                    selected = Set(AccessFolder.allCases)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.amber)
                Button(model.t(.selectDefaultFolders)) {
                    selected = Set(AccessFolder.defaultSelection)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.muted)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(AccessFolder.allCases) { folder in
                        Toggle(isOn: binding(for: folder)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(folderTitle(folder))
                                Text(folder.url().path)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(Palette.muted)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .toggleStyle(.checkbox)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        Divider().overlay(Palette.line.opacity(0.6))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Palette.panel)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            HStack {
                Text(model.t(.accessScanNote))
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
                Spacer()
                Button(model.t(.accessContinue)) {
                    model.completeAccessSetup(Array(selected))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Palette.amber.opacity(selected.isEmpty ? 0.08 : 0.18))
                .foregroundStyle(selected.isEmpty ? Palette.muted : Palette.amber)
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .disabled(selected.isEmpty)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Palette.background)
        .foregroundStyle(Palette.text)
        .onAppear {
            selected = Set(AccessStore.isConfigured ? AccessStore.selectedFolders() : AccessFolder.defaultSelection)
        }
    }

    private var languageBinding: Binding<AppLanguage> {
        Binding(
            get: { model.language },
            set: { model.setLanguage($0) }
        )
    }

    private func binding(for folder: AccessFolder) -> Binding<Bool> {
        Binding(
            get: { selected.contains(folder) },
            set: { isOn in
                if isOn { selected.insert(folder) } else { selected.remove(folder) }
            }
        )
    }

    private func permissionRow(_ title: String, _ hint: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            Text(hint)
                .font(.system(size: 12))
                .foregroundStyle(Palette.muted)
        }
    }

    private func folderTitle(_ folder: AccessFolder) -> String {
        switch folder {
        case .desktop: return model.t(.folderDesktop)
        case .documents: return model.t(.folderDocuments)
        case .downloads: return model.t(.folderDownloads)
        case .pictures: return model.t(.folderPictures)
        case .movies: return model.t(.folderMovies)
        case .music: return model.t(.folderMusic)
        case .caches: return model.t(.folderCaches)
        case .applications: return model.t(.folderApplications)
        case .shared: return model.t(.folderShared)
        }
    }
}
