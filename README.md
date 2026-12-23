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
- Scanner that analyzes first, then cleans by tier: safe caches, app caches, simulators, and inactive project artifacts
- Cleaning stays a simulation until you confirm a tier; unsafe paths are refused, then Verify checks the result
- Search limited to the folders you allowed
- Trash for large files and folders, after confirmation
- English by default, plus 中文, हिन्दी, Español, Français, العربية, বাংলা, Português, Русский, اردو
- Full screen

## Requirements

- macOS 14 or later
- The bundled `dist/MacTik.app` is built for Apple Silicon (arm64)
- To build from source: Xcode Command Line Tools and Swift 6

## Install the bundled build

MacTik is distributed outside the Mac App Store: Developer ID signature, Apple notarization, then download from GitHub.

1. Download `dist/MacTik-1.1-macos-arm64.zip` from this repository.
2. Unzip it and move `MacTik.app` to Applications.
3. Open MacTik. A notarized build opens with a normal double-click.

Until a notarized zip is published, macOS may still treat the current bundle as ad-hoc signed. In that case, right-click `MacTik.app` and choose **Open**.

On first launch, MacTik lists the permissions it needs and lets you check the folders it may scan. Scanner and Search walk only those folders.

## Build from source

```bash
swift test
./scripts/build-app.sh
open "dist/MacTik.app"
```

The build script writes `dist/MacTik.app`. If a **Developer ID Application** certificate is in the keychain, the app is signed with Hardened Runtime. Otherwise it is signed ad-hoc for local use.

## Notarize for GitHub

A public download needs a paid Apple Developer Program membership, a Developer ID Application certificate, and notary credentials.

```bash
# one-time: store Apple notary credentials in the keychain
xcrun notarytool store-credentials mactik-notary \
  --apple-id "YOUR_APPLE_ID" \
  --team-id "YOUR_TEAM_ID" \
  --password "APP_SPECIFIC_PASSWORD"

./scripts/release.sh
```

`scripts/release.sh` runs the tests, signs the app, submits it to Apple, staples the ticket, and writes `dist/MacTik-1.1-macos-arm64.zip`.

Optional environment variables:

- `MACTIK_SIGN_IDENTITY` — exact `Developer ID Application: …` name
- `MACTIK_NOTARY_PROFILE` — keychain profile, default `mactik-notary`
- `APPLE_ID`, `APPLE_TEAM_ID`, `APPLE_APP_SPECIFIC_PASSWORD` — notary login without a stored profile
- `MACTIK_NOTARY_KEY`, `MACTIK_NOTARY_KEY_ID`, `MACTIK_NOTARY_ISSUER` — App Store Connect API key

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
scripts/sign-app.sh          Developer ID or ad-hoc signature
scripts/notarize.sh          Apple notarization + staple
scripts/release.sh           test, build, notarize, zip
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

MacTik se distribue hors Mac App Store : signature Developer ID, notarisation Apple, puis téléchargement depuis GitHub.

Le build Apple Silicon est dans `dist/MacTik.app`. Au premier lancement, coche les dossiers que MacTik peut parcourir. Le scan et la recherche restent dans ces dossiers.

Pour compiler :

```bash
swift test
./scripts/build-app.sh
open "dist/MacTik.app"
```

Pour notariser une version publique :

```bash
./scripts/release.sh
```

Licence MIT.
