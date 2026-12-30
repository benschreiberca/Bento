# Bento for macOS

**[Bento Launcher preview](docs/BentoHome.md)** brings five independent utilities together. Check versions, open an app or manage MCP for one app or the entire suite from one window. Return from any utility using **Back to Bento Launcher**.

<img src="docs/images/bento-family.png" width="800" alt="The six Bento apps and their four menu bar icons share two stacked tiles on the left.">

In this preview, [BentoClip 2.3](docs/BentoClip.md) opens at login, records automatically and keeps text on this Mac until you delete it.

This branch includes [BentoBar dashboards](docs/BentoBar.md) with a wide group overview, app uptime, memory, network rates and system readings, plus [BentoPower](docs/BentoPower.md). See [the delivery guide](docs/Delivery.md) for the full-suite build, tests and Homebrew release process. The screenshot below shows the older launcher.

[Current state](docs/Current-State.md) · [Installation](docs/Installation.md) · [Agent setup](docs/SuiteAgents.md) · [Design](docs/Design.md) · [Vision](docs/Vision.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/launcher-dark.png">
  <img alt="Bento launcher with cards for BentoClean, BentoSnap, BentoClip and BentoBar" src="docs/images/launcher-light.png" width="840">
</picture>

## What's in 2.0.0

| App | Former name | What you can do today |
| --- | --- | --- |
| **Bento** | Trail | See which utilities are running and launch them from one window. |
| [BentoClean](docs/BentoClean.md) | AppTrail | Sort installed apps by last use, review related files, move a selection to Trash and undo the last batch. |
| [BentoSnap](docs/BentoSnap.md) | WindowTrail | Assign shortcuts to 13 layouts and restore a window's previous position. |
| [BentoClip](docs/BentoClip.md) | ClipTrail | Search, pin and copy plain text from an in-memory history. Recording starts paused. |
| [BentoBar](docs/BentoBar.md) | BarTrail | Hide a section of the menu bar and organize app shortcuts in named menus. |

Upgrading from Trail? Finish any pending undo and save any clipboard text you need before quitting the old copies. Follow the [migration guide](docs/Installation.md#upgrading-from-trail-1x) for settings and agent paths.

## Install with Homebrew

Use macOS 14 or newer and recent Apple command line developer tools. Homebrew builds the last published source release. The 2.4 series packages the launcher and five utilities together using Xcode. Review the [formula](https://github.com/benschreiberca/Bento/blob/main/Formula/bento-suite.rb) before trusting it. Skip the trust step on older versions of Homebrew without that command.

```sh
brew tap benschreiberca/bento https://github.com/benschreiberca/Bento.git
brew trust --formula benschreiberca/bento/bento-suite
brew install --formula benschreiberca/bento/bento-suite
bento-suite
```

See [installation and updates](docs/Installation.md) for Finder access, local macOS Installer packages and removal.

## Permissions and agents

You choose when to grant system access. Each app has its own local MCP server, off at launch. The [32 available tools](docs/SuiteAgents.md) include nine for BentoBar. While a session is on, other processes running as your Mac user can call that app's tools. Your client may send results to its provider. BentoClip never exposes clipboard contents to agents.

## Build and test the preview

The apps use Swift, SwiftUI and AppKit. The tests also use Python 3. Run from the repository root on a Mac.

```sh
./build-suite.sh
./test.sh
./test-agent.sh
./test-suite.sh
./test-launcher-access.sh
open ".build/Bento Suite/Bento Launcher.app"
```

Keep all six apps together. Run `bash ci/verify.sh` for the full local validation including the installer. The launcher checks each app's identity and signature before opening it. Local ad hoc signatures check integrity without certifying a publisher. A rebuild may require macOS permission prompts again.

[Performance notes](docs/Performance.md) · [MIT license](LICENSE)
