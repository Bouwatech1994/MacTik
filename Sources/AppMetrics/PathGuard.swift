import Foundation

public enum PathGuard {
    public static func canTrash(_ path: String) -> Bool {
        let resolved = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        let home = FileManager.default.homeDirectoryForCurrentUser.resolvingSymlinksInPath().path
        let allowedPrefixes = [
            home + "/",
            "/Applications/",
            "/Library/Caches/",
            "/Users/Shared/",
        ]
        let blocked = ["/", "/System", "/usr", "/bin", "/sbin", "/private/var", home]
        if blocked.contains(resolved) { return false }
        if resolved.hasPrefix("/System/") { return false }
        return allowedPrefixes.contains { resolved.hasPrefix($0) }
    }

    public static func trash(_ path: String) throws {
        guard canTrash(path) else { throw AppControlError.protectedPath }
        var resulting: NSURL?
        try FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: &resulting)
    }
}
