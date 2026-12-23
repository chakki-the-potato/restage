cask "restage" do
  version "0.1.13"
  sha256 :no_check

  url "https://github.com/chakki-the-potato/restage/releases/download/v#{version}/restage-#{version}.dmg",
      verified: "github.com/chakki-the-potato/restage/"
  name "restage"
  desc "Restore a declared layout of apps and windows in one step"
  homepage "https://github.com/chakki-the-potato/restage"

  depends_on macos: :ventura

  app "restage.app"

  zap trash: [
    "~/Library/Preferences/com.chakki.restage.plist",
  ]

  caveats <<~EOS
    Moving windows requires Accessibility permission. A prompt appears when you first open the app.
      System Settings > Privacy & Security > Accessibility

    To handle windows on other desktops, turn on this setting.
      System Settings > Desktop & Dock >
      "When switching to an application, switch to a Space with open windows for the application"
  EOS
end
