import Foundation

public enum Formatters {
    public static func percent(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.1f%%", value)
    }

    public static func bytes(_ value: UInt64) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var size = Double(value)
        var unit = 0
        while size >= 1024, unit < units.count - 1 {
            size /= 1024
            unit += 1
        }
        if unit == 0 {
            return "\(value) B"
        }
        return String(format: size >= 10 ? "%.0f %@" : "%.1f %@", size, units[unit])
    }

    public static func bytesPerSecond(_ value: Double) -> String {
        bytes(UInt64(max(0, value.rounded()))) + "/s"
    }
}
