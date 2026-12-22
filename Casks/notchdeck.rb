cask "notchdeck" do
  version "1.0.0"
  sha256 "44fcaf64b1a0bcf8e7d5f526f660e40a1b1253a4534f9b7e13995b0552db7068"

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
