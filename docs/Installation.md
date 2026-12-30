# Installing Bento

The [Bento 2.4.9 release](https://github.com/benschreiberca/Bento/releases/tag/v2.4.9) ships the launcher and all five macOS utilities together, including BentoPower, through the [2.4 delivery process](Delivery.md). Homebrew installs the current published six-app release from a pinned source archive. The separate BentoVoice iPhone source prototype is not included in the Mac installer. Choose one installation method. Close older copies before switching and finish pending BentoClean undo operations. BentoClip opens at login and records text locally by default unless paused. Save any needed in-memory history before leaving an older release. All MCP sessions start off.

## Upgrading from Trail 1.x

Bento uses the original app identifiers and preference keys to keep saved settings and menu groups. The names, folder, Homebrew formula and MCP commands have changed. The new formula installs separately. If you have the old tap, use the fully qualified names below. Keep the old installation until you have checked Bento. Running both versions can cause shortcut conflicts and shared preferences.

Finish pending undo in AppTrail and save any needed ClipTrail text before quitting the old apps. Open Bento from the new folder. If the launcher sees a running copy elsewhere, quit that copy first. Recheck macOS permissions. Replace old MCP executable paths and tool names in your clients using the [per-app guide](SuiteAgents.md). No session is carried forward.

## Homebrew

This repository doubles as an external tap. Homebrew compiles the pinned source release using Apple’s developer tools. The six-app 2.4.9 release passed a clean Homebrew build in CI. Requires macOS 14 or later and a recent full Xcode installation. Tested on Apple silicon.

```sh
brew tap benschreiberca/bento https://github.com/benschreiberca/Bento.git
brew trust --formula benschreiberca/bento/bento-suite
brew install --formula benschreiberca/bento/bento-suite
bento-suite
```

Review the [formula](https://github.com/benschreiberca/Bento/blob/main/Formula/bento-suite.rb) before trusting it. The trust command is for Homebrew versions that require it. It applies to this formula, including future revisions. The suite builds locally with ad hoc signatures. To expose the complete folder in Finder, first check that the destination is free.

```sh
dest="$HOME/Applications/Bento Suite"
mkdir -p "$HOME/Applications"
if [ ! -e "$dest" ] && [ ! -L "$dest" ]; then
  ln -s "$(brew --prefix bento-suite)/libexec" "$dest"
fi
```

Keep the folder together so the launcher can verify its siblings. Use the stable Homebrew prefix for clients, such as `$(brew --prefix bento-suite)/libexec/BentoBar.app/Contents/MacOS/bentobar-mcp`. [Agent setup](SuiteAgents.md) describes the independent session switches.

### Updates and removal

Use `brew update` followed by `brew upgrade benschreiberca/bento/bento-suite`. The formula tracks released versions. New commits on main alone do not update your apps. macOS may request permission again when an app is rebuilt. Review clients after changing install method.

Quit all suite apps and remove any MCP registrations you no longer need. Run `brew uninstall benschreiberca/bento/bento-suite`. Remove the Finder link if you created it. Homebrew leaves preferences, manually installed copies and the external tap in place.

## macOS Installer

The [published release](https://github.com/benschreiberca/Bento/releases/latest) includes a verified Apple-silicon (arm64) installer package. It is unsigned and unnotarized and contains ad hoc signed apps; Homebrew builds from source locally. To build a package yourself, run `./package-suite.sh` from the project on a Mac with full Xcode and Python 3. The script builds the apps, checks their code signatures and MCP manifests, and creates a local installer in `.build/installers`. It verifies the unpacked payload and destination. Pass an existing trusted suite build directory as the only argument to package that build instead.

The installer targets `/Applications/Bento Suite` and requires administrator authorization. It cannot relocate bundles to the Desktop. It includes no installer scripts. Build on the target CPU architecture. This is an unsigned local package containing ad hoc signed apps. It is not notarized and macOS can decline to open a downloaded copy. For a distribution build, use Developer ID Application and Developer ID Installer identities and notarize the product.

## Manual build

Run `./build-suite.sh` and copy the entire `.build/Bento Suite` folder to a stable location. See the [README](../README.md) for tests and individual guides.
