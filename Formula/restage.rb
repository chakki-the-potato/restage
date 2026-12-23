class Restage < Formula
  desc "Restore a declared layout of apps and windows in one step"
  homepage "https://github.com/chakki-the-potato/restage"
  url "https://github.com/chakki-the-potato/restage/archive/refs/tags/v0.1.13.tar.gz"
  sha256 "bd012f1b5c9789163f2db55156803dd82e727fd24e72c59a34bf30cfc8a99fce"
  license "MIT"
  head "https://github.com/chakki-the-potato/restage.git", branch: "main"

  env :std

  depends_on macos: :ventura
  depends_on xcode: :build

  def install
    ENV["RESTAGE_SWIFT_FLAGS"] = "--disable-sandbox"

    ENV["RESTAGE_VERSION"] = version.to_s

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
