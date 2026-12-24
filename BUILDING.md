# Building ClipboardPrintr

ClipboardPrintr ships two native desktop applications from one repository:

- **Windows 11 x64:** .NET 10 + WinUI 3 (`KofTwentyTwo.AppKit`) + standalone CLI
- **macOS 14+ Universal (`arm64` + `x86_64`):** Swift 6 + SwiftUI + AppKit + WebKit + PDFKit

## Prerequisites

### Windows 11 x64

- Windows 10 19041+ or Windows 11 x64
- [.NET 10 SDK](https://dotnet.microsoft.com/) (pinned in [global.json](global.json) to `10.0.201` with `latestPatch` roll-forward)
- Windows App SDK / Visual Studio 2022+ Build Tools with Windows 10 SDK `10.0.19041.0`+
- PowerShell 7.4+ (`pwsh`)
- Access to the KofTwentyTwo NuGet feed configured in [nuget.config](nuget.config) (for `KofTwentyTwo.AppKit.*` packages)

### macOS 14+

- macOS 14.0 (Sonoma) or newer
- Xcode 16+
- Optional: [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) when editing [project.yml](project.yml)

## Building & Testing on Windows

### First-Time Lock File Generation

CI restores with `--locked-mode` (`RestorePackagesWithLockFile=true`). Before the first CI run after adding or updating NuGet packages, run on Windows:

```powershell
dotnet restore ClipboardPrintr.slnx -p:Platform=x64
```

Commit the generated `packages.lock.json` files under `src/` and `tests/`.

### Build, Format Check, Coverage, and Fuzz Tests

```powershell
dotnet restore ClipboardPrintr.slnx -p:Platform=x64 --locked-mode
dotnet build ClipboardPrintr.slnx -p:Platform=x64 -warnaserror --no-restore
dotnet build src/ClipboardPrintr/ClipboardPrintr.csproj -p:Platform=x64 -warnaserror --no-restore

$env:Platform = 'x64'
dotnet format ClipboardPrintr.slnx --verify-no-changes --severity warn --no-restore
Remove-Item Env:Platform

dotnet test tests/ClipboardPrintr.Core.Tests --no-build --settings coverage.runsettings --collect:"XPlat Code Coverage" --results-directory TestResults
dotnet test tests/ClipboardPrintr.Cli.Tests --no-build --settings coverage.runsettings --collect:"XPlat Code Coverage" --results-directory TestResults
pwsh -NoProfile -File ./tools/Assert-Coverage.ps1 -ResultsDirectory TestResults -Packages ClipboardPrintr.Core,clipboardprintr
dotnet test tests/ClipboardPrintr.Core.Tests --no-build --filter Category=Fuzz
```

### Run Locally on Windows

```powershell
dotnet run --project src/ClipboardPrintr/ClipboardPrintr.csproj -p:Platform=x64
# Or test the CLI:
echo "# Hello ClipboardPrintr" | dotnet run --project src/ClipboardPrintr.Cli/ClipboardPrintr.Cli.csproj -- format --style auto
```

### PowerShell Quality & Pester Tests

```powershell
pwsh -NoProfile -File ./tools/Test-SourceQuality.ps1
Invoke-Pester -Path tests/Assert-Coverage.Tests.ps1, tests/ReleaseSigning.Tests.ps1, tests/Distribution.Tests.ps1
```

## Building & Testing on macOS

### Run Unit Tests

```bash
bash tools/mac-package.sh test
```

### Build Universal Release Artifacts (`.app`, `.dmg`, `.zip`, SBOM, `SHA256SUMS-macos`)

```bash
bash tools/mac-package.sh build 1.1.0
```

Outputs are written to `out/macos/` (git-ignored).

### Verify a Developer ID Signed & Notarized App Bundle

```bash
bash tools/mac-package.sh verify /Applications/ClipboardPrintr.app 45BTJ8MVK9
```

### Regenerate the Xcode Project (Optional)

```bash
xcodegen generate
```
