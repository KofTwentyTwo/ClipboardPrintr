# Windows Delivery & Auto-Update Architecture

## Artifacts Published per Windows Release

Every protected `v*` tag release publishes the following signed and verified assets on Gitea for channel `<ch>` (`dev` or `stable`) and app ID `<id>` (`clipboardprintr-dev` or `clipboardprintr`):

| Artifact | Purpose |
| --- | --- |
| `<id>-<ch>-Setup.exe` | Recommended per-user Velopack installer (auto-updating, Authenticode signed) |
| `<id>-<ch>.msi` | Per-user MSI package for enterprise / scripted deployment (Authenticode signed) |
| `<id>-<ch>-Portable.zip` | Portable desktop bundle used by direct downloads, Scoop, and Chocolatey |
| `<id>-<version>-<ch>-full.nupkg` | Velopack full update payload |
| `releases.<ch>.json` | Velopack update feed consumed anonymously by `GiteaUpdateService` |
| `<id>-cli-win-x64-<version>.zip` | Standalone single-file `clipboardprintr.exe` CLI archive |
| `*.cdx.json` | CycloneDX 1.6 SBOM bound to each shipped binary archive |
| `*-provenance.sigstore.json` & `*-<kind>.cdx.sigstore.json` | Sigstore Cosign in-toto v1 SLSA provenance and SBOM attestation bundles |
| `cosign.pub` | Ephemeral public verification key pinned by SHA-256 across the Sign -> Publish boundary |
| `THIRD-PARTY-NOTICES.txt` | Resolved third-party runtime package attribution notice |
| `<id>-<version>.build.json` | Build provenance metadata (tag, channel, commit SHA, workflow run/attempt, builder URI) |
| `SHA256SUMS` | Lowercase SHA-256 manifest covering every uploaded asset |

## Auto-Update Feed & Side-by-Side Isolation

- `src/ClipboardPrintr/GiteaUpdateService.cs` uses Velopack's anonymous `GiteaSource` pointing at `https://git.kof22.com/KofTwentyTwo/ClipboardPrintr` with `accessToken: null`.
- `AppIdentity.IsDevChannel` inspects the entry assembly's informational version (`BuildVersion.IsPrerelease`):
  - **Stable builds** (`clipboardprintr`) check only non-prerelease releases (`releases.stable.json`).
  - **Dev builds** (`clipboardprintr-dev`) check prerelease releases (`releases.dev.json`) and store settings/logs under `%LOCALAPPDATA%\KofTwentyTwo\clipboardprintr-dev`.

## Unpackaged WinUI 3 Resource Verification

Because unpackaged self-contained WinUI 3 publishes can silently drop compiled XAML resources, both `ClipboardPrintr.csproj` (`IncludeUnpackagedXamlResourcesInPublish`) and `tools/Invoke-Release.ps1` fail closed if any of `App.xbf`, `MainWindow.xbf`, or `ClipboardPrintr.pri` is missing from the published or packaged output.
