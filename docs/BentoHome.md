# Bento Launcher · preview

Bento Launcher is the home for BentoClean, BentoSnap, BentoClip, BentoBar and BentoPower. **Back to Bento Launcher** opens it from each utility. Closing the launcher leaves the utilities running.

## Install or update this preview

The Homebrew formula still installs the stable release. This branch builds Bento Launcher 2.2.1, BentoBar 2.2.2 and BentoClip 2.3.0 alongside BentoClean and BentoSnap 2.2.0 for macOS 14 or later. Optional BentoPower 0.5.2 can also run on its own on macOS 12 or later. Use a recent Xcode installation and run these commands from a clean checkout of this branch.

~~~sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
./build-suite.sh
./build-power.sh
./test-suite.sh
./test-launcher-access.sh
./test-power.sh
ditto ".build/power/BentoPower.app" ".build/Bento Suite/BentoPower.app"
open ".build/Bento Suite/Bento Launcher.app"
~~~

For an Apple silicon-only copy, use `.build/power/arm64/BentoPower.app` as the source in the copy step above. Keep the universal build for Intel Macs. For a lasting installation, copy the complete built folder to an unused location in Applications. Keep the apps together. Avoid merging it into a link managed by Homebrew. The local installer created by **package-suite.sh** contains the five core apps. Add the separately built BentoPower alongside them if desired. The launcher also looks for a standalone BentoPower in the user and system Applications folders. Ad hoc signatures check integrity and do not certify a publisher.

If an older launcher is running, quit it first. **Switch…** offers to quit an older utility and open the installed copy. Save clipboard entries, finish cleanup work and check active Keep Awake sessions first. The switch never forces an app to quit. Previous MCP sessions end on quit. Recheck system permissions after replacing a build.

## Read the app list

The launcher compares installed versions with the included catalog at startup. **Check for Updates** fetches [the preview catalog](../BentoVersions.json) from GitHub and remembers the last successful check. The request contains no app inventory. GitHub receives ordinary connection metadata. If the check fails, use the saved or included versions as a reference. Version links lead to this guide. Updates require a manual build or installation.

**Not installed** means the launcher could not find a recognized bundle in the expected locations. **Other copy open** identifies a running app outside the selected installation. Right-click an installed row to reveal it in Finder or copy its MCP server path.

## Manage MCP

**Activate MCP for All** starts a session for the launcher and each installed utility in one click. Closed utilities start their services in the background and wait to load their windows until you open them. Hiding the launcher with Command-H releases its dashboard when no prompts or operations need it. MCP stays connected. The count includes the launcher. **Turn All Off** ends the sessions without opening closed apps. The buttons do not register clients or grant macOS permissions. Starting BentoClip 2.3 for the first time also enables recording and registers it to open at login. An individual app’s access ends when it quits. Failed attempts are listed by name, and the other apps keep their individual results.

Each individual switch applies to one app. Turning one on shows the tools it exposes and asks for local confirmation. If needed, the app opens first. Turn the switch off to end the session. The launcher’s own switch is in the footer. Register the server path once in a compatible local client. See [client setup](SuiteAgents.md).

A running utility reports its own state through a separate, local management connection. It checks the connecting executable against the expected launcher and the launcher checks the utility. An older copy can show read-only status when its local endpoint can be verified. Use **Switch…** to manage the new copy. **MCP unknown** means that access could not be confirmed. Check the active app directly or quit it to end its session.

The management connection provides no agent tools. An MCP client cannot use the launcher to grant itself access to another app. While a session is on, any process running under the same Mac user can call that app’s MCP tools. The client may send results to its provider.
