import Foundation
import IOKit

public enum GPUMetrics {
    public static func parseCreatorPID(_ creator: String) -> Int32? {
        guard creator.hasPrefix("pid ") else { return nil }
        let rest = creator.dropFirst(4)
        let pidPart = rest.split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false).first?
            .trimmingCharacters(in: .whitespaces) ?? ""
        guard !pidPart.isEmpty, let pid = Int32(pidPart) else { return nil }
        return pid
    }

    public static func gpuTimeByPID() -> [Int32: UInt64] {
        var result: [Int32: UInt64] = [:]
        let root = IORegistryGetRootEntry(kIOMainPortDefault)
        guard root != 0 else { return result }
        defer { IOObjectRelease(root) }

        walk(entry: root, plane: kIOServicePlane, into: &result)
        walk(entry: root, plane: kIODeviceTreePlane, into: &result)
        return result
    }

    public static func deviceUtilizationPercent() -> Double? {
        guard let matching = IOServiceMatching("IOAccelerator") else { return nil }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }
            if let stats = property(service, "PerformanceStatistics") as? [String: Any] {
                if let value = number(stats["Device Utilization %"]) {
                    return value
                }
            }
        }
        return nil
    }

    private static func walk(entry: io_registry_entry_t, plane: UnsafePointer<CChar>, into result: inout [Int32: UInt64]) {
        inspect(entry: entry, into: &result)

        var iterator: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(entry, plane, &iterator) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iterator) }

        var child = IOIteratorNext(iterator)
        while child != 0 {
            walk(entry: child, plane: plane, into: &result)
            IOObjectRelease(child)
            child = IOIteratorNext(iterator)
        }
    }

    private static func inspect(entry: io_registry_entry_t, into result: inout [Int32: UInt64]) {
        guard let creator = property(entry, "IOUserClientCreator") as? String,
              let pid = parseCreatorPID(creator) else { return }

        var total: UInt64 = 0
        if let direct = number(property(entry, "accumulatedGPUTime")) {
            total += UInt64(direct)
        } else if let usage = property(entry, "AppUsage") as? [[String: Any]] {
            for item in usage {
                if let value = number(item["accumulatedGPUTime"]) {
                    total += UInt64(value)
                }
            }
        }

        if total > 0 {
            result[pid, default: 0] += total
        }
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let value = value as? Double { return value }
        if let value = value as? Int { return Double(value) }
        if let value = value as? UInt64 { return Double(value) }
        return nil
    }
}
