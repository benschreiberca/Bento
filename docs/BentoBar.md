# BentoBar

BentoBar runs independently. Closing its window leaves the menu control available. Quit BentoBar to remove its menu items and end its MCP session.

## Automatic grouping

New installations start with **One menu** and **Auto-group menu apps** on. BentoBar checks running apps at launch, on app changes and when you open the dashboard. It watches for changes to the local menu positions file and checks standard status item preferences. These are clues to menu ownership, so hidden or former menu apps can appear and some helpers may be missed. BentoBar skips Apple and Bento controls and keeps your existing groups, order and pins.

New shortcuts go into **Menu Bar** unless the app already belongs to a group. Renaming the group keeps it connected. Removing a shortcut keeps it out of automatic grouping until you add it back. Deleting the automatic group turns off discovery. Turn it on again in the preview or with the `autoGroup` setting in `bentobar_settings`.

Grouping creates shortcuts. macOS separately controls the original icons. **Manage original icons…** opens the system controls for hiding or restoring them.

## Make a dropdown

1. Click **New Group**, give it a short name and use **Add Apps** to choose its contents. Select a group in the sidebar to edit it. Each group shows how many of its visible apps are running.
2. Choose **Icons**, **Names** or **Both** for individual dropdowns. Choose **One menu** to put all groups under the BentoBar icon. Click the symbol beside the group name to change it.
3. Try the dropdown in the preview. It uses the same commands as the menu bar. The preview shows BentoBar’s own items. macOS determines the final position and available space. Use the arrows to reorder groups and members.
4. Click a tile to open or show an app. Use **…** to pin the app, hide its windows or reveal it in Finder. Background helpers may only offer Finder. A menu-only app might have no window to show.
5. Use **In menu** to show or hide the group. The eye changes which members appear in the dropdown. These choices leave the original macOS icons alone.

## Customize a dashboard

Look for the mint and violet tiles beside two sliders on a coral panel. A left chevron replaces the sliders when the divider is collapsed. Click a group icon or the main BentoBar symbol. Right-click for the classic menu. The dashboard shows up to seven group cards across and wraps more groups onto new rows. Each card shows a running count plus app icons, CPU use or download speed. Smaller screens and large collections use more compact cards. Click a card to focus its dashboard and app list while the other cards stay visible.

The focused list shows each app’s installed version, running state, uptime and main process memory where available. A dash means the reading is unavailable. Uptime measures time since launch, including sleep. Memory is the main process’s resident size and excludes helper processes. Group totals include only measured members and can include shared pages, so they can differ from Activity Monitor. An app in multiple groups appears in each of those groups.

Apps appear in a vertical list by default. The layout button beside **All / Running** switches between rows and a grid of app tiles. Each group remembers its own choice. Pins move to the front of the panel without changing the order in the editor. Hidden apps stay out of search. Type part of a name in the search field at the top and press Return to open the first available match.

Use the sliders beside search or the editor’s **Widget** picker to choose a dashboard.

| Dashboard | What it shows | Quick actions |
| --- | --- | --- |
| Network | Combined download and upload speeds on this Mac, excluding loopback and VPN tunnel interfaces. These are device totals, independent of the apps in the group. | Open Network Settings or copy the latest rates. |
| CPU & storage | Mac-wide CPU usage and available space on the volume containing the home folder. | Open Storage Settings or copy the latest readings. |
| App activity | Total main process memory and the three largest measured apps in the group. | Filter to running apps and use each app’s action menu. |

Automatic mode recognizes Network, Network Monitoring, Network Monitors, Utilities, System Stats and System by name. Other groups default to App activity. While the panel is open, visible Network and Utilities groups share one sampling loop. CPU and traffic update every second, app details every three seconds and storage every 15 seconds. Switching groups keeps the last 30 graph readings. The charts use lightweight vector paths. Closing the panel stops sampling and releases the chart views. Readings stay in memory and are never sent to MCP clients. Copying replaces the current clipboard contents.

## Hide duplicate icons

Try the dropdown first. Choose **Hide Originals…** in the group and open Menu Bar settings. Under **Allow in the Menu Bar**, turn off the originals you want to hide. Restore them by turning those switches back on. The macOS setting persists when a group is removed or BentoBar quits. Some apps only offer a switch in their own preferences. If you need a menu-only app’s custom controls, leave its icon enabled.

Optional **Hide Selected** and **Restore Selected** actions require Accessibility access. Keep the English Menu Bar settings pane open. BentoBar looks for unique, exact switch labels and checks each value after a change. If it says **Check in Settings**, inspect that icon manually. Settings layouts and available controls vary by macOS version. Group menus provide shortcuts and window actions. Third-party menu widgets stay in their original apps.

## Hide a section temporarily

Open the sliders button beside the style picker and enable **Use a movable divider**. Hold Command and drag the divider to the left of your group menus. Collapsing it pushes everything on its left out of view, including unrelated icons. Use **Shift-Command-H** or the divider settings to expand it. Choose a delay of 1–120 seconds for automatic collapse, or zero for manual control. The divider starts expanded when in use. macOS may limit the space available.

## Optional MCP access

Use **MCP off · Set Up…** in the footer to copy the local bridge path and enable access for this session. Agents with access can read the installed app catalog and edit groups and settings. They cannot open an application, rearrange macOS icons, or enable their own access. Disabling BentoBar’s divider is separate from turning off MCP.

| Tool | Inputs and result |
| --- | --- |
| `bentobar_status` | Read all settings, allowed symbols, group IDs, shortcuts and visibility. |
| `bentobar_apps` | Optional `search` returns matching names and bundle IDs. |
| `bentobar_settings` | Set any of `enabled`, `divider`, `collapsed`, `delay` (0–120 seconds), `style` (`compact`, `names`, `icons`, `both`). |
| `bentobar_create_group` | Supply a unique `name` of 1–24 characters. Returns `groupID`. Up to 24 groups. |
| `bentobar_edit_group` | Supply `groupID` and change `name`, `symbol`, `visible`, `position`, `layout` (tiles or rows), or `widget` (auto, apps, network or utilities). |
| `bentobar_delete_group` | Supply `groupID` to remove the group and its shortcuts. |
| `bentobar_add_app` | Supply `groupID` and an installed `bundleID`. |
| `bentobar_edit_app` | Supply `groupID`, `bundleID` and a new `position`, `pinned` or `visible` value. |
| `bentobar_remove_app` | Supply `groupID` and `bundleID` to remove the shortcut. |

Positions start at 1 and include hidden entries. Invalid edits leave the previous settings intact.
