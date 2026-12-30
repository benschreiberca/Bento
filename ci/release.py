"""Build the exact, checksummed source for both local Homebrew testing and release."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tarfile

catalog = Path("BentoVersions.json")
apps = {"Bento", "BentoBar", "BentoClean", "BentoClip", "BentoPower", "BentoSnap"}
out = Path(".build/release")


def versions():
    values = json.loads(catalog.read_bytes())
    if set(values) != apps or len(set(values.values())) != 1:
        raise ValueError("Expected six apps with one release version")
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", values["Bento"]):
        raise ValueError("Invalid version")
    return values


def prepare(number):
    values = versions()
    major, minor, patch = map(int, values["Bento"].split("."))
    if not 0 < number <= 999999999:
        raise ValueError("Invalid CI run number")
    version = f"{major}.{minor}.{max(number, patch + 1)}"
    catalog.write_text(json.dumps(dict.fromkeys(values, version), indent=2) + "\n")
    print(version)


def formula(url, archive):
    version = versions()["Bento"]
    if archive.name != f"Bento-{version}.tar.gz":
        raise ValueError("Wrong source archive")
    template = Path("ci/bento-suite.rb.in").read_text()
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    return template.replace("@URL@", url).replace("@VERSION@", version).replace("@SHA256@", digest)


def bundle():
    version = versions()["Bento"]
    out.mkdir(parents=True, exist_ok=True)
    prefix = "Bento-" + version
    archive = out / (prefix + ".tar.gz")
    # Use only tracked source, including the freshly stamped catalog. No .build,
    # user configuration, ignored files or local working tree extras.
    paths = subprocess.check_output(["git", "ls-files", "-z"]).decode().split("\0")
    with tarfile.open(archive, "w:gz") as tar:
        for path in sorted(filter(None, paths)):
            if not Path(path).is_file() or Path(path).is_symlink():
                raise ValueError(f"Unexpected file: {path}")
            tar.add(path, arcname=prefix + "/" + path, recursive=False)
    url = f"https://github.com/benschreiberca/Bento/releases/download/v{version}/{archive.name}"
    (out / "bento-suite.rb").write_text(formula(url, archive))
    (out / catalog).write_bytes(catalog.read_bytes())
    print(archive)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=["stamp", "bundle", "local-formula", "version"])
    parser.add_argument("number", nargs="?", type=int)
    args = parser.parse_args()
    if args.command == "stamp":
        prepare(args.number)
    elif args.command == "bundle":
        bundle()
    elif args.command == "local-formula":
        source = out / ("Bento-" + versions()["Bento"] + ".tar.gz")
        print(formula(source.resolve().as_uri(), source), end="")
    else:
        print(versions()["Bento"])
