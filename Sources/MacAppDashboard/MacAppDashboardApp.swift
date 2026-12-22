import SwiftUI

@main
struct MacAppDashboardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model: DashboardModel

    init() {
        let model = DashboardModel()
        _model = StateObject(wrappedValue: model)
        MainActor.assumeIsolated {
            AppDelegate.sharedModel = model
        }
    }

    var body: some Scene {
        WindowGroup("MacTik") {
            DashboardView()
                .environmentObject(model)
                .onAppear {
                    AppDelegate.sharedModel = model
                    model.start()
                }
        }
        .defaultSize(width: 1220, height: 780)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(after: .toolbar) {
                Button(model.t(.search)) { model.tab = .search }
                    .keyboardShortcut("f", modifiers: [.command])
                Button(model.isFullScreen ? model.t(.exitFullscreen) : model.t(.fullscreen)) {
                    model.toggleFullScreen()
                }
                .keyboardShortcut("f", modifiers: [.command, .control])
                Button(model.t(.scanner)) { model.tab = .scanner }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
            }
        }
    }
}
