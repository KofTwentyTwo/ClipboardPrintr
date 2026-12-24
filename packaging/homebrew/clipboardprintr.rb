cask "clipboardprintr" do
  version "2.0.0"
  sha256 "1b77365ef4e9ffcd5fbb642017a57af5ebc8a3ef16735bcbd399b4bb2423f754"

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
