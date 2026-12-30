# Bento for macOS

**Small, independent tools for everyday friction on your Mac. Native first, local by design, optional agent access.**

Bento started with a familiar problem: the little tasks you repeat dozens of times a day require too many separate utilities and too much attention. Finding an app's leftover files, arranging windows, retrieving something you copied, navigating the menu bar and keeping a long download awake should be quick. Bento gives each job a focused tool and brings them together in one launcher.

<img src="docs/images/bento-family.png" width="800" alt="Bento's family of six macOS application icons">

## Meet the suite

| App | Why it exists | What works |
| --- | --- | --- |
| [Bento Launcher](docs/BentoHome.md) | One place to see, open and manage your utilities. | App status, versions, update checks, individual or suite-wide MCP session switches. |
| [BentoClean](docs/BentoClean.md) | Uninstalling an app should not leave a trail of clutter. | Review likely related files, inspect and select paths, confirm moving them to Trash, undo the latest batch. |
| [BentoSnap](docs/BentoSnap.md) | Get your windows where you need them without dragging borders. | 13 layouts, configurable shortcuts and Undo; macOS Accessibility required for window control. |
| [BentoClip](docs/BentoClip.md) | Retrieve useful text you copied earlier without repeating work. | Search, pin and copy text from local persistent history; pause, exclusions and deletion. **Recording is on by default** in this release: review exclusions and pause before handling sensitive text. |
| [BentoBar](docs/BentoBar.md) | Make crowded menus useful again. | Named shortcut groups, a movable divider, quick access, activity, network and CPU/storage dashboards. |
| [BentoPower](docs/BentoPower.md) | Know what affects your battery and keep intentional work awake. | Usage profiles, battery and power readings, task-based Keep Awake; optional standalone build. |
| [BentoVoice 0.2](Voice/README.md) · iPhone prototype | Teach dictation how you write instead of correcting the same mistakes forever. | Adjustable custom keyboard, swipe typing, on-device Apple Speech where supported, voice-only mode, portable formatting preferences and training review. **Separate source prototype**, not part of the macOS installer or an App Store release. |

<img src="docs/images/bentovoice-0.2-simulator.png" width="300" alt="BentoVoice 0.2 running in an isolated iPhone simulator, showing adjustable keyboard, Train and Dictate controls">

*BentoVoice 0.2 running on a clean iPhone simulator; actual UI, not a concept render.*

The macOS utilities are independently runnable. Use the launcher, close it, or ignore it entirely. BentoVoice explores the same principles on iPhone; downloadable Parakeet/Whisper, device benchmarking and desktop voice clients are future work.

## Why local MCP?

A useful agent should be able to help arrange your workspace without receiving blanket access to your computer. Each of the six Mac apps exposes its own narrowly scoped, optional Model Context Protocol server. You can enable only the apps you need from Bento Launcher, or manage them individually.

```text
                      Bento Launcher
                status · versions · consent
                 /      /    |     \     \
             Clean   Snap   Clip   Bar   Power
                each has an independent app + local MCP
                                     ↑
                        compatible local client (stdio)
```

There are 32 declared tools across the six local servers. They are off at launch. The transport is a private local socket with a stdio bridge, not an internet endpoint. The client remains responsible for what it sends to a model provider; other processes under the same Mac account can call an enabled server. Clipboard contents are never exposed to MCP, cleanup actions require local confirmation, and window control still needs macOS Accessibility. [See tool scopes and setup](docs/SuiteAgents.md).

The launcher is deliberately not a gateway that can grant agents unlimited permissions. This is a design choice: people should be able to use Bento without AI, and turn AI access off without losing the tool.

## Try it

**macOS 14+** and recent full Xcode. The [release page](https://github.com/benschreiberca/Bento/releases) shows the current published, tested suite; the Homebrew formula follows it. The 2.4 source series contains six Mac apps. BentoVoice builds separately on iOS 18+.

```sh
brew tap benschreiberca/bento https://github.com/benschreiberca/Bento.git
# Review the formula before trusting it; this command is needed only for recent Homebrew versions.
brew trust --formula benschreiberca/bento/bento-suite
brew install --formula benschreiberca/bento/bento-suite
bento-suite
```

[Install and upgrade guide](docs/Installation.md) · [BentoVoice Xcode demo](Voice/README.md) · [Source releases](https://github.com/benschreiberca/Bento/releases)

The Mac installer is unsigned and unnotarized; apps have ad hoc signatures, not an Apple publisher identity. Homebrew builds locally. Review the source and formula first. Use the supported local installation route if macOS declines a downloaded package. No paid subscription or cloud relay is required by Bento.

## How it is built

- Swift, SwiftUI and AppKit for the native Mac utilities; shared UI, app identity and version catalog, and a separate executable for each MCP bridge. BentoClip stores plaintext history in a per-user local SQLite database; exclusions are best-effort and unmarked secrets may still be recorded.
- Python for packaging checks and the optional Linux power utility; immutable, checksummed release assets and a Homebrew tap.
- Swift and SwiftUI/UIKit for the independent iPhone companion and keyboard extension. A Foundation-only `VoiceCore` package separates swipe decoding and personal formatting rules from speech recognition. No cloud inference fallback, recording archive or third-party model is bundled in 0.2.

For developers, start here:

```sh
./build-suite.sh
./test.sh
./test-agent.sh
./test-suite.sh
./test-launcher-access.sh
open ".build/Bento Suite/Bento Launcher.app"
# Full local release verification:
bash ci/verify.sh
# Independent voice core tests:
bash Voice/check.sh
```

Every Mac suite release builds and tests all six apps together, checks MCP behavior, expands and verifies the installer, and builds the exact source in a fresh Homebrew tap. A successful main-branch run publishes new release assets and advances both the version catalog and formula. A failed check leaves the update channels unchanged. This coordinated release approach avoids mixing incompatible app and bridge versions, while preserving independent runtime permissions.

[Architecture and delivery](docs/Delivery.md) · [Design principles](docs/Design.md) · [Current state](docs/Current-State.md) · [Performance](docs/Performance.md) · [Roadmap](docs/Vision.md)

## Project status and contributions

The Mac utilities are working native tools and the 2.4 suite has passed automated build, installer, MCP and Homebrew checks. Compatibility and permissions vary across actual Macs; physical shortcut use and long-term resource behavior need continued real-world testing. BentoVoice is a source demo: its keyboard, local learning and standard/linked target compile are a foundation, not claims of parity with Apple's swipe decoder or availability in every app. Contributions, issue reports and reproducible test cases are welcome. Please don't include private clipboard history, dictated messages, credentials, device identifiers or system logs with personal information in bug reports.

MIT-licensed source; see [LICENSE](LICENSE). The Voice lexicon preserves its upstream notice under [Voice/Lexicon-notice.txt](Voice/Lexicon-notice.txt).
