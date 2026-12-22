# KofTwentyTwo Cross-Platform Desktop Release Standard

This document reconciles the release architectures of **Unda22** and **PerfectCup.Windows** into a single reusable KofTwentyTwo standard for cross-platform Windows + macOS desktop applications, starting with **ClipboardPrintr**.

## Design Principles

1. **Canonical Forge & Read-Only Mirror:** All development, PRs, CI/CD, signed releases, auto-update feeds, and Scoop buckets live on Gitea (`https://git.kof22.com/KofTwentyTwo/<Repo>`). GitHub (`https://github.com/KofTwentyTwo/<Repo>`) is strictly a read-only push mirror.
2. **Strictly Two Release Channels (`dev` and `stable`):**
   - `vX.Y.Z` -> **`stable`** (production, `<id>`, `releases.stable.json`, `prerelease: false`, triggers package manager manifest PRs).
   - `vX.Y.Z-<pre>` (e.g. `-alpha.1`, `-beta.1`, `-rc.1`) -> **`dev`** (prerelease, `<id>-dev`, `releases.dev.json`, `prerelease: true`, isolated app data and update feed).
   - **No `nightly` and no `staging` channels.** Keeping two channels eliminates duplicate signing/testing surfaces while letting dev and stable builds coexist side by side.
3. **One Repository, Native Apps on Each OS:**
   - **Windows 11 x64:** .NET 10 + WinUI 3 (`KofTwentyTwo.AppKit`) + single-file CLI + shared `*.Core` library held to **100% line coverage** and deterministic parser fuzzing (`Category=Fuzz`).
   - **macOS 14+ Universal (`arm64` + `x86_64`):** Native Swift 6 / SwiftUI / AppKit app built via `xcodebuild`, inspected for system-only dylib linkage, packaged into `.dmg` + `.zip` + CycloneDX SBOM, and compatible with both direct Developer ID distribution / Homebrew Cask and the Mac App Store.
4. **Scripts Live in `tools/`:** Never place PowerShell or shell release scripts in `build/` (which conflicts with Xcode `-derivedDataPath build` and common `.gitignore` patterns). Every repo uses `tools/` for `Test-SourceQuality.ps1`, `Test-CodeQL.ps1`, `Assert-Coverage.ps1`, `Assert-ReleaseSigning.ps1`, `New-ReleaseInventory.ps1`, `New-DistributionManifests.ps1`, `ReleaseAttestation.psm1`, `Invoke-Release.ps1`, `ReleaseChannels.json`, and `mac-package.sh`.

## Windows 4-Phase Release Pipeline

Combining `Unda22`'s trust-separated 4-job pipeline with `PerfectCup.Windows`'s CLI, Scoop, and Chocolatey automation:

| Phase | Runner / Isolation | Credentials Present | Responsibilities |
| --- | --- | --- | --- |
| **1. Build** | `kof-windows-amd64` | Job token (`contents: read`) | Validate SemVer tag & `main` ancestry; locked restore; Release zero-warning build; `dotnet format --verify-no-changes`; 100% Core + CLI coverage; 3,000-input fuzz suite; source quality check; publish unpackaged WinUI app + single-file CLI; export content-addressed `application.zip` SHA-256 digest. |
| **2. Verify** | `kof-windows-amd64` (fresh workspace) | Job token (`contents: read`) | Verify `application.zip` SHA-256 digest; assert compiled XAML (`.xbf`) and `.pri` resources exist; smoke-test the staged CLI binary; export `verified` digest. |
| **3. Prepare + Sign** | `kof-windows-amd64` (fresh workspace) | **Prepare:** none; **Sign:** Azure Artifact Signing SP (`EnvironmentCredential` only) | **Prepare:** download checksum-verified Cosign `3.1.6`, `Microsoft.ArtifactSigning.Client` `1.0.151`, and Velopack `1.2.161` *before* secrets enter. **Sign:** sign strictly owned binaries (preserving Microsoft/third-party signatures); pack signed `Setup.exe`, per-user `.msi`, `Portable.zip`, full `.nupkg`, `releases.<channel>.json`, and CLI ZIP; emit CycloneDX 1.6 SBOM per artifact, `THIRD-PARTY-NOTICES.txt`, and `.build.json`; seal in-toto v1 SLSA provenance + CycloneDX Cosign bundles with an ephemeral keypair; export `distribution.zip` digest + `cosign.pub` SHA-256 fingerprint. |
| **4. Publish** | `kof-windows-amd64` (fresh workspace) | Job token (`contents: write`, `pull-requests: write`) — **zero Azure credentials** | Verify `distribution.zip` digest; verify every Authenticode signature against `ARTIFACT_SIGNING_SUBJECT` with `signtool verify /pa /all /v`; verify all Cosign bundles against the pinned `fingerprint`; write `SHA256SUMS`; create a **draft** Gitea release; upload all assets + `SHA256SUMS`; publish release; run anonymous `HEAD` download probe; on **`stable`** tags, emit Scoop + Chocolatey manifests and open a PR updating `bucket/*.json` on `main`. |

## macOS Release Pipeline

Runs on `kof-macos-arm64` via the shared `KofTwentyTwo/ci-workflows/.gitea/workflows/macos.yaml`:

1. Syntax-check `tools/mac-package.sh` and run `bash tools/mac-package.sh test`.
2. Build Universal (`arm64` + `x86_64`) Release `.app`, inspect `Info.plist`, binary slices, and `otool -L` system-only linkage.
3. Produce `ClipboardPrintr-<version>-macos-universal.dmg`, `.zip`, CycloneDX 1.6 `.cdx.json` SBOMs, and `SHA256SUMS-macos`, attaching them to the same `v*` Gitea tag release.
4. For Developer ID distribution, run `bash tools/mac-package.sh verify /abs/path/ClipboardPrintr.app <TEAM_ID>` to assert `codesign --verify --deep --strict`, hardened runtime, `xcrun stapler validate`, and `spctl --assess`.
5. For Homebrew Cask updates, run `bash tools/mac-package.sh homebrew-cask <version> <dmg-sha256>` and sync `packaging/homebrew/clipboardprintr.rb` to `KofTwentyTwo/homebrew-tap`.

## Shared Workflow Reuse (`KofTwentyTwo/ci-workflows`)

The generalized `KofTwentyTwo/ci-workflows/.gitea/workflows/release-windows.yaml` accepts `inputs.repository` (defaulting to `KofTwentyTwo/Unda22` for backwards compatibility), enforces `startsWith(github.repository, 'KofTwentyTwo/')`, and passes both `UNDA_*` and generic `RELEASE_*` environment variables so `Unda22`, `ClipboardPrintr`, `PerfectCup.Windows`, and future KofTwentyTwo apps share one audited release pipeline.
