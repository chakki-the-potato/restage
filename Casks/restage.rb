# restage Homebrew cask.
#
# Unlike the Formula, this does not build. It downloads the dmg from the release and installs it as is.
# So it needs no Xcode command line tools and installs in seconds.
#
# However, for it to open right away on the recipient's Mac, the dmg must be signed
# with a Developer ID and notarized. Notarization requires the paid Apple Developer
# Program. Until then, installing with this cask needs a right-click Open on first
# launch, so the README points to the formula.
cask "restage" do
  version "0.0.2"
  sha256 :no_check

  url "https://github.com/chakki-the-potato/restage/releases/download/v#{version}/restage-#{version}.dmg",
      verified: "github.com/chakki-the-potato/restage/"
  name "restage"
  desc "Restore a declared layout of apps and windows in one step"
  homepage "https://github.com/chakki-the-potato/restage"

  depends_on macos: :ventura

  app "restage.app"

  # Workspace configs are created by the user, so they are not deleted.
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
