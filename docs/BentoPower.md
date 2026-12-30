# BentoPower · Battery Management and Keep Awake

December 26, 2026 · Preview 0.5.2. Separate from the macOS 14+ Bento 2.0.0 Homebrew package.

## What works in this preview

Build with `./build-power.sh` using Xcode with both Intel and Apple silicon Swift libraries. Run `./test-power.sh` to check the signatures, supported architectures, minimum macOS version and MCP tools.

- **Apple silicon only** · `.build/power/arm64/BentoPower.app` contains native arm64 versions of the app and its MCP helper. Use this copy on Apple silicon when you want to exclude Intel code from both executables.
- **Universal** · `.build/power/BentoPower.app` runs on Intel Macs with macOS Monterey or later and on Apple silicon. Use this build when transferring the app to an Intel laptop.

Both builds request native execution through [Launch Services](https://developer.apple.com/documentation/bundleresources/information-property-list/lsrequiresnativeexecution). The app and helper are locally signed without Developer ID or notarization. Install one copy and quit any older version before switching. Quitting ends Keep Awake and MCP sessions. A previous notification alone does not identify the component that invoked Rosetta. [Apple’s compatibility guide](https://support.apple.com/en-us/102527) explains how to check the Intel-based Apps list on macOS 27.

### Battery Management (⌘1)

Choose Home server, Headless Mac, At my desk, Everyday or Travel on the main page. Each profile explains three recommendations and links to relevant actions. **Battery settings** opens macOS controls. A service warning, serious thermal pressure or a missing battery reading takes priority over normal advice. Changing profiles leaves Keep Awake sessions alone.

From Everyday, BentoPower suggests At my desk when at least 90% of two or more hours of observed use was on external power in the past day. The suggestion excludes gaps longer than 11 minutes and never changes your profile for you. The secondary sidebar links open Battery health, Charge history, Linux server and Agent access. Click the charge indicator or the health summary to see detailed readings.

### Keep Awake (⌘2)

Start with **what should end the session**. From the Bento lightning bolt in the menu bar, choose **Until a download finishes…** or **Until an app quits…**. Quick timers, extension by 15 minutes and Stop are available there too. One session or automatic rule runs at a time.

- **Download finishes** is the default. Click **Choose download…**, select a file, check the named task (for example, “Until Project.zip finishes downloading”) and click **Keep Mac awake**. The picker lists visible .crdownload, .download and .part items in Downloads, newest first. Refresh the list or use **Browse…** for another folder. macOS may ask for Downloads access when you open the picker.
- **App quits** lets you pick a running app or browse for one. Keep Awake ends when that app quits.
- **Time’s up** accepts a duration of 1–1,440 minutes or a specific date and time. **I stop it** keeps the session going until you stop it or a safeguard intervenes.
- **A rule says so** follows external power, active charging, an external display, a running or frontmost app, a mounted drive or a daily time range. Rules can resume while BentoPower is running. Overnight schedules work. They cannot wake a sleeping Mac.

BentoPower checks download file names and metadata locally when requested. It does not inspect file contents or browser history. It watches the selected item for a rename or deletion, with a 15-second fallback check. If the same file appears under its expected final name, BentoPower reports completion. A cancellation, move, loss of access or different browser finalization method can also end the session without confirming success. Paused or abandoned downloads that leave a temporary file behind can keep the Mac awake until you stop the session. Downloads without a recognized temporary item are unsupported.

The display can sleep by default. Turn on **Also keep the display on** for presentations. Unplugging ends a manual session by default and pauses an external-power-only rule. Optional battery use has a 25% default reserve, adjustable from 20% to 60%. A battery service warning, serious thermal pressure or missing power or thermal readings end a session.

Closing the window keeps Keep Awake and any enabled read-only MCP session active. Choose **MCP on · Turn Off** in the menu bar to disconnect. Quitting releases the request and clears the rule. Sessions prevent idle sleep only. They do not override closing the lid, an explicit Sleep command or screen locking. BentoPower does not simulate mouse input or change persistent macOS sleep settings.

Developers can run `./test-power-session.sh` on external power to check short-lived system and display requests with macOS, including expiry, extension, automatic activation and release. The test also creates temporary downloads to verify selection, completion, cancellation and filename privacy.

### Monitoring and platform limits

The app samples power every 15 seconds while running and refreshes battery health about every 30 minutes or on manual refresh. It records up to 24 hours of local charge samples at approximately five-minute intervals, with extra samples on power transitions. Clear removes the saved graph. System thermal state is separate from battery temperature. Capacity estimates appear only where comparable values are available.

macOS retains control over charging and lid sleep. On the Early 2015 13-inch Retina MacBook Pro (MacBookPro12,1), [Apple lists Monterey as the last compatible system](https://support.apple.com/en-us/108052). That model lacks Apple’s newer fixed charge limit. Check Optimized Battery Charging in Battery preferences if offered. Do not assume a 70% cap, lid override or unattended recovery.

The [Linux companion](../Linux/README.md) runs directly on the Linux host. It can set and restore driver-supported charge thresholds, and separately install or remove an AC lid rule on systemd. It does not set a shutdown policy, force discharging or guarantee automatic restart. It is tested against fixtures only.

The footer lets you enable two read-only, session-only MCP tools, `bentopower_status` and `bentopower_profiles`. Use the executable path shown in the setup sheet. Same-user processes can call the tools during an enabled session. Status includes the session mode and whether the Mac and display are held awake. It omits the watched app, drive and download. No readings are sent to a remote server by the app.

## Design goals and remaining hardware checks

The following describes the broader design. Time near full, a separate battery-temperature readout on macOS, managed outage shutdown and automatic boot recovery are outside this preview.

## First screen

Ask **How do you use this laptop?** Show the device and operating system above the choice. Keep the measured charge, reported maximum capacity, condition, cycle count, power source and thermal state visible as separate readings. Label each reading with its source and freshness. If a reading is missing, show “Unavailable”. Never turn a missing value into a green status. Distinguish battery temperature from system thermal pressure and room temperature.

Show the active charging policy independently of the suggested range. A charge graph should mark AC periods, time spent near full, and interruptions to external power. Start the graph empty. Use bounded local history with a clear control to delete it. An Intel laptop and an Apple silicon laptop must have distinct data, settings and permission states.

## Profile choices

| How the laptop is used | Proposed behavior | What must be verified |
| --- | --- | --- |
| Home server running Linux | Keep services awake on AC with the lid closed. Prefer a supported charging ceiling and reserve for outages. | Linux driver features, actual lid handler, cooling under load, shutdown on low power, boot and remote access after outage. |
| Headless Mac | Allow display sleep and optionally hold off idle sleep on AC. Release the hold on battery, quit or serious thermal pressure. | A macOS idle assertion cannot promise lid-closed operation. Use a ventilated, open-lid setup when closed-display operation is unavailable. |
| Desk with external display | Prefer Apple charging optimization or a supported charge limit. Keep normal display sleep. | Verify actual power, display, keyboard and pointing device setup before relying on closed-display mode. |
| Travel | Offer to stop an existing session and suggest a full charge before departure. | Show how to return to the previous policy. Preserve normal battery sleep protections. |

## Charging policy

For a plugged-in server, avoid routine forced discharge. If both thresholds are available, offer **resume below 60% and stop at 70%** as an adjustable example, with a higher reserve for outages. These values are a proposed preference, not a universal optimum. The adapter can continue powering the computer. A pack above the ceiling may remain above it until charge falls naturally.

Check capabilities before offering controls. If only a stop threshold exists, offer only the ceiling. If neither exists, show monitoring and guidance. Read back the values actually accepted by the driver after every change and after reboot. Preserve the original configuration for rollback. Do not write undocumented firmware keys, defeat thermal protections, or automate mains disconnection.

## Platform choices

- **Monterey.** The existing suite requires macOS 14. An Intel Monterey build needs a separately deployable macOS 12 target. Apple’s optimized charging can defer the last part of charging. Apple’s user-set charge limit requires a newer Apple silicon Mac. The UI should show which controls belong to macOS.
- **Linux on the laptop.** The code controlling the battery and lid must run on Linux. Inspect the internal battery’s power-supply attributes, including optional start and end thresholds. Confirm which service handles the lid. On systemd, docked behavior can override the external-power rule and a desktop may handle the event itself. Lid closure, idle timeout and an AC outage with the lid already closed are three separate tests.
- **Linux in a VM on macOS.** The Mac host owns power and sleep. A guest setting cannot reliably prevent host sleep.

## Server recovery proposal

Assume no graphical session on a Linux server. Provide an on-host terminal review and explicit apply and restore commands that can run over an existing administrative connection. Keep a read-only summary available without granting write access. A login session should never be required for an applied server policy to keep working.

Treat the battery as short-term backup during an outage. Recommend keeping services reachable until a safe shutdown reserve, then shutting down cleanly. Preserve earlier OS protections. Before enabling automatic actions, confirm the reserve against observed runtime under load and the time needed to stop services. Mark restart after power returns unverified until the firmware and the normal boot sequence have been tested. Never promise automatic recovery from a fully powered-off machine.

## Review before applying

Show a per-setting summary with **Available**, **Needs permission**, **Managed by OS**, **Unverified** or **Unavailable**. Show **Active** only after verification. Explain whether a change expires on quit, persists until reboot or stays after reboot. Require local confirmation for persistent changes. Include **Restore Previous Settings**. A failed change should identify which controls succeeded and offer recovery.

Use the [Bento design](Design.md) and an independent, session-only MCP switch. Start with status and profile previews. Do not expose power changes, permission grants or remote shutdown through agents. No network listener is required for local monitoring.

## Target acceptance checks

1. Identify the Intel MacBook model, host OS, available charger controls and battery condition. Keep all access read-only until the user applies a profile.
2. Check measurements against the OS, including an absent battery, missing sensors and stale values. Simulate unsupported settings, partial writes and driver rounding.
3. Test plugged-in idle and lid closure separately. Confirm actual network reachability and temperatures under a representative load. Keep a local recovery path while testing.
4. Confirm behavior on power loss and restoration, including a lid already closed. Retain low-battery shutdown protection. Verify no unwanted hold survives quitting or stopping a session.
5. Verify restoration, reboots and agent-off behavior before recommending unattended use.

## Technical references

- [Apple on Intel battery health management](https://support.apple.com/en-us/102588)
- [Apple on optimized charging and limits](https://support.apple.com/en-us/102338)
- [Apple on charge cycles](https://www.apple.com/batteries/why-lithium-ion/) and [heat](https://www.apple.com/batteries/maximizing-performance/)
- [Apple on idle sleep and lid closure](https://developer.apple.com/documentation/iokit/kiopmassertiontypepreventuseridlesystemsleep)
- [Linux power supply attributes](https://www.kernel.org/doc/Documentation/ABI/testing/sysfs-class-power)
- [systemd lid handling](https://www.freedesktop.org/software/systemd/man/257/logind.conf.html)
