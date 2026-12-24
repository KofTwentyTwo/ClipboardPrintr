# Threat Model

## Assets

1. **User clipboard & local files:** Sensitive snippets, credentials, financial data, or personal documents printed locally.
2. **Release signing authority:** Azure Artifact Signing credentials and ephemeral Cosign attestation keys.
3. **End-user update integrity:** Auto-update feeds (`releases.stable.json`, `releases.dev.json`), installers (`Setup.exe`, `.msi`, `.dmg`), and package manager manifests (Scoop, Chocolatey, Homebrew).

## Threats & Mitigations

| Threat | Mitigation |
| --- | --- |
| **Untrusted HTML/Markdown script execution during preview** | Windows `PreviewWebView` explicitly sets `IsScriptEnabled = false`, `AreDevToolsEnabled = false`, and `AreDefaultContextMenusEnabled = false`; `PrintDocumentFormatter` HTML-encodes untrusted text and strips `<script>`/`<iframe>` elements. |
| **Clipboard exfiltration** | Zero telemetry and zero cloud services. The only outbound request is an optional, anonymous Velopack check to `https://git.kof22.com/KofTwentyTwo/ClipboardPrintr`. |
| **Path traversal in ZIP archives or file drops** | `tools/New-DistributionManifests.ps1` and `ReleaseChannel.TryParseChecksumManifest` reject absolute paths, drive prefixes, backslashes, and `..` traversal segments. |
| **Credential leakage during untrusted builds or PRs** | CI triggers on repository `push` only (never fork `pull_request` on host runners). `AZURE_CLIENT_SECRET` exists solely in the `Sign` step of `windows-sign` after `Build`, `Verify`, and checksum-verified `Prepare` complete. |
| **Tampered artifacts crossing release jobs** | Content-addressed SHA-256 digests (`application`, `verified`, `distribution`, `fingerprint`) pass through Gitea `GITHUB_OUTPUT` and are re-verified on disk in every downstream job; `Publish` locks key and bundle files against TOCTOU swaps while running `cosign verify-blob-attestation` and `signtool verify /pa /all /v`. |
| **Prerelease bleeding into stable installs** | Strictly two channels (`dev` vs `stable`) with distinct App IDs (`clipboardprintr-dev` vs `clipboardprintr`), distinct Velopack feeds (`releases.dev.json` vs `releases.stable.json`), and isolated user data folders. |
