# Spec: MacTik

## Objective

A native Mac utility named **MacTik** that shows live usage for local apps (Google Chrome, Cursor, and the rest), lists installed apps with uninstall, scans the Mac for large files, large folders and caches, and searches the machine.

**User:** the person sitting at this MacBook.  
**Success:** opening MacTik shows live rows with logo, name, CPU, GPU, RAM and disk; the first launch asks which folders MacTik may scan; the Scanner finds bulky items only in those folders and can trash them or empty caches; Search finds files in the allowed folders; the UI defaults to English and is available in the 10 most spoken languages.

## Tech Stack

- Swift 6 / SwiftUI, macOS 14+
- libproc (`proc_pid_rusage`) for CPU, RAM, disk I/O
- IORegistry `AGXDeviceUserClient` + `accumulatedGPUTime` for per-app GPU
- IORegistry `PerformanceStatistics["Device Utilization %"]` for machine GPU
- AppKit `NSWorkspace` for app icons
- Spotlight (`mdfind`) for device search

## Commands

```bash
swift test
./scripts/build-app.sh
open "dist/MacTik.app"
swift run AppMetricsDump
```

## Project Structure

```
Sources/AppMetrics/          sampling, grouping, scan, search, trash guards
Sources/MacAppDashboard/     SwiftUI app
Sources/AppMetricsDump/      CLI snapshot for verification
Tests/AppMetricsTests/       unit tests
scripts/build-app.sh         .app bundle
```

## Testing Strategy

- Unit tests for PID parsing, CPU/GPU percent, grouping, formatters, PathGuard, nested disk scan, and file search
- `swift test` offline
- Live dump + launched app to confirm Chrome/Cursor rows have icons and non-empty stats

## Boundaries

- Always: group helper processes under the parent app; trash only allowed paths; refresh without blocking the UI
- Ask first: shipping to the App Store, privileged helpers, background launch agents
- Never: send process or file data off the machine; require `sudo`; delete `/System`

## Success Criteria

- `swift test` passes
- The built `MacTik.app` launches with its logo and name
- Each visible usage row shows CPU %, GPU %, RAM and disk
- Applications can be stopped or uninstalled (bundle + leftovers) after confirmation
- First launch shows the permission list and a folder checklist; later scans walk only the checked folders
- Scanner shows overall and per-task progress bars, live results, large files, large folders and caches, with trash and empty-cache actions
- Search finds files in the allowed folders
- Default language is English; language switch for the 10 most spoken languages, fullscreen button, menu bar widget

## Out of Scope

VERIM AI product stats, Screen Time hours, remote monitoring.
