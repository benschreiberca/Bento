# Connecting Bento to local MCP clients

The launcher and each app have independent local stdio servers. Register the executables for the utilities you actually use. They work with clients that can launch a local MCP process. A hosted client requiring a remote HTTP endpoint needs a separate integration. Bento provides no network relay.

The five core apps offer 30 tools. BentoPower adds two read-only tools. In the [preview launcher](BentoHome.md), use each row’s MCP switch to review access or turn it off. Use **Activate MCP for All** to start sessions for the launcher and all installed utilities together. **Turn All Off** ends them. These actions are available only from the launcher window. Right-click a row for the current server path. Each session starts off. Registration alone grants no access.

## BentoBar example

1. Launch BentoBar. Choose **MCP off · Set Up…**. Review the commands and copy the executable path.
2. Register the executable with your client. These examples use the stable Homebrew path. For a manual or Installer copy, use the path shown in the app. Choose either example, or use your client's local server configuration.
3. In BentoBar choose **Enable for This Session**. Refresh the client's tools if necessary.
4. Try “Create a Design group, add Preview and switch to names with icons.” The request uses the installed app catalog, group creation, shortcut membership and style operations.
5. Click **Turn Off** beside MCP or quit the utility to disconnect. Closing a utility window can leave the menu bar app running. Quitting Bento ends only the launcher session.

```sh
codex mcp add bentobar -- "$(brew --prefix bento-suite)/libexec/BentoBar.app/Contents/MacOS/bentobar-mcp"
claude mcp add --transport stdio bentobar -- "$(brew --prefix bento-suite)/libexec/BentoBar.app/Contents/MacOS/bentobar-mcp"
```

| App | Binary in its Contents/MacOS folder | Available commands |
| --- | --- | --- |
| Bento Launcher | `bento-mcp` | `bento_status` lists the utilities and running state. `bento_request_open` requests local confirmation for an app by name. |
| [BentoBar](BentoBar.md) | `bentobar-mcp` | Nine commands for installed apps, visibility, divider, timing, styles, groups, ordering and shortcuts |
| [BentoClip](BentoClip.md) | `bentoclip-mcp` | Three commands for status, pause and settings. No clip contents or recording start. |
| [BentoSnap](BentoSnap.md) | `bentosnap-mcp` | Five commands for status, shortcuts, layouts, apply and undo. Window actions require window control and macOS Accessibility. |
| [BentoClean](Agents.md) | `bentoclean-mcp` | Eleven commands for inventory, review, settings and locally confirmed requests |
| BentoPower | `bentopower-mcp` | Two read-only commands for status and usage profiles. |

## Trust boundary

The servers use separate Unix sockets in private per-app directories. While enabled, **any process running as the same Mac user** can make these calls. Your chosen client may send results to its model provider. Enable only the tools you need. Agent clients cannot turn on another app’s agent access or grant OS permissions.

BentoBar agents can read the installed app catalog and change or delete shortcut groups. These settings persist. They cannot click other apps’ icons or launch shortcuts. BentoSnap agents can change shortcut assignments and move the focused window when window control is on. A clipboard agent cannot read history. BentoClean’s local confirmation remains required for Trash and undo.
