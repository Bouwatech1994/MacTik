import Darwin
import Foundation

enum SystemSampler {
    static func snapshot(previousCPU: host_cpu_load_info?) -> (SystemUsage, host_cpu_load_info?) {
        let cpuLoad = cpuLoadInfo()
        let cpuPercent: Double
        if let previousCPU, let cpuLoad {
            cpuPercent = cpuPercentDelta(previous: previousCPU, current: cpuLoad)
        } else {
            cpuPercent = 0
        }

        let ram = ramUsage()
        let disk = diskUsage()

        let usage = SystemUsage(
            cpuPercent: cpuPercent,
            gpuPercent: GPUMetrics.deviceUtilizationPercent(),
            ramUsedBytes: ram.used,
            ramTotalBytes: ram.total,
            diskUsedBytes: disk.used,
            diskTotalBytes: disk.total,
            machineName: Host.current().localizedName ?? "Mac",
            chipName: sysctlString("machdep.cpu.brand_string") ?? "Apple Silicon"
        )
        return (usage, cpuLoad)
    }

    static func cpuLoadInfo() -> host_cpu_load_info? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, rebound, &count)
            }
        }
        return result == KERN_SUCCESS ? info : nil
    }

    private static func cpuPercentDelta(previous: host_cpu_load_info, current: host_cpu_load_info) -> Double {
        let user = Double(current.cpu_ticks.0 &- previous.cpu_ticks.0)
        let system = Double(current.cpu_ticks.1 &- previous.cpu_ticks.1)
        let idle = Double(current.cpu_ticks.2 &- previous.cpu_ticks.2)
        let nice = Double(current.cpu_ticks.3 &- previous.cpu_ticks.3)
        let total = user + system + idle + nice
        guard total > 0 else { return 0 }
        return ((user + system + nice) / total) * 100
    }

    private static func ramUsage() -> (used: UInt64, total: UInt64) {
        let total = sysctlUInt64("hw.memsize") ?? 0
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else { return (0, total) }
        let page = UInt64(sysctlInt("hw.pagesize") ?? 16384)
        let usedPages = UInt64(stats.active_count + stats.wire_count + stats.compressor_page_count)
        return (usedPages * page, total)
    }

    private static func diskUsage() -> (used: UInt64, total: UInt64) {
        let url = URL(fileURLWithPath: "/")
        guard let values = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
              let total = values.volumeTotalCapacity else {
            return (0, 0)
        }
        let available = UInt64(values.volumeAvailableCapacityForImportantUsage ?? 0)
        let totalBytes = UInt64(total)
        let used = totalBytes > available ? totalBytes - available : 0
        return (used, totalBytes)
    }

    private static func sysctlUInt64(_ name: String) -> UInt64? {
        var value: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        let result = sysctlbyname(name, &value, &size, nil, 0)
        return result == 0 ? value : nil
    }

    private static func sysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let result = sysctlbyname(name, &value, &size, nil, 0)
        return result == 0 ? Int(value) : nil
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        sysctlbyname(name, nil, &size, nil, 0)
        guard size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        let result = sysctlbyname(name, &buffer, &size, nil, 0)
        guard result == 0 else { return nil }
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}
