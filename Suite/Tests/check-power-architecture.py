"""Verify every shipped Mach-O, including command-line helpers, before running it."""
import json
import plistlib
import subprocess
import sys
from pathlib import Path

contents = Path(sys.argv[1]) / "Contents"
variant = sys.argv[2]
expected = {"universal": {"arm64", "x86_64"}, "arm64": {"arm64"}}[variant]
with (contents / "Info.plist").open("rb") as fp:
    info = plistlib.load(fp)
assert info.get("LSRequiresNativeExecution") is True, "BentoPower must require native execution"
assert info["CFBundleIdentifier"] == "local.bento.BentoPower"
assert info["CFBundleExecutable"] == "BentoPower"
assert info["CFBundleShortVersionString"] == json.loads(Path("BentoVersions.json").read_text())["BentoPower"]
assert info["LSMinimumSystemVersion"] == "12.0"
found = set()
for path in contents.rglob("*"):
    assert not path.is_symlink(), f"Unexpected link in bundle: {path}"
    if not path.is_file():
        continue
    kind = subprocess.check_output(["/usr/bin/file", "-b", str(path)], text=True)
    if "Mach-O" not in kind:
        continue
    architectures = set(subprocess.check_output(["lipo", "-archs", str(path)], text=True).split())
    assert architectures == expected, f"{path} has unexpected architectures {architectures}"
    for cpu in architectures:
        commands = subprocess.check_output(["otool", "-arch", cpu, "-l", str(path)], text=True)
        assert "minos 12.0" in commands, f"Monterey target missing for {path} ({cpu})"
    found.add(path.relative_to(contents).as_posix())
assert found == {"MacOS/BentoPower", "MacOS/bentopower-mcp"}, found
print("PASS native launch policy, all executable architectures and Monterey targets:", variant)
