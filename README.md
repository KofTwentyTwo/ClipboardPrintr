# ClipboardPrintr

A lightweight, native macOS menu bar app to format and print whatever is currently on your clipboard — text, Markdown, source code, JSON, tables, HTML/rich text, photos, PDFs, or files — with a single keyboard shortcut or Apple Shortcut.

- **Home Repository:** https://git.kof22.com/KofTwentyTwo/ClipboardPrintr
- **Privacy Policy:** [PRIVACY.md](PRIVACY.md) — 100% local on your Mac, zero data collected.

## Install

Download the latest Universal (Apple Silicon + Intel) release (`ClipboardPrintr-1.1.0.dmg` or `ClipboardPrintr-1.1.0.zip`) from the [Releases](https://git.kof22.com/KofTwentyTwo/ClipboardPrintr/releases) page and drag **ClipboardPrintr.app** into `/Applications`.

> **Note:** Direct-download builds are ad-hoc signed rather than notarized with an Apple Developer ID, so on first launch right-click `ClipboardPrintr.app` → **Open** (or allow it in **System Settings → Privacy & Security**). Launching it from `/Applications` once registers its Apple Shortcuts actions and macOS Services.

## Features

- **Instant Global Shortcut (`⇧⌘P` by default)** — Press `Shift-Command-P` from any app to open the native macOS Print dialog with your current clipboard item formatted and ready to print. Customizable in Settings, powered by Carbon `RegisterEventHotKey` (no Accessibility permissions required).
- **Smart Content Detection & Print Formatting**
  - **Plain Text & Prose**: Clean editorial serif, modern sans, or compact layouts with proper margins and balanced line spacing.
  - **Markdown**: Automatically renders headings, bold/italic, inline code, links, lists, blockquotes, pipe tables, and syntax-highlighted fenced code blocks.
  - **Source Code & JSON**: Auto-detects Swift, Python, JavaScript/TypeScript, SQL, Shell, Rust, Go, HTML/XML, JSON (with automatic pretty-printing), syntax highlighting, and optional line numbers.
  - **Tables (TSV/CSV)**: Converts spreadsheet copies into cleanly bordered tables with shaded headers.
  - **Rich Text & HTML (Dark-Mode Ink Saver)**: Automatically detects white/light text copied from dark-mode apps and converts it to readable dark ink while stripping dark backgrounds.
  - **Photos & Images**: Supports screenshots, copied web images, and image files (single or multi-image, one per page) with Fit / Fill / Actual Size scaling and automatic landscape orientation for wide images.
  - **PDFs & Files**: Prints copied PDFs at crisp vector resolution, supports drag-and-drop onto the menu bar popover, `Print File…` (`⌘O`), and one-click sandbox access for Finder-copied files.
- **Live Print Dialog Controls**: Adjust style, font size, margins, image scaling, header, page numbers, ink saver, and line numbers directly inside macOS's Print dialog with real-time preview updates.
- **Mac App Store Ready**: Full macOS App Sandbox (`app-sandbox`, `print`, `files.user-selected.read-only`), `PrivacyInfo.xcprivacy`, first-launch Welcome window, Universal binary (`arm64` + `x86_64`), and a dedicated `ClipboardPrintr-AppStore` Xcode scheme.
- **Trigger from Anywhere**
  - **Global Hotkey**: `⇧⌘P` (rebindable in Settings → General)
  - **Menu Bar Popover**: Live preview of your clipboard + drag-and-drop printing + quick formatting presets
  - **Apple Shortcuts (`AppIntents`)**: Native **Print Clipboard**, **Print Text**, and **Print File or Image** actions (with option to show the Print dialog or print directly)
  - **URL Scheme**:
    - `clipboardprintr://print` — open print dialog with current clipboard
    - `clipboardprintr://print?direct=true` — print immediately without dialog
    - `clipboardprintr://print?style=code&margins=narrow&linenumbers=true` — override formatting options
    - `clipboardprintr://print?text=Hello%20World&title=Note` — print inline text
    - `clipboardprintr://settings` — open Settings
  - **macOS Services Menu**: Right-click any selected text, image, or file → Services → **Print with ClipboardPrintr**

## Building from Source

### Requirements
- macOS 14.0+
- Xcode 16+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) if regenerating the `.xcodeproj` from `project.yml`

### Build & Test
```bash
xcodegen generate
xcodebuild -project ClipboardPrintr.xcodeproj -scheme ClipboardPrintr -configuration Debug -derivedDataPath build test
```

### Build Universal Release & Install to `/Applications`
```bash
xcodebuild -project ClipboardPrintr.xcodeproj -scheme ClipboardPrintr -configuration Release -derivedDataPath build build
rm -rf /Applications/ClipboardPrintr.app
cp -R build/Build/Products/Release/ClipboardPrintr.app /Applications/
open /Applications/ClipboardPrintr.app
```

### Submitting to the Mac App Store
1. Open `ClipboardPrintr.xcodeproj` in Xcode and ensure your Apple Developer account (`Team ID: 45BTJ8MVK9`) has an active **Apple Distribution** certificate in **Xcode → Settings → Accounts**.
2. Select the **`ClipboardPrintr-AppStore`** scheme (Universal `arm64` + `x86_64`, App Sandbox + Hardened Runtime enabled).
3. Run **Product → Archive** → **Distribute App → App Store Connect**.

## License

MIT — see [LICENSE](LICENSE).
