import Darwin
import Foundation

public final class DashboardSampler: @unchecked Sendable {
    private var previousProcesses: [Int32: ProcessSample] = [:]
    private var previousApps: [String: AppIdentityRecord] = [:]
    private var previousCPU: host_cpu_load_info?
    private var previousSampleAt: UInt64?
    private let diskCache = DiskFootprintCache()
    private let lock = NSLock()

    public init() {}

    public func sample() -> DashboardSnapshot {
        lock.lock()
        defer { lock.unlock() }

        let now = DispatchTime.now().uptimeNanoseconds
        let gpuTimes = GPUMetrics.gpuTimeByPID()
        let processes = ProcessSampler.sampleProcesses(gpuTimes: gpuTimes)
        let grouped = AppIdentity.group(processes)
        let wall = previousSampleAt.map { now &- $0 } ?? 0

        let (system, cpuLoad) = SystemSampler.snapshot(previousCPU: previousCPU)

        var apps: [AppUsage] = grouped.filter { AppIdentity.isListedApp($0.bundlePath) }.map { record in
            let previous = previousApps[record.bundlePath]
            let cpuDelta = previous.map { SamplerMath.delta(record.cpuNs, $0.cpuNs) } ?? 0
            let gpuDelta = previous.map { SamplerMath.delta(record.gpuNs, $0.gpuNs) } ?? 0
            let readDelta = previous.map { SamplerMath.delta(record.diskReadBytes, $0.diskReadBytes) } ?? 0
            let writeDelta = previous.map { SamplerMath.delta(record.diskWriteBytes, $0.diskWriteBytes) } ?? 0
            let reportsGPU = record.gpuNs > 0 || (previous?.gpuNs ?? 0) > 0

            return AppUsage(
                name: record.name,
                bundlePath: record.bundlePath,
                cpuPercent: SamplerMath.cpuPercent(cpuDeltaNs: cpuDelta, wallDeltaNs: wall),
                gpuPercent: reportsGPU ? SamplerMath.gpuPercent(gpuDeltaNs: gpuDelta, wallDeltaNs: wall) : nil,
                ramBytes: record.ramBytes,
                diskBytes: diskCache.size(for: record.bundlePath),
                diskReadBytesPerSecond: SamplerMath.perSecond(delta: readDelta, wallDeltaNs: wall),
                diskWriteBytesPerSecond: SamplerMath.perSecond(delta: writeDelta, wallDeltaNs: wall),
                processCount: record.pids.count,
                pids: record.pids
            )
        }

        apps.sort {
            if $0.cpuPercent != $1.cpuPercent { return $0.cpuPercent > $1.cpuPercent }
            return $0.ramBytes > $1.ramBytes
        }

        previousProcesses = Dictionary(uniqueKeysWithValues: processes.map { ($0.pid, $0) })
        previousApps = Dictionary(uniqueKeysWithValues: grouped.map { ($0.bundlePath, $0) })
        previousCPU = cpuLoad
        previousSampleAt = now

        return DashboardSnapshot(system: system, apps: apps, sampledAt: Date())
    }

    public func installedApps(runningPaths: Set<String>) -> [InstalledApp] {
        AppControl.installedApps(runningPaths: runningPaths) { path in
            diskCache.size(for: path)
        }
    }
}
