import Foundation

public enum AppIdentity {
    public static func bundleURL(forExecutable path: String) -> URL? {
        var url = URL(fileURLWithPath: path)
        var outermost: URL?
        while url.path != "/" {
            if url.pathExtension == "app" {
                outermost = url
            }
            let parent = url.deletingLastPathComponent()
            if parent.path == url.path { break }
            url = parent
        }
        return outermost
    }

    public static func isListedApp(_ bundlePath: String) -> Bool {
        bundlePath.hasPrefix("/Applications/")
            || bundlePath.hasPrefix("/System/Applications/")
            || bundlePath.hasPrefix("/System/Library/CoreServices/Finder.app")
            || bundlePath.hasPrefix("/System/Library/CoreServices/Dock.app")
    }

    public static func displayName(forBundle url: URL) -> String {
        if let bundle = Bundle(url: url) {
            if let display = bundle.infoDictionary?["CFBundleDisplayName"] as? String, !display.isEmpty {
                return display
            }
            if let name = bundle.infoDictionary?["CFBundleName"] as? String, !name.isEmpty {
                return name
            }
        }
        return url.deletingPathExtension().lastPathComponent
    }

    public static func group(_ processes: [ProcessSample]) -> [AppIdentityRecord] {
        var grouped: [String: AppIdentityRecord] = [:]

        for process in processes {
            guard let bundle = bundleURL(forExecutable: process.executablePath) else { continue }
            let key = bundle.path
            if var existing = grouped[key] {
                existing.pids.append(process.pid)
                existing.cpuNs += process.cpuNs
                existing.ramBytes += process.ramBytes
                existing.diskReadBytes += process.diskReadBytes
                existing.diskWriteBytes += process.diskWriteBytes
                existing.gpuNs += process.gpuNs
                grouped[key] = existing
            } else {
                grouped[key] = AppIdentityRecord(
                    name: displayName(forBundle: bundle),
                    bundlePath: key,
                    pids: [process.pid],
                    cpuNs: process.cpuNs,
                    ramBytes: process.ramBytes,
                    diskReadBytes: process.diskReadBytes,
                    diskWriteBytes: process.diskWriteBytes,
                    gpuNs: process.gpuNs
                )
            }
        }

        return grouped.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
