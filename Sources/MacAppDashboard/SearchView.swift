import AppMetrics
import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var model: DashboardModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Palette.muted)
                TextField(model.t(.searchPlaceholder), text: $model.searchQuery)
                    .textFieldStyle(.plain)
                    .onSubmit { model.runSearch() }
                Button(model.t(.search)) { model.runSearch() }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.amber)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            Text(model.t(.searchHint))
                .font(.system(size: 12))
                .foregroundStyle(Palette.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

            if model.isSearching {
                Spacer()
                Text(model.t(.searching)).foregroundStyle(Palette.muted)
                Spacer()
            } else if model.searchHits.isEmpty {
                Spacer()
                Text(model.searchQuery.count >= 2 ? model.t(.noResults) : model.t(.searchHint))
                    .foregroundStyle(Palette.muted)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.searchHits) { hit in
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(hit.name).lineLimit(1)
                                    Text(hit.path)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(Palette.muted)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Text(hit.bytes == 0 ? "—" : Formatters.bytes(hit.bytes))
                                    .font(.system(size: 12, design: .monospaced))
                                Button(model.t(.reveal)) { model.reveal(hit.path) }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(Palette.ram)
                                Button(model.t(.trash)) { model.pendingTrashPath = hit.path }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(Palette.cpu)
                                    .disabled(!PathGuard.canTrash(hit.path))
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 7)
                            Divider().overlay(Palette.line.opacity(0.6))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
