# Security Policy

## Supported Versions

Only the latest **stable** release (`vX.Y.Z`) and the latest **dev** prerelease (`vX.Y.Z-<pre>`) receive security fixes.

## Reporting a Vulnerability

Please report security issues privately rather than opening a public issue:

- **Email:** [security@kof22.com](mailto:security@kof22.com)
- **Canonical Forge:** [git.kof22.com/KofTwentyTwo/ClipboardPrintr](https://git.kof22.com/KofTwentyTwo/ClipboardPrintr)

Include reproduction steps, affected platform (Windows or macOS), version, and impact. We aim to acknowledge reports within 48 hours and publish fixes promptly.

## Security Architecture

- **100% Local Processing:** Clipboard text, files, HTML, images, and PDFs never leave your device. The only outbound network request is an optional, anonymous HTTPS update check against `https://git.kof22.com/KofTwentyTwo/ClipboardPrintr` on Windows.
- **Script Execution Disabled in Preview:** On Windows, `PreviewWebView` disables JavaScript (`IsScriptEnabled = false`), DevTools, and default context menus when rendering untrusted clipboard HTML.
- **Fail-Closed Parsing:** `UrlCommandParser`, `PrintDocumentFormatter`, `ContentClassifier`, and `ReleaseChannel` are covered by a 3,000-input deterministic fuzz suite (`tests/ClipboardPrintr.Core.Tests/ParserFuzzTests.cs`).
- **Trust-Isolated Release Signing:** Windows releases isolate build/verify, tool preparation, Azure Artifact Signing + Sigstore Cosign sealing, and final publication across separate Gitea Actions jobs. See [docs/release-signing.md](docs/release-signing.md) and [docs/security/threat-model.md](docs/security/threat-model.md).
