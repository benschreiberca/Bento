# Where Bento is going

Bento should make everyday Mac tasks quicker while keeping each utility small enough to understand on its own. The launcher brings them together. Each app keeps its own off switch, permissions and optional agent connection.

This is a proposal in priority order. The [current state](Current-State.md) lists the features available today.

## 1. Make the existing apps dependable

Start with installation, upgrades from Trail, permission changes and recovery when a tool is turned off. Verify each app both independently and through the launcher. Check window restoration across displays, menu bar behavior on crowded screens and clipboard exclusions with real apps. Measure startup, idle energy and memory before introducing background work or another language.

Use the [shared design](Design.md) for consistent status strips and controls. Keep the release notes, setup instructions and supported MCP commands in step with each build. Expand once the core workflows hold up in daily use.

## 2. Improve the tools people already use

### BentoBar · Groups that show useful information

Make grouping easier with editable suggestions such as **Tasks** and **Agents**. Let people choose each menu’s icon, label and dropdown layout. A Tasks menu could summarize due items across connected task managers and open the original item. An Agents menu should distinguish an open app from a job actually running. Show activity only when an integration reports it, with a clear indication when data is unavailable or stale. Keep manual shortcuts available without integrations.

### BentoClip · A clipboard for pictures and text

Offer **Text**, **Images** and **Pinned** views. Show thumbnails, dimensions and a full preview before copying an image back at its original quality. Make image capture optional, bound memory by bytes as well as entry count, and make expiry and deletion easy to see. Preserve exclusions and keep images and text out of agent responses.

### BentoSnap · Record a shortcut by pressing it

Show the keys as they are pressed alongside a preview of the layout. Explain known conflicts before saving, offer a quick test and let people revert. Distinguish Bento assignments from shortcuts macOS declines to register. Use this interaction in BentoSnap before considering a separate keyboard utility.

## 3. Explore new apps after the core is stable

- **BentoKeys** could extend the shortcut recorder to actions beyond window management, with searchable bindings and clear app-specific scope.
- **[BentoVoice](BentoVoice.md)** has an independent iPhone 0.2 source prototype and could make specialized vocabulary easy to inspect. Pair what someone says with the intended spelling of names, acronyms and technical terms. Preview a sample transcript before and after correction and show exactly what vocabulary context goes to a local model. Make microphone use, retention and deletion visible.
- **BentoDisk**, **BentoStats** and **BentoCapture** are candidates for storage, system monitoring and capture workflows. Evaluate each against a concrete daily task before committing to it.

A future launcher overview could show which apps have agent access enabled. Authorization should stay inside each utility. Adding one tool should never silently expand access to another.
