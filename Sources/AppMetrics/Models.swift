import Foundation

public struct ProcessSample: Sendable, Equatable {
    public var pid: Int32
    public var name: String
    public var executablePath: String
    public var cpuNs: UInt64
    public var ramBytes: UInt64
    public var diskReadBytes: UInt64
    public var diskWriteBytes: UInt64
    public var gpuNs: UInt64

    public init(
        pid: Int32,
        name: String,
        executablePath: String,
        cpuNs: UInt64,
        ramBytes: UInt64,
        diskReadBytes: UInt64,
        diskWriteBytes: UInt64,
        gpuNs: UInt64
    ) {
        self.pid = pid
        self.name = name
        self.executablePath = executablePath
        self.cpuNs = cpuNs
        self.ramBytes = ramBytes
        self.diskReadBytes = diskReadBytes
        self.diskWriteBytes = diskWriteBytes
        self.gpuNs = gpuNs
    }
}

public struct AppIdentityRecord: Sendable, Equatable {
    public var name: String
    public var bundlePath: String
    public var pids: [Int32]
    public var cpuNs: UInt64
    public var ramBytes: UInt64
    public var diskReadBytes: UInt64
    public var diskWriteBytes: UInt64
    public var gpuNs: UInt64
}

public struct AppUsage: Identifiable, Sendable, Equatable {
    public var id: String { bundlePath }
    public var name: String
    public var bundlePath: String
    public var cpuPercent: Double
    public var gpuPercent: Double?
    public var ramBytes: UInt64
    public var diskBytes: UInt64
    public var diskReadBytesPerSecond: Double
    public var diskWriteBytesPerSecond: Double
    public var processCount: Int
    public var pids: [Int32]

    public init(
        name: String,
        bundlePath: String,
        cpuPercent: Double,
        gpuPercent: Double?,
        ramBytes: UInt64,
        diskBytes: UInt64,
        diskReadBytesPerSecond: Double,
        diskWriteBytesPerSecond: Double,
        processCount: Int,
        pids: [Int32] = []
    ) {
        self.name = name
        self.bundlePath = bundlePath
        self.cpuPercent = cpuPercent
        self.gpuPercent = gpuPercent
        self.ramBytes = ramBytes
        self.diskBytes = diskBytes
        self.diskReadBytesPerSecond = diskReadBytesPerSecond
        self.diskWriteBytesPerSecond = diskWriteBytesPerSecond
        self.processCount = processCount
        self.pids = pids
    }
}

public struct InstalledApp: Identifiable, Sendable, Equatable {
    public var id: String { bundlePath }
    public var name: String
    public var bundlePath: String
    public var diskBytes: UInt64
    public var isRunning: Bool
    public var canUninstall: Bool

    public init(name: String, bundlePath: String, diskBytes: UInt64, isRunning: Bool, canUninstall: Bool) {
        self.name = name
        self.bundlePath = bundlePath
        self.diskBytes = diskBytes
        self.isRunning = isRunning
        self.canUninstall = canUninstall
    }
}

public struct SystemUsage: Sendable, Equatable {
    public var cpuPercent: Double
    public var gpuPercent: Double?
    public var ramUsedBytes: UInt64
    public var ramTotalBytes: UInt64
    public var diskUsedBytes: UInt64
    public var diskTotalBytes: UInt64
    public var machineName: String
    public var chipName: String

    public init(
        cpuPercent: Double,
        gpuPercent: Double?,
        ramUsedBytes: UInt64,
        ramTotalBytes: UInt64,
        diskUsedBytes: UInt64,
        diskTotalBytes: UInt64,
        machineName: String,
        chipName: String
    ) {
        self.cpuPercent = cpuPercent
        self.gpuPercent = gpuPercent
        self.ramUsedBytes = ramUsedBytes
        self.ramTotalBytes = ramTotalBytes
        self.diskUsedBytes = diskUsedBytes
        self.diskTotalBytes = diskTotalBytes
        self.machineName = machineName
        self.chipName = chipName
    }
}

public struct DashboardSnapshot: Sendable, Equatable {
    public var system: SystemUsage
    public var apps: [AppUsage]
    public var sampledAt: Date

    public init(system: SystemUsage, apps: [AppUsage], sampledAt: Date) {
        self.system = system
        self.apps = apps
        self.sampledAt = sampledAt
    }
}
