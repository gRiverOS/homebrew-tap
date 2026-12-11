cask "notch-prompter" do
  version "0.5.0"
  sha256 "baba0dab61a248b03e4a75d90de6aebf741019c8ad13583c8b97211125836472"

  url "https://github.com/gRiverOS/notch-prompter/releases/download/v#{version}/NotchPrompter-#{version}.zip"
  name "Notch Prompter"
  desc "Teleprompter that hangs from the MacBook notch"
  homepage "https://github.com/gRiverOS/notch-prompter"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: :sonoma

  app "Notch Prompter.app"

  # No delete: stanza for the pre-0.4.0 bundle. Homebrew already removes the
  # previously installed app from its own Caskroom record, and a delete: path
  # makes every later upgrade shell out to sudo, which fails non-interactively.
  uninstall quit: "cl.gustavo.NotchPrompter"

  zap trash: [
    "~/Library/Caches/cl.gustavo.NotchPrompter",
    "~/Library/HTTPStorages/cl.gustavo.NotchPrompter",
    "~/Library/Preferences/cl.gustavo.NotchPrompter.plist",
    "~/Library/Saved Application State/cl.gustavo.NotchPrompter.savedState",
  ]
end
