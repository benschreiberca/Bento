# Bento 2.0.0 · Current state

**Preview branch** · See [Bento Launcher and BentoPower](BentoHome.md) for the 2.2.1 preview, individual and suite-wide MCP controls and manual updates. The stable release is described below.

December 22, 2026 · [Install](Installation.md) · [Vision](Vision.md)

Bento ships as five independently runnable Mac apps in one folder. Use the launcher or open any utility directly. The four utilities work with the launcher closed. This release carries forward the existing Trail tools under their Bento names.

| App | A first check you can try | Current limit |
| --- | --- | --- |
| Bento | Open a utility and check its running indicator. | The launcher opens verified siblings. It cannot grant permissions for another app. |
| [BentoClean](BentoClean.md) | Sort by last use, review files and deselect all. No removal is required. | Spotlight dates can be missing or stale. Review the paths yourself. Shared files may belong to other apps. Undo lasts for the latest batch in this session. |
| [BentoSnap](BentoSnap.md) | Allow Accessibility, enable window control and try a half-screen layout followed by Undo. | Some windows reject sizing. Shortcut conflicts are possible. |
| [BentoClip](BentoClip.md) | Start recording, copy a harmless phrase, search for it and pause. | Plain text only. Defaults to 50 clips and one hour. Even pinned entries expire and all history clears on quit. |
| [BentoBar](BentoBar.md) | Make a group, add two apps and try the four menu styles. | Groups contain shortcuts. The divider hides a section of the bar. It cannot operate other apps’ icons. Available space varies by display. |

## What has been checked

- **Build and packaging.** The local Apple Silicon build and expanded installer payload passed checks for all five identities, versions, icons, code signatures and MCP tool lists.
- **Installed apps.** Homebrew built 2.0.0 from the GitHub source archive. The formula tests passed. All five installed apps finished launching individually on an Apple Silicon Mac. These startup checks left system permissions unchanged.
- **Core behavior.** Tests cover file matching and selection, Trash and restore using temporary fixtures, window geometry, text history rules, group editing and launcher bundle validation.
- **Agent access.** Tests cover disabled access, local message handling and the nine BentoBar commands using an isolated connection. All five servers advertise 30 tools in total. See [agent setup and limits](SuiteAgents.md).

The tests do not establish compatibility with every app, screen or permission configuration. Before replacing your daily utilities, try the checks above on your own setup. Pay particular attention to display changes, shortcut conflicts, pasteboard privacy prompts and menu bar space.

## Distribution

The source is [MIT licensed](../LICENSE). The Mac UI uses SwiftUI and AppKit with Swift throughout the apps. Homebrew builds from source. A local Installer package can also be built. Apps are ad hoc signed and the local installer is unsigned and unnotarized. There is no bundled network relay or account requirement.

[Shared design](Design.md) · [Performance measurement](Performance.md) · [Back to Bento](../README.md)
