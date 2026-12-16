cask "totclash" do
  version "VERSION"

  on_macos do
    arch arm: "arm64", intel: "amd64"

    sha256 arm:   "ARM_SHA256",
           intel: "AMD_SHA256"

    url "https://github.com/Wotrix/totclash/releases/download/v#{version}/TotClash-#{version}-macos-#{arch}.dmg"
  end

  name "TotClash"
  desc "Multi-platform proxy client based on the Concord core"
  homepage "https://github.com/Wotrix/totclash"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on :macos

  app "TotClash.app"

  postflight_steps do
    run "/usr/bin/xattr",
        args:           ["-rd", "com.apple.quarantine", "{{appdir}}/TotClash.app"],
        writable_paths: ["TotClash.app"],
        writable_base:  :appdir
  end

  uninstall quit: "com.totclash.app"

  zap trash: [
    "~/Library/Application Support/com.totclash.app",
    "~/Library/Caches/com.totclash.app",
    "~/Library/Preferences/com.totclash.app.plist",
    "~/Library/Saved Application State/com.totclash.app.savedState",
  ]
end
