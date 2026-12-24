#!/usr/bin/env python3
"""Package a signed, notarized Snip build and publish it as a GitHub release.

    python3 scripts/release.py

Requires the same signing environment as scripts/package.py, plus the GitHub
CLI authenticated for dsandor/snip. Creates tag v<VERSION> if needed.
"""
from __future__ import annotations

import hashlib
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
import package  # noqa: E402


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def main():
    try:
        archive, how = package.package(require=True)
    except (package.BuildError, subprocess.CalledProcessError) as exc:
        sys.exit("error: %s" % exc)
    if how != "signed and notarized":
        sys.exit("error: release build was not signed and notarized")

    version = package.VERSION
    tag = "v%s" % version
    notes = """## Snip {version}

macOS menu bar screenshot tool. Region capture, scrolling capture, and annotation.

### Install
1. Download **{name}**
2. Unzip and move **Snip.app** to Applications
3. Open Snip and allow Screen Recording when macOS asks
4. Quit Snip from the menu bar and open it again

### Checksums
```
zip  sha256  {digest}
```

Developer ID signed and notarized.
""".format(
        version=version,
        name=archive.name,
        digest=sha256(archive),
    )

    existing = subprocess.run(
        ["gh", "release", "view", tag, "--repo", "dsandor/snip"],
        capture_output=True,
        text=True,
    )
    notes_path = package.BUILD / "release-notes.md"
    notes_path.write_text(notes)
    if existing.returncode == 0:
        subprocess.run(
            ["gh", "release", "upload", tag, str(archive), "--clobber", "--repo", "dsandor/snip"],
            check=True,
        )
        subprocess.run(
            ["gh", "release", "edit", tag, "--notes-file", str(notes_path), "--repo", "dsandor/snip"],
            check=True,
        )
    else:
        subprocess.run(
            [
                "gh",
                "release",
                "create",
                tag,
                str(archive),
                "--repo",
                "dsandor/snip",
                "--title",
                "Snip %s" % version,
                "--notes-file",
                str(notes_path),
            ],
            check=True,
        )
    print("released %s  (%s)" % (tag, archive.name))


if __name__ == "__main__":
    main()
