import Darwin
import Foundation

enum ProcessSampler {
    static func listPIDs() -> [Int32] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        var pids = [Int32](repeating: 0, count: Int(count) + 32)
        let written = pids.withUnsafeMutableBufferPointer { buffer in
            proc_listallpids(buffer.baseAddress, Int32(buffer.count * MemoryLayout<Int32>.stride))
        }
        guard written > 0 else { return [] }
        return Array(pids.prefix(Int(written))).filter { $0 > 0 }
    }

    static func path(for pid: Int32) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    static func name(for pid: Int32) -> String {
        var buffer = [CChar](repeating: 0, count: 256)
        let length = proc_name(pid, &buffer, UInt32(buffer.count))
        if length > 0 {
            return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        }
        return "pid \(pid)"
    }

    static func rusage(for pid: Int32) -> rusage_info_v4? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { rebound in
                proc_pid_rusage(pid, RUSAGE_INFO_V4, rebound)
            }
        }
        return result == 0 ? info : nil
    }

    static func sampleProcesses(gpuTimes: [Int32: UInt64]) -> [ProcessSample] {
        listPIDs().compactMap { pid in
            guard let path = path(for: pid), let usage = rusage(for: pid) else { return nil }
            return ProcessSample(
                pid: pid,
                name: name(for: pid),
                executablePath: path,
                cpuNs: usage.ri_user_time + usage.ri_system_time,
                ramBytes: usage.ri_phys_footprint > 0 ? usage.ri_phys_footprint : usage.ri_resident_size,
                diskReadBytes: usage.ri_diskio_bytesread,
                diskWriteBytes: usage.ri_diskio_byteswritten,
                gpuNs: gpuTimes[pid] ?? 0
            )
        }
    }
}
