import Foundation

public enum AppLeftovers {
    public static func paths(forBundle bundlePath: String) -> [String] {
        let url = URL(fileURLWithPath: bundlePath)
        let bundle = Bundle(url: url)
        let bundleID = bundle?.bundleIdentifier
        let name = AppIdentity.displayName(forBundle: url)
        let home = FileManager.default.homeDirectoryForCurrentUser
        var candidates: [URL] = []

        if let bundleID {
            candidates += [
                home.appendingPathComponent("Library/Caches/\(bundleID)"),
                home.appendingPathComponent("Library/Preferences/\(bundleID).plist"),
                home.appendingPathComponent("Library/Containers/\(bundleID)"),
                home.appendingPathComponent("Library/Saved Application State/\(bundleID).savedState"),
                home.appendingPathComponent("Library/Application Support/\(bundleID)"),
                home.appendingPathComponent("Library/Logs/\(bundleID)"),
            ]
        }
        candidates += [
            home.appendingPathComponent("Library/Application Support/\(name)"),
            home.appendingPathComponent("Library/Caches/\(name)"),
            home.appendingPathComponent("Library/Logs/\(name)"),
        ]

        return candidates
            .map(\.path)
            .filter { FileManager.default.fileExists(atPath: $0) }
    }
}
