import AppMetrics
import Foundation

let sampler = DashboardSampler()
_ = sampler.sample()
Thread.sleep(forTimeInterval: 1.0)
_ = sampler.sample()
Thread.sleep(forTimeInterval: 2.5)
let snapshot = sampler.sample()

print("machine\t\(snapshot.system.machineName)")
print("chip\t\(snapshot.system.chipName)")
print("cpu\t\(Formatters.percent(snapshot.system.cpuPercent))")
print("gpu\t\(Formatters.percent(snapshot.system.gpuPercent))")
print("ram\t\(Formatters.bytes(snapshot.system.ramUsedBytes)) / \(Formatters.bytes(snapshot.system.ramTotalBytes))")
print("disk\t\(Formatters.bytes(snapshot.system.diskUsedBytes)) / \(Formatters.bytes(snapshot.system.diskTotalBytes))")
print("apps\t\(snapshot.apps.count)")
print("name\tcpu\tgpu\tram\tdisk\tio\tbundle")
for app in snapshot.apps.prefix(20) {
    let io = app.diskReadBytesPerSecond + app.diskWriteBytesPerSecond
    print("\(app.name)\t\(Formatters.percent(app.cpuPercent))\t\(Formatters.percent(app.gpuPercent))\t\(Formatters.bytes(app.ramBytes))\t\(Formatters.bytes(app.diskBytes))\t\(Formatters.bytesPerSecond(io))\t\(app.bundlePath)")
}

let names = Set(snapshot.apps.map(\.name))
if names.contains("Google Chrome") {
    fputs("found Google Chrome\n", stderr)
}
if names.contains("Cursor") {
    fputs("found Cursor\n", stderr)
}
