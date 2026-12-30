# Bento Launcher · preview

Bento Launcher is the home for BentoClean, BentoSnap, BentoClip, BentoBar and BentoPower. **Back to Bento Launcher** opens it from each utility. Closing the launcher leaves the utilities running.

## Install or update this preview

The 2.4 series builds all six apps together. Homebrew follows the latest published version. The suite requires macOS 14 or later. BentoPower can also run independently on macOS 12 or later. See [delivery](Delivery.md) for the automated checks and release process.

~~~sh
bash ci/verify.sh
open ".build/Bento Suite/Bento Launcher.app"
~~~

On Apple silicon the suite includes the native arm64 Power app. A universal standalone build is also available in `.build/power`. The installer includes all six apps. Keep them in one folder. Avoid merging a manual copy into a Homebrew-managed link.

If an older launcher is running, quit it first. **Switch…** offers to quit an older utility and open the installed copy. Save clipboard entries, finish cleanup work and check active Keep Awake sessions first. The switch never forces an app to quit. Previous MCP sessions end on quit. Recheck system permissions after replacing a build.

## Read the app list

The launcher compares installed versions with the included catalog at startup. **Check for Updates** fetches [the release catalog](../BentoVersions.json) from GitHub and remembers the last successful check. The request contains no app inventory. GitHub receives ordinary connection metadata. If the check fails, use the saved or included versions as a reference. Version links lead to this guide. Homebrew users can run `brew update && brew upgrade benschreiberca/bento/bento-suite`.

**Not installed** means the launcher could not find a recognized bundle in the expected locations. **Other copy open** identifies a running app outside the selected installation. Right-click an installed row to reveal it in Finder or copy its MCP server path.

## Manage MCP

**Activate MCP for All** starts a session for the launcher and each installed utility in one click. Closed utilities start their services in the background and wait to load their windows until you open them. Hiding the launcher with Command-H releases its dashboard when no prompts or operations need it. MCP stays connected. The count includes the launcher. **Turn All Off** ends the sessions without opening closed apps. The buttons do not register clients or grant macOS permissions. Starting BentoClip 2.3 for the first time also enables recording and registers it to open at login. An individual app’s access ends when it quits. Failed attempts are listed by name, and the other apps keep their individual results.

Each individual switch applies to one app. Turning one on shows the tools it exposes and asks for local confirmation. If needed, the app opens first. Turn the switch off to end the session. The launcher’s own switch is in the footer. Register the server path once in a compatible local client. See [client setup](SuiteAgents.md).

A running utility reports its own state through a separate, local management connection. It checks the connecting executable against the expected launcher and the launcher checks the utility. An older copy can show read-only status when its local endpoint can be verified. Use **Switch…** to manage the new copy. **MCP unknown** means that access could not be confirmed. Check the active app directly or quit it to end its session.

The management connection provides no agent tools. An MCP client cannot use the launcher to grant itself access to another app. While a session is on, any process running under the same Mac user can call that app’s MCP tools. The client may send results to its provider.
