cask "boughmate" do
  version "0.4.3-preview.1"
  sha256 "7a78a6ed08115c3a655d04debd06c67c59663b40c8adef68ea4b1bd92bb8ccda"

  url "https://github.com/Chrouos/boughmate/releases/download/v#{version}/Boughmate-#{version}-macOS-arm64.zip"
  name "Boughmate"
  desc "Notch panel for music, system status and coding agents"
  homepage "https://github.com/Chrouos/boughmate"

  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "Boughmate.app"

  # The preview is not notarized, so macOS would block it after every install and update.
  postflight_steps do
    if_path_exists "{{appdir}}/Boughmate.app" do
      run "/usr/bin/xattr",
          args: ["-dr", "com.apple.quarantine", "{{appdir}}/Boughmate.app"]
    end
  end

  uninstall quit: "io.github.chrouos.boughmate"

  zap trash: [
    "~/Library/Application Support/Boughmate",
    "~/Library/Application Support/io.github.chrouos.boughmate",
    "~/Library/Preferences/io.github.chrouos.boughmate.plist",
  ]

  caveats <<~EOS
    Boughmate is not notarized by Apple. This cask removes the quarantine mark
    from the downloaded app, so macOS opens it without asking.
  EOS
end
