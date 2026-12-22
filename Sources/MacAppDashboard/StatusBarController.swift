import AppKit
import AppMetrics
import Combine
import SwiftUI

@MainActor
final class StatusBarController: NSObject {
    private let model: DashboardModel
    private let item: NSStatusItem
    private let popover = NSPopover()
    private var cancellable: AnyCancellable?

    init(model: DashboardModel) {
        self.model = model
        self.item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        popover.behavior = .transient
        popover.animates = true
        popover.contentSize = NSSize(width: 320, height: 340)
        popover.contentViewController = NSHostingController(
            rootView: MenuBarPanel().environmentObject(model)
        )

        if let button = item.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.imagePosition = .imageLeading
        }

        refreshLabel()
        cancellable = model.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async {
                self?.refreshLabel()
            }
        }
        model.start()
    }

    private func refreshLabel() {
        guard let button = item.button else { return }
        button.attributedTitle = Self.menuTitle(from: model.snapshot?.system)
        button.toolTip = "MacTik"
    }

    static func menuTitle(from system: SystemUsage?) -> NSAttributedString {
        let cpu = compactPercent(system?.cpuPercent)
        let gpu = compactPercent(system?.gpuPercent)
        let ram = compactRatio(system?.ramUsedBytes, system?.ramTotalBytes)
        let disk = compactRatio(system?.diskUsedBytes, system?.diskTotalBytes)
        let text = "CPU \(cpu)  GPU \(gpu)  RAM \(ram)  SSD \(disk)"
        return NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .medium),
                .foregroundColor: NSColor.labelColor,
            ]
        )
    }

    private static func compactPercent(_ value: Double?) -> String {
        guard let value else { return "—" }
        return "\(Int(value.rounded()))%"
    }

    private static func compactRatio(_ used: UInt64?, _ total: UInt64?) -> String {
        guard let used, let total, total > 0 else { return "—" }
        return "\(Int((Double(used) / Double(total) * 100).rounded()))%"
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = item.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            model.start()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static weak var sharedModel: DashboardModel?
    private var statusBar: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        if let model = Self.sharedModel {
            statusBar = StatusBarController(model: model)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            NSApp.windows.first?.makeKeyAndOrderFront(nil)
        }
        return true
    }
}
