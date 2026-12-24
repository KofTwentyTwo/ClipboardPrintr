# Distribution Channels

ClipboardPrintr is published from one canonical source — [git.kof22.com/KofTwentyTwo/ClipboardPrintr](https://git.kof22.com/KofTwentyTwo/ClipboardPrintr) — to every user-facing channel used across KofTwentyTwo desktop apps.

## 1. Gitea Releases (Canonical)

Both **dev** (`vX.Y.Z-<pre>`) and **stable** (`vX.Y.Z`) tags publish signed Windows installers/archives and macOS universal `.dmg`/`.zip` bundles to Gitea Releases, complete with `SHA256SUMS`, `SHA256SUMS-macos`, CycloneDX 1.6 SBOMs, and Cosign attestations.

## 2. GitHub Read-Only Mirror

Configure a Gitea push mirror from `https://git.kof22.com/KofTwentyTwo/ClipboardPrintr` to `https://github.com/KofTwentyTwo/ClipboardPrintr` (syncing branches and tags). GitHub never runs CI or signs releases.

## 3. Scoop (Self-Hosted Gitea Bucket — Windows Stable)

This repository is itself a valid Scoop bucket (`bucket/clipboardprintr.json` and `bucket/clipboardprintr-cli.json`). On every **stable** tag, `tools/Invoke-Release.ps1`:

1. Hashes the final signed `clipboardprintr-stable-Portable.zip` and `clipboardprintr-cli-win-x64-<version>.zip` bytes via `tools/New-DistributionManifests.ps1`.
2. Commits the updated manifests to `packaging/v<version>` and opens a Gitea PR targeting `main`.

Users install with:

```powershell
scoop bucket add clipboardprintr https://git.kof22.com/KofTwentyTwo/ClipboardPrintr.git
scoop install clipboardprintr/clipboardprintr
scoop install clipboardprintr/clipboardprintr-cli
```

## 4. Chocolatey (Windows Stable)

On stable tags, `tools/New-DistributionManifests.ps1` emits verified `.nuspec`, `tools/chocolateyinstall.ps1`, and `tools/LICENSE.txt` files under `artifacts/distribution/chocolatey/` for both `clipboardprintr` and `clipboardprintr-cli`. When `choco` is installed on the host, `.nupkg` files are packed automatically ready for push to Chocolatey Community Repository or an internal feed:

```powershell
choco pack artifacts/distribution/chocolatey/clipboardprintr/clipboardprintr.nuspec
choco pack artifacts/distribution/chocolatey/clipboardprintr-cli/clipboardprintr-cli.nuspec
```

## 5. Homebrew Cask (macOS Stable)

The Cask definition lives in [packaging/homebrew/clipboardprintr.rb](../packaging/homebrew/clipboardprintr.rb) and can be updated from the final macOS DMG SHA-256 using either:

```bash
bash tools/mac-package.sh homebrew-cask 1.1.0 <dmg-sha256>
```

or on Windows:

```powershell
pwsh -NoProfile -File ./tools/New-DistributionManifests.ps1 -Version 1.1.0 -ArtifactKind MacDmg -ArtifactPath ClipboardPrintr-1.1.0-macos-universal.dmg
```

Copy `packaging/homebrew/clipboardprintr.rb` into `KofTwentyTwo/homebrew-tap/Casks/clipboardprintr.rb` for `brew install --cask KofTwentyTwo/tap/clipboardprintr`.

## 6. Mac App Store (macOS Stable)

Direct Mac App Store submission uses the `ClipboardPrintr-AppStore` scheme in `ClipboardPrintr.xcodeproj` (Universal `arm64` + `x86_64`, App Sandbox + Hardened Runtime enabled, `Team ID: 45BTJ8MVK9`) via Xcode **Product -> Archive -> Distribute App -> App Store Connect**.
