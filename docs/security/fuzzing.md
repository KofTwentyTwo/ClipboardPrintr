# Fuzz Testing Evidence

## Scope & Rationale

ClipboardPrintr processes arbitrary untrusted data copied from web browsers, PDFs, IDEs, chat clients, external `clipboardprintr://` URIs, and remote `SHA256SUMS` update manifests. Every parser must fail closed, bound regex execution time, and never throw unhandled exceptions on malformed inputs.

## Covered Targets

- `src/ClipboardPrintr.Core/Formatting/ContentClassifier.cs`
- `src/ClipboardPrintr.Core/Formatting/SyntaxHighlighter.cs`
- `src/ClipboardPrintr.Core/Formatting/PrintDocumentFormatter.cs`
- `src/ClipboardPrintr.Core/Automation/UrlCommandParser.cs`
- `src/ClipboardPrintr.Core/Updates/ReleaseChannel.cs`

## Harness & Execution

`tests/ClipboardPrintr.Core.Tests/ParserFuzzTests.cs` runs **3,000 deterministic generated fuzz inputs** (1,000 text/Markdown/HTML/JSON formatting cases, 1,000 `clipboardprintr://` URI cases, and 1,000 SemVer tag + `SHA256SUMS` manifest cases) marked with `[Trait("Category", "Fuzz")]`.

Run locally on Windows:

```powershell
dotnet test tests/ClipboardPrintr.Core.Tests --filter Category=Fuzz
```

The fuzz suite runs on every push and weekly schedule in `.gitea/workflows/build.yaml` and again in Release configuration during the `Build` phase of `.gitea/workflows/release.yaml`.
