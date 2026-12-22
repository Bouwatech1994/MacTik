import Foundation

public enum SamplerMath {
    public static func cpuPercent(cpuDeltaNs: UInt64, wallDeltaNs: UInt64) -> Double {
        guard wallDeltaNs > 0 else { return 0 }
        return (Double(cpuDeltaNs) / Double(wallDeltaNs)) * 100
    }

    public static func gpuPercent(gpuDeltaNs: UInt64, wallDeltaNs: UInt64) -> Double {
        guard wallDeltaNs > 0 else { return 0 }
        return (Double(gpuDeltaNs) / Double(wallDeltaNs)) * 100
    }

    public static func perSecond(delta: UInt64, wallDeltaNs: UInt64) -> Double {
        guard wallDeltaNs > 0 else { return 0 }
        return Double(delta) / (Double(wallDeltaNs) / 1_000_000_000)
    }

    public static func delta(_ current: UInt64, _ previous: UInt64) -> UInt64 {
        current >= previous ? current - previous : 0
    }
}
