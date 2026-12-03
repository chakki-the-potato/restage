# restage Homebrew formula.
#
# Builds from source. Distributing a prebuilt app requires signing with a Developer ID
# certificate and notarizing, which needs a paid account. If the recipient builds it
# themselves, none of that is needed and no Gatekeeper warning appears.
#
# Homebrew users already have the Xcode command line tools, so a Swift compiler is present.
class Restage < Formula
  desc "Restore a declared layout of apps and windows in one step"
  homepage "https://github.com/chakki-the-potato/restage"
  url "https://github.com/chakki-the-potato/restage/archive/refs/tags/v0.0.2.tar.gz"
  sha256 "f140bd5f889630c777cf5ac26f03b5b428a25e9182194f8ab01e9550e4014a96"
  license "MIT"
  head "https://github.com/chakki-the-potato/restage.git", branch: "main"

  depends_on macos: :ventura
  depends_on xcode: :build

  def install
    # Homebrew already builds inside a sandbox. If SwiftPM applies its own sandbox too,
    # sandbox_apply is denied and the build fails at manifest compilation.
    ENV["RESTAGE_SWIFT_FLAGS"] = "--disable-sandbox"

    # Pass the version to embed in the app. Without it the app does not know its own
    # version, and the update check reports a new version even for what was just installed.
    ENV["RESTAGE_VERSION"] = version.to_s

    # A menu bar app must be a bundle. SMAppService requires a bundle, and the path
    # opened from Finder must be a bundle to open.
    system "./scripts/make-app.sh", buildpath/"build/restage.app"

    prefix.install "build/restage.app"
    bin.install_symlink prefix/"restage.app/Contents/MacOS/restage"
  end

  def caveats
    <<~EOS
      To open the menu bar app:
        open #{opt_prefix}/restage.app

      To have it start at login, open the app and turn it on under the gear.

      Moving windows needs Accessibility permission. The app asks the first
      time you open it.
        System Settings > Privacy & Security > Accessibility

      From the terminal:
        restage new somename     save the current window layout
        restage open somename    restore it
        restage list             list what you saved

      To reach windows on other desktops, turn this on:
        System Settings > Desktop & Dock >
        "When switching to an application, switch to a Space with open
         windows for the application"

      To update:
        brew upgrade chakki-the-potato/tap/restage
    EOS
  end

  test do
    assert_match "restage", shell_output("#{bin}/restage 2>&1", 2)
  end
end
