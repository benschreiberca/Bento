"""Exercise the release gates against a local Git remote and a fake release client."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as temp:
    home = Path(temp)
    repo = home / "work"
    repo.mkdir()
    remote = home / "remote.git"
    tools = home / "tools"
    tools.mkdir()
    client = tools / "gh"
    client.write_text("""#!/bin/sh
set -eu
case "$2" in
  view) exit 1 ;;
  create) test "$3" = v2.4.23 && touch ../../.build/mock-publication ;;
  *) exit 2 ;;
esac
""")
    client.chmod(0o755)
    env = dict(PATH=f"{tools}:/usr/bin:/bin:/usr/sbin:/sbin", HOME=str(home),
               GITHUB_REPOSITORY="benschreiberca/Bento", GITHUB_REF="refs/heads/main",
               GITHUB_EVENT_NAME="push", GIT_CONFIG_NOSYSTEM="1")
    assert shutil.which("gh", path=env["PATH"]) == str(client)

    def run(*args, check=True, **overrides):
        return subprocess.run(args, cwd=repo, env={**env, **overrides}, check=check,
                              capture_output=True, text=True)

    run("git", "init", "-q", "--bare", str(remote))
    run("git", "init", "-q")
    run("git", "remote", "add", "origin", str(remote))
    (repo / "Formula").mkdir()
    (repo / "BentoVersions.json").write_text("{}")
    run("git", "add", "BentoVersions.json")
    run("git", "-c", "user.name=Test", "-c", "user.email=test@example.com",
        "commit", "-qm", "Fixture")
    env["GITHUB_SHA"] = run("git", "rev-parse", "HEAD").stdout.strip()
    run("git", "push", "origin", "HEAD:main")
    release = repo / ".build/release"
    release.mkdir(parents=True)
    (release / "BentoVersions.json").write_text('{"Bento":"2.4.23"}')
    (release / "bento-suite.rb").write_text("# fixture")
    manifest = run("shasum", "-a", "256", ".build/release/BentoVersions.json",
                   ".build/release/bento-suite.rb").stdout.replace(".build/release/", "")
    (release / "SHA256SUMS").write_text(manifest)
    publish = ("bash", str(root / "ci/publish.sh"))
    assert run(*publish, check=False, GITHUB_EVENT_NAME="pull_request").returncode != 0
    assert run(*publish, check=False, GITHUB_REF="refs/heads/test").returncode != 0
    (release / "bento-suite.rb").write_text("changed")
    assert run(*publish, check=False).returncode != 0
    assert not (repo / ".build/mock-publication").exists()
    (release / "bento-suite.rb").write_text("# fixture")
    run(*publish)
    assert (repo / ".build/mock-publication").exists()
    for asset in ("BentoVersions.json", "Formula/bento-suite.rb"):
        actual = run("git", "--git-dir", str(remote), "show", "main:" + asset).stdout
        assert actual == (release / Path(asset).name).read_text()
    assert "supersedes" in run(*publish).stdout
    print("PASS release gate, corrupt asset rejection, coordinated update and stale build rejection")
