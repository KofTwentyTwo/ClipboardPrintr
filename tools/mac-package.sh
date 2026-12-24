#!/bin/bash
# Copyright (c) 2026 James Maes (KofTwentyTwo)
# SPDX-License-Identifier: MIT

# macOS test, universal build, DMG/ZIP packaging, SBOM generation, Developer ID
# notarization verification, and Homebrew Cask manifest generation for ClipboardPrintr.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() {
   printf 'ERROR: %s\n' "$1" >&2
   exit 1
}

inspect_app() {
   local app=$1
   local expected_id=$2
   local info="$app/Contents/Info.plist"
   local binary="$app/Contents/MacOS/ClipboardPrintr"

   plutil -lint "$info" >/dev/null
   [[ $(plutil -extract CFBundleIdentifier raw "$info") == "$expected_id" ]] || fail "Unexpected CFBundleIdentifier in $info"
   [[ $(plutil -extract CFBundleExecutable raw "$info") == "ClipboardPrintr" ]] || fail "Unexpected CFBundleExecutable in $info"
   [[ -x "$binary" ]] || fail "Missing executable at $binary"

   local archs
   archs=$(lipo -archs "$binary")
   grep -qw "arm64" <<< "$archs" || fail "Expected arm64 slice in $binary (got: $archs)"

   # Verify only Apple system frameworks/libraries are dynamically linked across all slices.
   otool -L "$binary" | awk '!/:\s*$/ && $1 !~ /^(\/System\/Library|\/usr\/lib|@rpath)\// {print; bad=1} END {exit bad}'
}

write_macos_sbom() {
   local artifact=$1
   local version=$2
   local sha256
   sha256=$(shasum -a 256 "$artifact" | awk '{print $1}')
   local name
   name=$(basename "$artifact")

   cat > "${artifact}.cdx.json" <<EOF
{
  "bomFormat": "CycloneDX",
  "specVersion": "1.6",
  "version": 1,
  "metadata": {
    "component": {
      "type": "application",
      "name": "${name}",
      "version": "${version}",
      "hashes": [
        {
          "alg": "SHA-256",
          "content": "${sha256}"
        }
      ]
    }
  },
  "components": [
    {
      "type": "framework",
      "name": "Apple SwiftUI / AppKit / WebKit / PDFKit (system SDK)",
      "version": "macOS 14+"
    }
  ]
}
EOF
}

write_homebrew_cask() {
   local version=$1
   local sha256=$2
   local output=${3:-packaging/homebrew/clipboardprintr.rb}
   mkdir -p "$(dirname "$output")"
   cat > "$output" <<EOF
cask "clipboardprintr" do
  version "${version}"
  sha256 "${sha256}"

  url "https://git.kof22.com/KofTwentyTwo/ClipboardPrintr/releases/download/v#{version}/ClipboardPrintr-#{version}-macos-universal.dmg"
  name "ClipboardPrintr"
  desc "Smart-format and print whatever is on your clipboard"
  homepage "https://git.kof22.com/KofTwentyTwo/ClipboardPrintr"

  depends_on macos: ">= :sonoma"

  app "ClipboardPrintr.app"

  zap trash: [
    "~/Library/Preferences/com.koftwentytwo.ClipboardPrintr.plist",
    "~/Library/Application Support/ClipboardPrintr",
  ]
end
EOF
}

