# BentoPower for a Linux home server

Copy this folder to the laptop running Linux directly. Use the Mac app if Linux runs in a VM under macOS. Requires Python 3.8 or newer. No package installation or network listener is needed.

Run **python3 bentopower.py** to see battery readings, an estimate of full capacity relative to design, and the charging thresholds the kernel actually reports. An unsupported battery remains in monitoring mode. The Mac's model year does not guarantee a writable charge limit.

## Charging on AC

Run **sudo python3 bentopower.py server** to review a proposed 70% stop and 60% restart. With only a stop control, the restart point stays automatic. Choose a larger outage reserve with **sudo python3 bentopower.py server --stop 80 --start 70** if supported. Type APPLY at the local prompt to save the originals and request the change. Verify the driver values after every reboot or charger change. Charging may remain above the new ceiling until the battery level drops naturally. No scheduled discharging or firmware writes are used.

Run **sudo python3 bentopower.py restore** to restore the thresholds recorded on first use in /var/lib/bentopower. Restore before replacing a battery. Avoid running more than one charging manager at once. If the driver rejects a change, the tool attempts to restore the preceding values and reports incomplete rollback.

## Lid and outages

Check that the battery is healthy and the case is undamaged. Ensure airflow and test the workload with the lid open first. Arrange low-battery shutdown in the host OS and verify a local recovery path. The lid rule alone will not protect a server when power fails while the lid is already closed.

On systems using systemd-logind, **sudo python3 bentopower.py lid-on-ac** proposes an AC lid override in /etc/systemd/logind.conf.d/80-bentopower.conf. **sudo python3 bentopower.py restore-lid** removes only that unchanged file. Both require explicit confirmation. Reboot when convenient. The tool never restarts your session or changes battery-mode and docked rules, idle timeouts, thermal safeguards or shutdown policy.

Check loginctl and systemd-inhibit --list for other lid handlers. Test remote access with the lid closed on AC, then after the normal idle timeout. Check heat and test outage behavior with supervision before unattended use. A dock, desktop environment or firmware can override the rule. Automatic restart after power returns is hardware dependent.

[Linux power supply interface](https://www.kernel.org/doc/Documentation/ABI/testing/sysfs-class-power) · [systemd lid policy](https://www.freedesktop.org/software/systemd/man/257/logind.conf.html)
