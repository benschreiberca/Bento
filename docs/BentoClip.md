# BentoClip 2.3

**Timeout: Never.** BentoClip saves new text copies on this Mac until you delete them. History and pins survive closing the window, quitting, logging out and restarting. Earlier versions kept clips only in memory. Save any text you need from those sessions before quitting the old app.

BentoClip starts recording automatically and registers to **Open at login** on its first launch. The amber clipboard in the menu bar opens your recent copies. Gray pause bars mean capture has stopped. Choose **Pause** before copying private information. Pausing lasts across restarts until you choose **Resume**. Starting or resuming skips the current clipboard. Uncheck **Open at login** to stop automatic launch. If macOS needs approval, choose **Review Login Items…**.

- Press **⌘F** to search the whole history, click a row to read the full text or select **Pinned** to see your favorites. **Clips per page** controls how many results appear at a time. **Show More** reveals older results. Changing the page size never deletes clips.
- Choose **Copy** or a recent or pinned menu item to put plain text on this Mac’s clipboard. Paste with **⌘V**. BentoClip never types into other apps.
- Use the trash icon to delete one entry. **Clear All…** deletes every saved entry, including pins, after confirmation. Neither action changes the system clipboard.
- Select **Exclude Apps…** to add apps, or use the minus button to remove an exclusion. Changes apply to future copies. Remove existing clips separately.

## Privacy and storage

The local SQLite database lives in `~/Library/Application Support/BentoClip/History/`. It is restricted to your Mac user account and has no separate encryption. Processes with access to your account may read it. Backups may retain earlier copies. Storage grows as you save more text. If history becomes unavailable, recording stops. Check free space and permissions, then choose **Retry**.

BentoClip checks for changes roughly every 0.6 seconds. Rapid copies can be missed. It keeps nonblank plain text up to 64 KiB per copy. Identical text moves to the top and keeps its pin. Items marked concealed, temporary or automatically generated are skipped. BentoClip checks the frontmost app and a source identifier when supplied. App switching, background copies and missing or inaccurate markers make exclusions imperfect. **Unmarked secrets can still be recorded.**

On macOS 15.4 and later, select the pasteboard status in the footer to review the system setting. macOS may ask about access when a new copy arrives. System Settings may list BentoClip only after the first prompt. Denying access stops capture. Allowing access restores automatic capture unless you paused it yourself.

## Optional local MCP

Use **MCP off · Set Up…** to find the bundled executable and enable this session. Any process running as your Mac user can call the tools while enabled. Choose **Turn Off** or quit to disconnect.

| Tool | Available operations |
| --- | --- |
| `bentoclip_status` | Read capture state, pasteboard access, page size and the fixed timeout of `never`. |
| `bentoclip_pause` | Pause recording until you resume it locally. |
| `bentoclip_settings` | Set the display `limit` to 10, 25, 50, 100 or 200 clips per page. The old `minutes` argument is rejected. |

The tools cannot return clip text, search history, copy items, delete history, change app exclusions, grant permission or start or resume recording.
