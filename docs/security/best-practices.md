# OpenSSF Best Practices Evidence

This document records the engineering controls implemented by `KofTwentyTwo/ClipboardPrintr` toward OpenSSF Best Practices compliance.

## Change Control & Source Integrity

- Canonical public Git repository on Gitea (`https://git.kof22.com/KofTwentyTwo/ClipboardPrintr`) with a read-only GitHub mirror.
- Cryptographically signed commits (`-S`) with DCO sign-off (`-s`) and Conventional Commits (`CONTRIBUTING.md`).
- Protected `main` branch and protected `v*` release tags verified for `main` ancestry prior to signing.

## Build, Dependency, and Static Analysis Controls

- Reproducible locked NuGet restores (`RestorePackagesWithLockFile=true`, `RestoreLockedMode=true`) and central package management (`Directory.Packages.props`).
- Zero-warning builds (`-warnaserror`) with `Meziantou.Analyzer`, `.editorconfig`, `dotnet format --verify-no-changes`, `PSScriptAnalyzer 1.25.0`, `yamllint`, `markdownlint-cli2`, and `tools/Test-SourceQuality.ps1`.
- Automated CodeQL (`csharp-security-extended`) with fail-closed SARIF verification (`tools/Test-CodeQL.ps1`) and `gitleaks` secret scanning on every push and weekly schedule.

## Testing & Supply-Chain Security

- 100% line coverage gate on `ClipboardPrintr.Core` and `ClipboardPrintr.Cli` (`tools/Assert-Coverage.ps1`) plus native macOS XCTest suite (`tools/mac-package.sh test`).
- Deterministic 3,000-input fuzz suite (`Category=Fuzz`, see [fuzzing.md](fuzzing.md)).
- Trust-isolated 4-phase Windows signing and release pipeline with Azure Artifact Signing, CycloneDX 1.6 SBOMs, Sigstore Cosign SLSA + SBOM attestations, and `SHA256SUMS` manifests.
