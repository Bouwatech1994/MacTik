import AppMetrics
import Foundation

enum AccessStore {
    static let configuredKey = "mactik.accessConfigured"
    static let foldersKey = "mactik.accessFolders"

    static var isConfigured: Bool {
        UserDefaults.standard.bool(forKey: configuredKey)
    }

    static func selectedFolders() -> [AccessFolder] {
        let stored = UserDefaults.standard.stringArray(forKey: foldersKey) ?? []
        let folders = stored.compactMap(AccessFolder.init(rawValue:))
        return folders.isEmpty ? AccessFolder.defaultSelection : folders
    }

    static func save(_ folders: [AccessFolder]) {
        UserDefaults.standard.set(folders.map(\.rawValue), forKey: foldersKey)
        UserDefaults.standard.set(true, forKey: configuredKey)
    }

    static func scanRoots(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        AccessCatalog.fileScanRoots(from: selectedFolders(), home: home)
    }

    static func cacheRoots(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        AccessCatalog.cacheScanRoots(from: selectedFolders(), home: home)
    }

    static func searchRoots(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        AccessCatalog.searchRoots(from: selectedFolders(), home: home)
    }

    static func probeSelected() {
        let folders = selectedFolders()
        AccessCatalog.probe(AccessCatalog.searchRoots(from: folders) + cacheRoots())
    }
}
