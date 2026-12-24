# ClipboardPrintr

A fast, privacy-first desktop utility for **Windows 11** and **macOS** that smart-formats and prints whatever is on your clipboard — plain text, Markdown, source code, JSON, TSV/CSV tables, HTML/rich text, images, PDFs, or files — with a single shortcut, system tray / menu bar popover, URI command, or CLI pipe.

- **Canonical Repository:** [git.kof22.com/KofTwentyTwo/ClipboardPrintr](https://git.kof22.com/KofTwentyTwo/ClipboardPrintr)
- **Read-Only Mirror:** [github.com/KofTwentyTwo/ClipboardPrintr](https://github.com/KofTwentyTwo/ClipboardPrintr)
- **Privacy Policy:** [PRIVACY.md](PRIVACY.md) — 100% local on your machine, zero telemetry.

## Channels

ClipboardPrintr publishes on **two channels only** (no `nightly` and no `staging`):

| Channel | Tag Pattern | Windows App ID | Auto-Update Feed |
| --- | --- | --- | --- |
| **stable** (production) | `vX.Y.Z` | `clipboardprintr` | `releases.stable.json` |
| **dev** (prerelease) | `vX.Y.Z-alpha.N`, `vX.Y.Z-beta.N`, `vX.Y.Z-rc.N` | `clipboardprintr-dev` | `releases.dev.json` |

Dev and stable builds isolate their settings, logs, and Velopack installation roots so you can run them side by side.

## Install

### Windows 11 (x64)

Download from [Gitea Releases](https://git.kof22.com/KofTwentyTwo/ClipboardPrintr/releases):

- **Recommended installer (auto-updating):** `clipboardprintr-stable-Setup.exe` (Authenticode signed with Azure Artifact Signing, per-user Velopack installer).
- **Enterprise / MSI per-user install:** `clipboardprintr-stable.msi`.
- **Portable desktop archive:** `clipboardprintr-stable-Portable.zip`.
- **Standalone CLI archive:** `clipboardprintr-cli-win-x64-<version>.zip`.

#### Scoop (Self-Hosted Gitea Bucket)

```powershell
scoop bucket add clipboardprintr https://git.kof22.com/KofTwentyTwo/ClipboardPrintr.git
scoop install clipboardprintr/clipboardprintr
# Or the standalone command-line formatter:
scoop install clipboardprintr/clipboardprintr-cli
```

#### Chocolatey

Stable releases generate verified `.nuspec` and `chocolateyinstall.ps1` manifests from the signed release ZIP bytes. See [docs/distribution.md](docs/distribution.md) for packing and installing via Chocolatey.

### macOS 14+ (Universal: Apple Silicon & Intel)

- **Direct download:** Download `ClipboardPrintr-<version>-macos-universal.dmg` (or `.zip`) from [Gitea Releases](https://git.kof22.com/KofTwentyTwo/ClipboardPrintr/releases) and drag **ClipboardPrintr.app** into `/Applications`.
- **Homebrew Cask:** Install from the KofTwentyTwo tap (manifest maintained in [packaging/homebrew/clipboardprintr.rb](packaging/homebrew/clipboardprintr.rb)):

```bash
brew tap KofTwentyTwo/tap https://git.kof22.com/KofTwentyTwo/homebrew-tap.git
brew install --cask KofTwentyTwo/tap/clipboardprintr
```

- **Mac App Store:** Built from the `ClipboardPrintr-AppStore` Xcode scheme with App Sandbox and Hardened Runtime enabled.

### Verify Your Download

Every release publishes `SHA256SUMS` (Windows) and `SHA256SUMS-macos` (macOS), CycloneDX 1.6 SBOMs (`.cdx.json`), and Sigstore Cosign SLSA + SBOM attestations (`.sigstore.json` + `cosign.pub`).

```powershell
# Windows checksum and Authenticode signature verification
Get-FileHash .\clipboardprintr-stable-Setup.exe -Algorithm SHA256
Get-AuthenticodeSignature .\clipboardprintr-stable-Setup.exe | Format-List Status, SignerCertificate, TimeStamperCertificate
```

```bash
# macOS checksum verification
shasum -a 256 -c SHA256SUMS-macos
```

## Features

- **Global Shortcut:** `Ctrl+Shift+P` on Windows (Win32 `RegisterHotKey`) and `⇧⌘P` on macOS (Carbon `RegisterEventHotKey`) — no administrator or Accessibility privileges required.
- **Smart Content Classification & Formatting**
  - **Plain Text & Prose:** Editorial serif, clean sans-serif, code/monospace, or raw plain text styles with balanced margins and typography.
  - **Markdown:** Headings, bold/italic, inline code, links, lists, blockquotes, pipe tables, and syntax-highlighted fenced code blocks.
  - **Source Code & JSON:** Auto-detects C#, Swift, Python, JavaScript/TypeScript, SQL, Shell, Rust, Go, HTML/XML, and JSON (with automatic pretty-printing), syntax highlighting, and optional line numbers.
  - **Tables (TSV/CSV):** Converts spreadsheet copies into cleanly bordered tables with shaded headers.
  - **HTML / Dark-Mode Ink Saver:** Normalizes light-on-dark web/IDE clips into crisp dark ink for paper printing.
  - **Images, PDFs, & Files:** Drag-and-drop onto the window/popover, `Open File…`, automatic landscape orientation for wide images, Fit/Fill/Actual Size scaling, and native PDF printing / export.
- **URL Automation (`clipboardprintr://`):**
  - `clipboardprintr://print` — open print dialog with current clipboard
  - `clipboardprintr://print?direct=true` — print immediately to default printer
  - `clipboardprintr://print?style=code&margins=narrow&linenumbers=true` — override formatting options
  - `clipboardprintr://print?text=Hello%20World&title=Note` — print inline text
  - `clipboardprintr://settings` — open Settings
- **Cross-Platform CLI (`clipboardprintr`):** Inspect content classification (`inspect`) or render print-ready HTML (`format`) from files or `stdin` directly in scripts and pipelines.

## Documentation

- [BUILDING.md](BUILDING.md) — Building and testing Windows (.NET 10 / WinUI 3) and macOS (Xcode / Swift 6)
- [CONTRIBUTING.md](CONTRIBUTING.md) — Branching, signed commits, DCO, and coding standards
- [SECURITY.md](SECURITY.md) — Vulnerability reporting and security architecture
- [docs/Standard-cross-platform-release.md](docs/Standard-cross-platform-release.md) — Unified KofTwentyTwo cross-platform desktop release standard
- [docs/Windows-delivery.md](docs/Windows-delivery.md) — Windows packaging, Velopack channels, and update verification
- [docs/release-signing.md](docs/release-signing.md) — Azure Artifact Signing & Sigstore Cosign verification model
- [docs/distribution.md](docs/distribution.md) — Scoop, Chocolatey, Homebrew Cask, and Mac App Store publishing
- [docs/Mac-app.md](docs/Mac-app.md) — macOS build, universal DMG packaging, notarization verification, and App Store workflow

## License

MIT — see [LICENSE](LICENSE).
