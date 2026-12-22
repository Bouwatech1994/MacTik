import Foundation

public enum AccessFolder: String, CaseIterable, Sendable, Identifiable, Codable {
    case desktop
    case documents
    case downloads
    case pictures
    case movies
    case music
    case caches
    case applications
    case shared

    public var id: String { rawValue }

    public static let defaultSelection: [AccessFolder] = [
        .desktop, .documents, .downloads, .caches,
    ]

    public var isCacheRoot: Bool { self == .caches }

    public func url(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        switch self {
        case .desktop: return home.appendingPathComponent("Desktop")
        case .documents: return home.appendingPathComponent("Documents")
        case .downloads: return home.appendingPathComponent("Downloads")
        case .pictures: return home.appendingPathComponent("Pictures")
        case .movies: return home.appendingPathComponent("Movies")
        case .music: return home.appendingPathComponent("Music")
        case .caches: return home.appendingPathComponent("Library/Caches")
        case .applications: return URL(fileURLWithPath: "/Applications")
        case .shared: return URL(fileURLWithPath: "/Users/Shared")
        }
    }
}

public enum AccessCatalog {
    public static func fileScanRoots(
        from folders: [AccessFolder],
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> [URL] {
        folders.filter { !$0.isCacheRoot }.map { $0.url(home: home) }
    }

    public static func cacheScanRoots(
        from folders: [AccessFolder],
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> [URL] {
        guard folders.contains(.caches) else { return [] }
        return [
            home.appendingPathComponent("Library/Caches"),
            home.appendingPathComponent("Library/Logs"),
            URL(fileURLWithPath: "/Library/Caches"),
            home.appendingPathComponent("Library/Developer/Xcode/DerivedData"),
            home.appendingPathComponent(".npm"),
            home.appendingPathComponent("Library/Caches/Homebrew"),
            home.appendingPathComponent("Library/Caches/pip"),
        ]
    }

    public static func searchRoots(
        from folders: [AccessFolder],
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> [URL] {
        var roots = fileScanRoots(from: folders, home: home)
        if folders.contains(.caches) {
            roots.append(home.appendingPathComponent("Library/Caches"))
        }
        return roots
    }

    public static func probe(_ urls: [URL]) {
        for url in urls {
            _ = try? FileManager.default.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
        }
    }
}
