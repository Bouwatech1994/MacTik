import Foundation

public struct SearchHit: Identifiable, Sendable, Equatable {
    public var id: String { path }
    public var name: String
    public var path: String
    public var bytes: UInt64

    public init(name: String, path: String, bytes: UInt64) {
        self.name = name
        self.path = path
        self.bytes = bytes
    }
}

public enum DeviceSearch {
    public static func searchFiles(query: String, roots: [URL]? = nil, limit: Int = 80) -> [SearchHit] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return [] }

        if let roots {
            return walk(query: trimmed, roots: roots, limit: limit)
        }

        let spotlight = spotlightSearch(query: trimmed, limit: limit)
        if !spotlight.isEmpty { return spotlight }

        let home = FileManager.default.homeDirectoryForCurrentUser
        return walk(
            query: trimmed,
            roots: [home, URL(fileURLWithPath: "/Applications"), URL(fileURLWithPath: "/Users/Shared")],
            limit: limit
        )
    }

    public static func isBlocked(_ path: String) -> Bool {
        let blockedPrefixes = ["/System/", "/usr/", "/bin/", "/sbin/", "/private/var/db/", "/Library/Apple/"]
        if path == "/" || path == "/System" || path == "/usr" { return true }
        return blockedPrefixes.contains { path.hasPrefix($0) }
    }

    private static func spotlightSearch(query: String, limit: Int) -> [SearchHit] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
        process.arguments = ["-name", query]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            return []
        }
        process.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let text = String(data: data, encoding: .utf8) else { return [] }

        var hits: [SearchHit] = []
        for line in text.split(whereSeparator: \.isNewline) {
            if hits.count >= limit { break }
            let path = String(line)
            if isBlocked(path) { continue }
            hits.append(hit(for: path))
        }
        return hits
    }

    private static func walk(query: String, roots: [URL], limit: Int) -> [SearchHit] {
        var hits: [SearchHit] = []
        for root in roots {
            search(in: root, query: query, hits: &hits, limit: limit)
            if hits.count >= limit { break }
        }
        return Array(hits.prefix(limit))
    }

    private static func search(in root: URL, query: String, hits: inout [SearchHit], limit: Int) {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return }

        for case let url as URL in enumerator {
            if hits.count >= limit { return }
            if isBlocked(url.path) { continue }
            if DiskScanner.isProtectedMedia(url) {
                enumerator.skipDescendants()
                continue
            }
            if url.lastPathComponent.localizedCaseInsensitiveContains(query) {
                hits.append(hit(for: url.path))
            }
        }
    }

    private static func hit(for path: String) -> SearchHit {
        let url = URL(fileURLWithPath: path)
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey, .totalFileAllocatedSizeKey])
        let bytes: UInt64
        if values?.isDirectory == true {
            bytes = UInt64(values?.totalFileAllocatedSize ?? 0)
        } else {
            bytes = UInt64(values?.fileSize ?? 0)
        }
        return SearchHit(name: url.lastPathComponent, path: url.resolvingSymlinksInPath().path, bytes: bytes)
    }
}
