# MacTik

MacTik is an open-source macOS utility for live app usage, uninstall, disk scanning, cache cleanup, and file search.

It runs locally. Process and file data stay on the Mac.

## Preview

### Usage

![MacTik Usage screen](docs/usage.png)

### Applications

![MacTik Applications screen](docs/applications.png)

### Scanner

![MacTik Scanner screen](docs/scanner.png)

### Search

![MacTik Search screen](docs/search.png)

### Settings

![MacTik Settings screen](docs/settings.png)

## Features

- Live Usage list with logo, name, CPU, GPU, RAM, and disk
- Menu bar widget with CPU, GPU, RAM, and SSD
- Stop a running app
- Installed apps list with uninstall, including leftover support files
- First-launch permission list and folder checklist
- Scanner for large files, large folders, and caches, with progress bars
- Search limited to the folders you allowed
- Trash and empty-cache actions
- English by default, plus 中文, हिन्दी, Español, Français, العربية, বাংলা, Português, Русский, اردو
- Full screen

## Requirements

- macOS 14 or later
- The bundled `dist/MacTik.app` is built for Apple Silicon (arm64)
- To build from source: Xcode Command Line Tools and Swift 6

## Install the bundled build

1. Download or clone this repository.
2. Open `dist/MacTik.app`, or unzip `dist/MacTik-1.1-macos-arm64.zip`.
3. If macOS blocks the app because it is ad-hoc signed, right-click `MacTik.app` and choose **Open**.

On first launch, MacTik lists the permissions it needs and lets you check the folders it may scan. Scanner and Search walk only those folders.

## Build from source

```bash
swift test
./scripts/build-app.sh
open "dist/MacTik.app"
```

The build script writes `dist/MacTik.app`.

## Permissions

MacTik asks only for the folders you check:

- Desktop, Documents, Downloads, Pictures, Movies, Music
- Caches
- Applications
- Shared

Finder access is used only when you empty the Trash. Full Disk Access is optional.

## Privacy

MacTik does not send process or file data off the machine. It does not require `sudo`. It does not delete `/System`.

## Project layout

```
Sources/AppMetrics/          sampling, grouping, scan, search, trash guards
Sources/MacAppDashboard/     SwiftUI app
Sources/AppMetricsDump/      CLI snapshot
Tests/AppMetricsTests/       unit tests
scripts/build-app.sh         .app bundle
dist/MacTik.app              Apple Silicon build
dist/MacTik-1.1-macos-arm64.zip  Same build, zipped
```

## License

MIT. See [LICENSE](LICENSE).

---

# MacTik (français)

MacTik est un utilitaire macOS open source : usage des apps en direct, désinstallation, scan disque, nettoyage des caches et recherche de fichiers.

Tout reste sur le Mac.

Aperçu : Usage, Applications, Scanner, Search, Settings dans `docs/`.

Le build Apple Silicon est dans `dist/MacTik.app`. Au premier lancement, coche les dossiers que MacTik peut parcourir. Le scan et la recherche restent dans ces dossiers.

Pour compiler :

```bash
swift test
./scripts/build-app.sh
open "dist/MacTik.app"
```

Licence MIT.
