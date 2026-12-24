cask "notchdeck" do
  version "1.4.0"
  sha256 "eb1f235101ab977d368384e0dceecc720b69c332eaa4b67f04e49517f3775de7"

  url "https://github.com/navjotdhanawat/notchdeck/releases/download/v#{version}/NotchDeck.dmg"
  name "NotchDeck"
  desc "Files, clipboard, coding agents, music and meetings in the notch"
  homepage "https://notchdeck.app/"

  livecheck do
    url "https://notchdeck.app/appcast.xml"
    strategy :sparkle
  end

  depends_on macos: :tahoe

  app "NotchDeck.app"

  postflight do
    system_command "xattr",
                   args: ["-dr", "com.apple.quarantine", "#{appdir}/NotchDeck.app"],
                   sudo: false
  end

  zap trash: [
    "~/Library/Application Support/NotchDeck",
    "~/Library/Caches/com.navjotdhanawat.NotchDeck",
    "~/Library/Preferences/com.navjotdhanawat.NotchDeck.plist",
    "~/Library/Saved Application State/com.navjotdhanawat.NotchDeck.savedState",
  ]
end
