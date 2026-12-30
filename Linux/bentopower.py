#!/usr/bin/env python3
"""Local Linux power profiles. No network connection, daemon or automatic writes."""
import argparse
import json
import os
import sys
from pathlib import Path

SUPPLY = Path("/sys/class/power_supply")
START = "charge_control_start_threshold"
END = "charge_control_end_threshold"
STATE = Path("/var/lib/bentopower")
LID = Path("/etc/systemd/logind.conf.d/80-bentopower.conf")
CONFIG = "# BentoPower: AC lid events only\n[Login]\nHandleLidSwitchExternalPower=ignore\n"


def read(path):
    try:
        return path.read_text().strip()
    except OSError:
        return None


def number(path):
    try:
        return int(read(path))
    except (TypeError, ValueError):
        return None


def batteries(root):
    return sorted(p for p in root.iterdir() if read(p/"type") == "Battery"
                  and read(p/"scope") != "Device" and read(p/"present") != "0")


def limits(battery):
    return number(battery/START), number(battery/END)


def reading(b):
    health = None
    for unit in ("energy", "charge"):
        full = number(b/(unit+"_full"))
        design = number(b/(unit+"_full_design"))
        if full and design and 0 < full <= design:
            health = round(100*full/design)
            break
    temp = number(b/"temp")
    return dict(battery=b.name, charge=number(b/"capacity"), status=read(b/"status"),
                health=health, cycles=number(b/"cycle_count"),
                battery_celsius=None if temp is None else temp/10,
                start=limits(b)[0], stop=limits(b)[1])


def put(path, value):
    path.write_text(str(value)+"\n")
    if number(path) != value:
        raise OSError(f"{path.name} did not accept {value}. Read back {number(path)}")


def restorable(battery):
    low, high = limits(battery)
    if high is None or (battery/START).exists() != (low is not None):
        raise ValueError("Missing or unreadable kernel limits. Monitoring only.")
    if not 1 <= high <= 100 or (low is not None and not 0 <= low < high):
        raise ValueError("Current thresholds cannot be safely restored. No changes made.")
    return low, high


def set_range(battery, start, end, write=put):
    low, high = restorable(battery)
    if (start is None) != (low is None) or not 1 <= end <= 100 or (
            start is not None and not 0 <= start < end):
        raise ValueError("Invalid or unsupported start/stop pair.")
    # Preserve ordering even when moving between two disjoint charge bands.
    edits = [(battery/END, high, end)]
    if low is not None:
        edits.insert(0 if start < high else 1, (battery/START, low, start))
    changed = []
    try:
        for path, old, new in edits:
            if old != new:
                changed.append((path, old))
                write(path, new)
        if limits(battery) != (start, end):
            raise OSError("Driver adjusted the requested thresholds")
    except OSError as err:
        for path, old in reversed(changed):
            try:
                if number(path) != old:
                    put(path, old)
            except OSError:
                pass
        if limits(battery) != (low, high):
            raise OSError(f"Rollback incomplete. Check {battery} before continuing.") from err
        raise


def lid(path, enable):
    if enable:
        path.parent.mkdir(exist_ok=True, parents=True)
        with path.open("x") as stream:
            stream.write(CONFIG)
    else:
        if path.is_symlink() or path.read_text() != CONFIG:
            raise ValueError("Unexpected lid file. No changes made.")
        path.unlink()


def show(b):
    d = reading(b)
    def fmt(key, suffix=""):
        return "Unavailable" if d[key] is None else str(d[key])+suffix
    pct = d["charge"]
    if pct is not None and 0 <= pct <= 100:
        cells = round(pct/5)
        print("["+"#"*cells+"-"*(20-cells)+"]", fmt("charge","%"), fmt("status"))
    print(b.name, "· Capacity estimate", fmt("health","%"), "· Cycles", fmt("cycles"),
          "· Battery", fmt("battery_celsius"," °C"))
    print("Driver thresholds · Start", fmt("start","%"), "· Stop", fmt("stop","%"))
    if d["stop"] is None:
        print("No readable stop threshold. Charging is managed by the hardware.")
    elif d["start"] is None:
        print("Home server suggestion · Stop at 70%. Start remains automatic.")
    else:
        print("Home server suggestion · Resume below 60%, stop at 70%. No forced discharge.")


def confirm(message):
    print(message)
    if os.geteuid() != 0:
        raise ValueError("Apply or restore locally with administrator access.")
    if not sys.stdin.isatty() or input("Type APPLY to confirm: ") != "APPLY":
        raise ValueError("Cancelled.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", nargs="?", default="status",
                        choices=["status","server","restore","lid-on-ac","restore-lid"])
    parser.add_argument("--battery", help="Battery name from status, for example BAT0")
    parser.add_argument("--stop", type=int, default=70)
    parser.add_argument("--start", type=int)
    args = parser.parse_args()
    if not sys.platform.startswith("linux") or not SUPPLY.is_dir():
        raise ValueError("Run on the Linux host with /sys/class/power_supply.")
    if args.action in ("lid-on-ac", "restore-lid"):
        if not Path("/run/systemd/system").is_dir():
            raise ValueError("Requires systemd-logind.")
        enable = args.action == "lid-on-ac"
        confirm("Install AC-only lid override. Check ventilation and outage protection first."
                if enable else "Remove the BentoPower lid override.")
        lid(LID, enable)
        print("File updated. Reboot when ready and verify actual lid behavior locally.")
        return
    packs = [b for b in batteries(SUPPLY) if not args.battery or b.name == args.battery]
    if not packs:
        raise ValueError("No matching internal battery found.")
    for b in packs:
        show(b)
    if args.action == "status":
        print("AC lid override file:", "installed" if read(LID)==CONFIG.strip() else "not detected",
              "· Effective sleep behavior unverified.")
        return
    if len(packs)!=1:
        raise ValueError("Choose exactly one battery with --battery.")
    b = packs[0]
    saved = STATE/(b.name+".json")
    low, high = restorable(b)
    if args.action == "server":
        start = args.start if args.start is not None else (None if low is None else args.stop-10)
        if not 60 <= args.stop <= 95 or (start is not None and
                (low is None or not 40 <= start <= args.stop-5)):
            raise ValueError("Use 60–95% stop and a supported start at least 5 points lower (minimum 40%).")
        confirm(f"Home server · Set start to {start if start is not None else 'automatic'} and stop to {args.stop}%.")
        if restorable(b) != (low, high):
            raise ValueError("Thresholds changed during review. Check status again.")
        STATE.mkdir(mode=0o700, exist_ok=True)
        if not saved.exists():
            with saved.open("x") as f:
                json.dump([low,high],f)
        set_range(b,start,args.stop)
    else:
        start,end = json.loads(saved.read_text())
        confirm(f"Restore saved thresholds {start}, {end} for {b.name}.")
        set_range(b,start,end)
        saved.unlink()
    print("Driver confirmed", limits(b), "· Check again after reboot.")


if __name__=="__main__":
    try:
        main()
    except (OSError,ValueError,EOFError) as e:
        sys.exit(f"BentoPower · {e}")
