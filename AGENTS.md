# AGENTS.md

Operational guide for contributors and coding agents working in `KofTwentyTwo/ClipboardPrintr`.

## Repository Role & Remotes

- **Canonical forge:** `https://git.kof22.com/KofTwentyTwo/ClipboardPrintr` — all issues, pull requests, CI/CD, and signed releases live on Gitea.
- **GitHub mirror:** `https://github.com/KofTwentyTwo/ClipboardPrintr` — read-only mirror; never push directly to GitHub or open PRs there.
- **Protected branches & tags:** Never push directly to `main`, never force-push shared history, and never create or push live `v*` release tags unless explicitly instructed. Always work on a feature branch and open a PR into `main`.

## Layout

- `ClipboardPrintr/`, `ClipboardPrintrTests/`, `project.yml`, `ClipboardPrintr.xcodeproj` — Native macOS Swift 6 / SwiftUI / AppKit application (kept at root to preserve Xcode & Mac App Store continuity).
- `src/ClipboardPrintr.Core/` — Platform-agnostic .NET 10 formatting, classification, syntax highlighting, `clipboardprintr://` automation parser, and two-channel SemVer/checksum verification core (held to **100% line coverage**).
- `src/ClipboardPrintr.Cli/` — Single-file self-contained `clipboardprintr` CLI (`inspect`, `format`, `--version`) held to **100% line coverage**.
- `src/ClipboardPrintr/` — Thin WinUI 3 / `KofTwentyTwo.AppKit` Windows 11 desktop shell (WebView2 live preview & print/PDF bridge, `H.NotifyIcon.WinUI` system tray, Win32 global hotkey, startup & URI protocol registration, Velopack Gitea auto-updater).
- `tests/` — xUnit test suites (`ClipboardPrintr.Core.Tests` including 3,000-input `Category=Fuzz` tests, `ClipboardPrintr.Cli.Tests`) and Pester 5.7.1 tooling tests (`*.Tests.ps1`).
- `tools/` — PowerShell 7.4+ quality, coverage, signing, SBOM, Cosign attestation, distribution manifest, and 4-phase release scripts plus `mac-package.sh`.
- `bucket/` — Self-hosted Scoop bucket manifests (`clipboardprintr.json`, `clipboardprintr-cli.json`).
- `packaging/homebrew/` — Homebrew Cask manifest (`clipboardprintr.rb`).

## Release Channels (Strictly Two)

- **`dev`:** Prerelease SemVer tags (`vX.Y.Z-<pre>`) -> `clipboardprintr-dev`, `releases.dev.json`, `prerelease: true`.
- **`stable`:** Final SemVer tags (`vX.Y.Z`) -> `clipboardprintr`, `releases.stable.json`, `prerelease: false`, plus automated Scoop bucket PR.
- Never add `nightly` or `staging` channels.

## Coding Standards (Enforced in CI)

- **C# (`.editorconfig` + `tools/Test-SourceQuality.ps1` + `Meziantou.Analyzer`):**
  - 3-space indentation, Allman braces, LF endings, final newline, no trailing whitespace.
  - No space after control keywords (`if(...)`, `for(...)`, `foreach(...)`, `while(...)`, `switch(...)`, `catch(...)`).
  - **Three blank lines** between sibling members inside a type.
  - XML `<summary>` (or `<inheritdoc />`) on **every** declaration (public and private) with no blank line between doc comment and member.
  - One type per file (`MA0048`), explicit `StringComparison`, `CultureInfo.InvariantCulture`, bounded Regex timeouts.
  - Every `TODO`/`FIXME` must cite a real issue number: `TODO(#123)`.
- **PowerShell (`PSScriptAnalyzerSettings.psd1` + `tools/Test-SourceQuality.ps1`):**
  - `#Requires -Version 7.4`, `Set-StrictMode -Version Latest`, `$ErrorActionPreference = 'Stop'`.
  - 3-space indentation, Allman braces, comment-based `.SYNOPSIS` on every function, no aliases, no `Write-Host`.
- **Swift (macOS):** Swift 6 strict concurrency, zero warnings, full sandbox compatibility.
- **Commits:** Conventional Commits + GPG/SSH signature (`-S`) + DCO sign-off (`-s`).

## Local Verification Commands

### macOS

```bash
bash -n tools/mac-package.sh
bash tools/mac-package.sh test
bash tools/mac-package.sh build
```

### Windows

```powershell
dotnet restore ClipboardPrintr.slnx -p:Platform=x64 --locked-mode
dotnet build ClipboardPrintr.slnx -p:Platform=x64 -warnaserror --no-restore
dotnet format ClipboardPrintr.slnx --verify-no-changes --severity warn --no-restore
dotnet test tests/ClipboardPrintr.Core.Tests --no-build --settings coverage.runsettings --collect:"XPlat Code Coverage" --results-directory TestResults
dotnet test tests/ClipboardPrintr.Cli.Tests --no-build --settings coverage.runsettings --collect:"XPlat Code Coverage" --results-directory TestResults
pwsh -NoProfile -File ./tools/Assert-Coverage.ps1 -ResultsDirectory TestResults -Packages ClipboardPrintr.Core,clipboardprintr
dotnet test tests/ClipboardPrintr.Core.Tests --no-build --filter Category=Fuzz
pwsh -NoProfile -File ./tools/Test-SourceQuality.ps1
```

### Linters (Any Platform)

```bash
yamllint .gitea/workflows/*.yaml .gitea/ISSUE_TEMPLATE/*.yml
markdownlint-cli2 '**/*.md'
gitleaks git . --redact
```
