# Utility family design

Bento Launcher is the home for the suite. Its cards show the installed utilities and their individual MCP switches. Each app owns a separate process and its own macOS permissions. Each utility remains usable independently. A user should be able to switch tools without relearning where to find settings, permission status, or the primary action.

## Icons

![The six app icons and four menu symbols](images/bento-family.png)

Keep the navy tray, mint upper tile and lavender lower tile in [the app artwork](../Icon.swift). Identify each utility with the shape and color of its right compartment. The launcher uses an open arrangement of compartments.

For menu bar controls, use `BentoMark.menu` with a descriptive accessibility label. Its two stacked tiles remain recognizable in monochrome beside the tool symbol. Preserve the tiles when the symbol changes to reflect recording, power or divider state. Bento Launcher and BentoClean need no permanent menu item.

## Shared presentation

The reference implementation is in [SuiteUI.swift](../SuiteUI.swift). The shared primitives are SuiteStyle, SuiteSymbol, SuiteSurface and SuiteStatus. Keep scanner-specific types separate from those primitives when moving them to a module.

| Element | Default | Behavior |
|---|---|---|
| Window | 1000 × 710 pt, minimum 860 × 570 | Resize the detail pane. Keep the sidebar and status strip stable. |
| Sidebar | 254 pt, regular material | Search first, Launcher second, local tools or apps below. Command-F focuses search. |
| Content | 20 pt outer inset, 12–16 pt between sections | Show a title, a summary and a primary action before the scrolling region. |
| Typography | System title, headline, body, callout, caption | Use monospaced digits for totals. Keep paths selectable with middle truncation and a full tooltip. |
| Surfaces | 12 pt corners, control background, 1 pt quaternary stroke | One surface per logical group. Rows use separators. |
| Category symbol | 27 pt tile, 8 pt corners, 13 pt SF Symbol | Match the icon with a text heading. Use consistent semantic colors. |
| Status | 28 pt bottom strip, 12 pt system text | Visible in launcher, detail and result screens. Link-style commands, accessible status text. |
| Actions | System accent, native buttons | Name the operation. Use an ellipsis if another decision follows. Reserve destructive styling for confirmation. |

Use system palette and materials for dark mode and light mode. Small colored symbols help distinguish categories. Blue identifies the app, indigo identifies data, orange indicates caches or attention, teal indicates saved state, purple indicates shared data. A dot always has an adjacent text status. Do not use green as a guarantee that deletion is safe.

## Layout contract

1. BentoClean lists installed apps with **Open** and **Review Files** as separate actions. A module may add a dedicated home view, but should retain the same sidebar and status strip.
2. The detail header gives identity, totals or activity, and close or refresh. Global actions stay visible above the scroll area. Group actions stay next to their group.
3. The action footer reports the exact selection. Show a lower bound or an unavailable indicator for partial measurements. Never infer that a missing last-use date means an app is unused.
4. The status strip displays effective permissions, agent access and a path to details. A conditional setup message explains why access is useful. Keep permission state separate from data-selection safeguards.
5. Opt in to agent access per launch. A user can shut it off in one action. Require local confirmation to launch an app or move or restore files. Document which settings and actions each enabled utility exposes directly.
6. Preserve keyboard navigation and VoiceOver labels. Test the minimum window, long localized strings, mixed access, empty results, asynchronous errors and reduced transparency.

## Applying the design

BentoClean uses the sidebar and review layout above. BentoSnap pairs shortcut settings with layout previews. BentoClip keeps pause and recording state visible alongside search. BentoBar keeps group controls close to their shortcuts. Each utility owns its permissions and MCP switch. See the [current capabilities](Current-State.md) and [future design priorities](Vision.md).