case "${1:-}" in
   test)
      xcodebuild \
         -project ClipboardPrintr.xcodeproj \
         -scheme ClipboardPrintr \
         -configuration Debug \
         -derivedDataPath out/DerivedData \
         CODE_SIGN_IDENTITY=- \
         CODE_SIGNING_ALLOWED=YES \
         'LD_RUNPATH_SEARCH_PATHS=$(inherited) @loader_path/../../../../MacOS' \
         build-for-testing
      "$(xcode-select -p)/usr/bin/xctest" \
         "$PWD/out/DerivedData/Build/Products/Debug/ClipboardPrintr.app/Contents/PlugIns/ClipboardPrintrTests.xctest"
      ;;

   build)
      version="${2:-}"
      if [[ -z "$version" ]]; then
         version=$(plutil -extract CFBundleShortVersionString raw ClipboardPrintr/Info.plist 2>/dev/null || echo "1.1.0")
      fi

      sign_identity="${MACOS_SIGN_IDENTITY:--}"
      out_dir="$PWD/out/macos"
      derived="$PWD/out/DerivedData-Release"
      rm -rf "$out_dir" "$derived"
      mkdir -p "$out_dir"

      xcodebuild \
         -project ClipboardPrintr.xcodeproj \
         -scheme ClipboardPrintr \
         -configuration Release \
         -derivedDataPath "$derived" \
         ARCHS="arm64 x86_64" \
         ONLY_ACTIVE_ARCH=NO \
         MARKETING_VERSION="$version" \
         CODE_SIGN_IDENTITY="$sign_identity" \
         CODE_SIGN_STYLE=Manual \
         build

      app="$derived/Build/Products/Release/ClipboardPrintr.app"
      [[ -d "$app" ]] || fail "Built ClipboardPrintr.app not found at $app"
      inspect_app "$app" "com.koftwentytwo.ClipboardPrintr"

      if [[ "$sign_identity" != "-" ]]; then
         codesign --force --deep --options runtime --timestamp --sign "$sign_identity" "$app"
      fi

      zip_path="$out_dir/ClipboardPrintr-${version}-macos-universal.zip"
      dmg_path="$out_dir/ClipboardPrintr-${version}-macos-universal.dmg"
      ditto -c -k --sequesterRsrc --keepParent "$app" "$zip_path"

      dmg_stage=$(mktemp -d "$out_dir/dmg-stage.XXXXXX")
      trap 'rm -rf "$dmg_stage"' EXIT
      cp -R "$app" "$dmg_stage/ClipboardPrintr.app"
      ln -s /Applications "$dmg_stage/Applications"
      hdiutil create \
         -volname "ClipboardPrintr ${version}" \
         -srcfolder "$dmg_stage" \
         -ov \
         -format UDZO \
         "$dmg_path" >/dev/null
      rm -rf "$dmg_stage"
      trap - EXIT

      if [[ "$sign_identity" != "-" ]]; then
         codesign --force --timestamp --sign "$sign_identity" "$dmg_path"
      fi

      write_macos_sbom "$zip_path" "$version"
      write_macos_sbom "$dmg_path" "$version"

      (
         cd "$out_dir"
         shasum -a 256 \
            "ClipboardPrintr-${version}-macos-universal.dmg" \
            "ClipboardPrintr-${version}-macos-universal.dmg.cdx.json" \
            "ClipboardPrintr-${version}-macos-universal.zip" \
            "ClipboardPrintr-${version}-macos-universal.zip.cdx.json" \
            > SHA256SUMS-macos
      )

      printf 'Built macOS universal release artifacts in %s\n' "$out_dir"
      cat "$out_dir/SHA256SUMS-macos"
      ;;

   verify)
      [[ $# -eq 3 && $2 == /* && -d $2 && -n $3 ]] || fail "Usage: $0 verify /absolute/path/to/ClipboardPrintr.app TEAM_ID"
      inspect_app "$2" "com.koftwentytwo.ClipboardPrintr"
      codesign --verify --deep --strict --verbose=2 "$2"
      details=$(codesign -dv --verbose=4 "$2" 2>&1)
      grep -Fxq "TeamIdentifier=$3" <<< "$details" || fail "Unexpected signing TeamIdentifier"
      grep -q '^Authority=Developer ID Application:' <<< "$details" || fail "Missing Developer ID Application authority"
      grep -q 'flags=.*runtime' <<< "$details" || fail "Missing hardened runtime flag"
      xcrun stapler validate "$2"
      spctl --assess --type execute --verbose=4 "$2"
      shasum -a 256 "$2/Contents/MacOS/ClipboardPrintr"
      ;;

   homebrew-cask)
      [[ $# -ge 3 ]] || fail "Usage: $0 homebrew-cask <version> <sha256> [output-path]"
      write_homebrew_cask "$2" "$3" "${4:-packaging/homebrew/clipboardprintr.rb}"
      printf 'Wrote Homebrew Cask manifest to %s\n' "${4:-packaging/homebrew/clipboardprintr.rb}"
      ;;

   *)
      fail "Usage: $0 {test|build [version]|verify /abs/ClipboardPrintr.app TEAM_ID|homebrew-cask <version> <sha256>}"
      ;;
esac
