import Foundation

final class DiskFootprintCache: @unchecked Sendable {
    private var sizes: [String: UInt64] = [:]
    private let lock = NSLock()
    private let queue = DispatchQueue(label: "macappdashboard.disk", qos: .utility)
    private var inflight: Set<String> = []

    func size(for bundlePath: String) -> UInt64 {
        lock.lock()
        if let cached = sizes[bundlePath] {
            lock.unlock()
            return cached
        }
        let shouldMeasure = !inflight.contains(bundlePath)
        if shouldMeasure {
            inflight.insert(bundlePath)
        }
        lock.unlock()

        if shouldMeasure {
            queue.async { [weak self] in
                let measured = Self.measure(bundlePath)
                guard let self else { return }
                self.lock.lock()
                self.sizes[bundlePath] = measured
                self.inflight.remove(bundlePath)
                self.lock.unlock()
            }
        }
        return 0
    }

    static func measure(_ bundlePath: String) -> UInt64 {
        let url = URL(fileURLWithPath: bundlePath)
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }

        var total: UInt64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey]) else {
                continue
            }
            if values.isSymbolicLink == true { continue }
            if values.isRegularFile == true {
                total += UInt64(values.fileSize ?? 0)
            }
        }
        return total
    }
}
