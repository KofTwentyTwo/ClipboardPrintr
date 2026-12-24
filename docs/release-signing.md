# Release Signing & Verification

## Windows Authenticode Signing (Azure Artifact Signing)

ClipboardPrintr signs **only owned binaries** with Azure Artifact Signing (`Microsoft.ArtifactSigning.Client` `1.0.151`, verified by SHA-256 and Microsoft Corporation Authenticode signature before execution) using RFC 3161 SHA-256 timestamping (`http://timestamp.acs.microsoft.com`):

- `ClipboardPrintr.exe`, `ClipboardPrintr.dll`, `ClipboardPrintr.Core.dll`
- `KofTwentyTwo.AppKit.dll`, `KofTwentyTwo.AppKit.Updates.dll`, `KofTwentyTwo.AppKit.WinUI.dll`
- `clipboardprintr.exe` (standalone single-file CLI)
- Velopack packaging stubs (`Squirrel.exe`, `*_ExecutionStub.exe`), `Setup.exe`, and per-user `.msi`

Microsoft and third-party runtime binaries retain their original signatures untouched.

### Required Gitea Repository / Organization Configuration

Configure the following on `KofTwentyTwo/ClipboardPrintr` (inherited from `KofTwentyTwo` org where shared):

| Name | Type | Purpose |
| --- | --- | --- |
| `AZURE_CLIENT_ID` | Variable (GUID) | Service principal client ID |
| `AZURE_TENANT_ID` | Variable (GUID) | Azure Entra tenant ID |
| `AZURE_CLIENT_SECRET` | Secret | Service principal client secret (exposed **only** to `windows-sign` / `Sign` step) |
| `ARTIFACT_SIGNING_ENDPOINT` | Variable (`https://*.codesigning.azure.net`) | Azure Artifact Signing endpoint |
| `ARTIFACT_SIGNING_ACCOUNT` | Variable | Artifact Signing account name |
| `ARTIFACT_SIGNING_PROFILE` | Variable | Certificate profile name |
| `ARTIFACT_SIGNING_SUBJECT` | Variable | Expected X.509 certificate Subject verified in `Publish` |

`ExcludeCredentials` in `metadata.json` disables every non-environment Azure credential provider so signing can never silently fall back to interactive or cached host credentials.

## Sigstore Cosign Attestations

During the `Sign` phase, `tools/Invoke-Release.ps1` downloads SHA-256-verified Cosign `3.1.6`, generates an ephemeral keypair, signs:

1. One in-toto v1 SLSA provenance statement covering every primary release asset (`*-provenance.sigstore.json`)
2. Five in-toto v1 CycloneDX 1.6 SBOM statements covering `setup`, `portable`, `full`, `msi`, and `cli` (`*-<kind>.cdx.sigstore.json`)

The ephemeral private key is deleted immediately after sealing. Only `cosign.pub` and its SHA-256 `fingerprint` cross into the `Publish` job via `GITHUB_OUTPUT`, where `tools/ReleaseAttestation.psm1` reconstructs every in-toto payload independently and runs `cosign verify-blob-attestation` before exposing the draft release.

## macOS Code Signing & Notarization

- CI builds on `kof-macos-arm64` default to ad-hoc signing (`MACOS_SIGN_IDENTITY=-`) unless a Developer ID Application identity is configured in the runner keychain.
- Developer ID signed and notarized bundles are verified strictly with:

```bash
bash tools/mac-package.sh verify /Applications/ClipboardPrintr.app 45BTJ8MVK9
```

This checks `plutil -lint`, bundle ID, `arm64` slice presence, system-only dynamic library linkage (`otool -L`), `codesign --verify --deep --strict`, Developer ID Authority, Hardened Runtime flag, `xcrun stapler validate`, and `spctl --assess --type execute`.
