# macOS Application Guide

ClipboardPrintr for macOS is a native Swift 6 / SwiftUI / AppKit menu bar application targeting **macOS 14.0 (Sonoma)+** as a Universal binary (`arm64` + `x86_64`).

## Project Structure

The existing macOS app remains at the repository root so Xcode, XcodeGen, and App Store Connect archives work without path churn:

- `ClipboardPrintr/` — App entry point, clipboard reader, smart classifier, HTML/CSS formatter, syntax highlighter, global Carbon hotkey (`RegisterEventHotKey`), menu bar popover, live print accessory view, AppIntents (Apple Shortcuts), macOS Services provider, URL scheme handler (`clipboardprintr://`), and App Sandbox entitlements.
- `ClipboardPrintrTests/` — Native XCTest suite covering classification, Markdown/JSON/table/HTML formatting, dark-mode ink saver, and URL automation.
- `project.yml` & `ClipboardPrintr.xcodeproj` — XcodeGen specification and generated project with two schemes:
  - `ClipboardPrintr` — Direct release & unit tests (`com.koftwentytwo.ClipboardPrintr`)
  - `ClipboardPrintr-AppStore` — Mac App Store distribution scheme (`App Sandbox` + `Hardened Runtime`)

## Packaging Script (`tools/mac-package.sh`)

```bash
# Run Swift unit tests
bash tools/mac-package.sh test

# Build Universal .app, .dmg, .zip, CycloneDX 1.6 SBOMs, and SHA256SUMS-macos
bash tools/mac-package.sh build 1.1.0

# Verify a Developer ID signed & notarized app bundle
bash tools/mac-package.sh verify /Applications/ClipboardPrintr.app 45BTJ8MVK9

# Update Homebrew Cask manifest from DMG SHA-256
bash tools/mac-package.sh homebrew-cask 1.1.0 <sha256>
```

## CI & Release Integration

- Every branch push runs `bash tools/mac-package.sh test` on `kof-macos-arm64` via `.gitea/workflows/checks.yaml`.
- Every protected `v*` tag runs `test` + `build` on `kof-macos-arm64` via `.gitea/workflows/release.yaml` and attaches the universal `.dmg`, `.zip`, CycloneDX `.cdx.json` SBOMs, and `SHA256SUMS-macos` directly to the Gitea tag release alongside the signed Windows artifacts.
