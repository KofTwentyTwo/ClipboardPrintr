cask "clipboardprintr" do
  version "1.1.0"
  sha256 :no_check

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
