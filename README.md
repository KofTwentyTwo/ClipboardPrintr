# ClipboardPrintr

A lightweight, native macOS menu bar app to format and print whatever is currently on your clipboard — text, Markdown, source code, JSON, tables, HTML/rich text, photos, PDFs, or copied Finder files — with a single keyboard shortcut or Apple Shortcut.

## Install

Download the latest release (`ClipboardPrintr-1.0.0.dmg` or `ClipboardPrintr-1.0.0.zip`) from the [Releases](https://github.com/KofTwentyTwo/ClipboardPrintr/releases/latest) page and drag **ClipboardPrintr.app** into `/Applications`.

> **Note:** Because the app is ad-hoc signed rather than notarized with an Apple Developer ID, on first launch you may need to right-click `ClipboardPrintr.app` → **Open** (or allow it in **System Settings → Privacy & Security**). Launching it from `/Applications` once registers its Apple Shortcuts actions and macOS Services.

## Features

- **Instant Global Shortcut (`⇧⌘P` by default)** — Press `Shift-Command-P` from any app to open the native macOS Print dialog with your current clipboard item formatted and ready to print. Customizable in Settings, powered by Carbon `RegisterEventHotKey` (no Accessibility permissions required).
- **Smart Content Detection & Print Formatting**
  - **Plain Text & Prose**: Clean editorial serif, modern sans, or compact layouts with proper margins and balanced line spacing.
  - **Markdown**: Automatically renders headings, bold/italic, inline code, links, lists, blockquotes, pipe tables, and syntax-highlighted fenced code blocks.
  - **Source Code & JSON**: Auto-detects Swift, Python, JavaScript/TypeScript, SQL, Shell, Rust, Go, HTML/XML, JSON (with automatic pretty-printing), syntax highlighting, and optional line numbers.
  - **Tables (TSV/CSV)**: Converts spreadsheet copies into cleanly bordered tables with shaded headers.
  - **Rich Text & HTML (Dark-Mode Ink Saver)**: Automatically detects white/light text copied from dark-mode apps and converts it to readable dark ink while stripping dark backgrounds.
  - **Photos & Images**: Supports screenshots, copied web images, and Finder image files (single or multi-image, one per page) with Fit / Fill / Actual Size scaling and automatic landscape orientation for wide images.
  - **PDFs & Finder Files**: Prints copied PDFs at crisp vector resolution, or reads actual text/image/PDF files copied in Finder.
- **Live Print Dialog Controls**: Adjust style, font size, margins, image scaling, header, page numbers, ink saver, and line numbers directly inside macOS's Print dialog with real-time preview updates.
- **Trigger from Anywhere**
  - **Global Hotkey**: `⇧⌘P` (rebindable in Settings → General)
  - **Menu Bar Popover**: Live preview of your clipboard + one-click Print & quick formatting presets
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

### Build Release & Install to `/Applications`
```bash
xcodebuild -project ClipboardPrintr.xcodeproj -scheme ClipboardPrintr -configuration Release -derivedDataPath build build
cp -R build/Build/Products/Release/ClipboardPrintr.app /Applications/
open /Applications/ClipboardPrintr.app
```

## License

MIT — see [LICENSE](LICENSE).
