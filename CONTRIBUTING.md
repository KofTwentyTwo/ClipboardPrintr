# Contributing to ClipboardPrintr

Thank you for contributing to ClipboardPrintr. All development, issue tracking, pull requests, and releases take place on Gitea at [git.kof22.com/KofTwentyTwo/ClipboardPrintr](https://git.kof22.com/KofTwentyTwo/ClipboardPrintr).

## Workflow

1. Create a branch from `main` (e.g., `feat/...`, `fix/...`, `docs/...`).
2. Follow [Conventional Commits](https://www.conventionalcommits.org/) (`feat:`, `fix:`, `docs:`, `build:`, `ci:`, `refactor:`, `test:`).
3. Sign every commit cryptographically (`-S`) and include a Developer Certificate of Origin sign-off (`-s`):

   ```bash
   git commit -S -s -m "feat(core): add markdown footnote rendering"
   ```

4. Open a pull request against `main` on Gitea and ensure all required CI checks pass (`checks`, `build`, `security`).

## Quality Gates

- **Zero compiler warnings** across Swift, C#, and XAML (`-warnaserror`).
- **100% line coverage** on `ClipboardPrintr.Core` and `ClipboardPrintr.Cli` (`tools/Assert-Coverage.ps1`).
- **3,000-input fuzz suite** (`Category=Fuzz`) covering text classification, HTML rendering, URI parsing, and release manifest/checksum parsing.
- **Source quality gate** (`tools/Test-SourceQuality.ps1`) enforcing documentation headers, member spacing, LF endings, and issue-tracked `TODO(#N)` markers.
- **Static security gates:** CodeQL (`csharp-security-extended`), `gitleaks`, `yamllint`, `markdownlint-cli2`, `PSScriptAnalyzer`, and `Pester`.

## Keeping Dependencies Locked

NuGet packages are centrally managed in [Directory.Packages.props](Directory.Packages.props) with locked-mode restores (`packages.lock.json`) enforced in CI. When updating any NuGet package on Windows, regenerate lock files with:

```powershell
dotnet restore ClipboardPrintr.slnx -p:Platform=x64 --force-evaluate
```

Commit the updated `packages.lock.json` files alongside the version change.
