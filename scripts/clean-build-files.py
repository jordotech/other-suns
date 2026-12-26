#!/usr/bin/env python3
"""Delete the Xcode and Simulator build files that this project's worktrees leave behind.

Lists what it would delete; pass --delete to delete it. It takes:
- DerivedData in ~/Library whose checkout no longer exists
- DerivedData, there or in build/, of linked worktrees unused for IDLE_DAYS

It keeps the primary checkout's files, archives, IPAs, and the simulators themselves.
Everything it deletes is a cache that the next build makes again.
"""

from datetime import datetime, timedelta, timezone
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys

IDLE_DAYS = 3
ROOT = Path(__file__).resolve().parents[1]


def info(folder):
    try:
        return plistlib.loads((folder / "info.plist").read_bytes())
    except (OSError, plistlib.InvalidFileException):
        return {}


def idle(folder):
    """True when neither Xcode's own record nor the files show recent use."""
    times = [datetime.fromtimestamp(path.stat().st_mtime, timezone.utc)
             for path in [folder, *folder.iterdir()] if path.exists()]
    opened = info(folder).get("LastAccessedDate")
    if opened:
        times.append(opened.replace(tzinfo=timezone.utc))
    return max(times) < datetime.now(timezone.utc) - timedelta(days=IDLE_DAYS)


def candidates():
    project = re.search(r"^name: (\S+)", (ROOT / "project.yml").read_text(), re.M)[1]
    listing = subprocess.check_output(
        ["git", "-C", ROOT, "worktree", "list", "--porcelain"], text=True)
    # Git lists the primary checkout first.
    linked = [Path(line.removeprefix("worktree ")).resolve()
              for line in listing.splitlines() if line.startswith("worktree ")][1:]

    for folder in sorted((Path.home() / "Library/Developer/Xcode/DerivedData").glob(f"{project}-*")):
        workspace = info(folder).get("WorkspacePath")
        if not workspace:
            continue
        checkout = Path(workspace).parent
        if not checkout.exists():
            yield folder, f"{checkout} is gone"
        elif checkout.resolve() in linked and idle(folder):
            yield folder, f"{checkout} is idle"

    for checkout in linked:
        for folder in sorted((checkout / "build").glob("*")):
            # Only DerivedData has a Build folder, whatever -derivedDataPath called it.
            if (folder / "Build").is_dir() and not folder.is_symlink() and idle(folder):
                yield folder, f"{checkout} is idle"


def main():
    delete = sys.argv[1:] == ["--delete"]
    if sys.argv[1:] and not delete:
        sys.exit("Usage: clean-build-files.py [--delete]")
    total = 0
    for folder, reason in list(candidates()):
        size = int(subprocess.check_output(["du", "-sk", folder], text=True).split()[0])
        if delete:
            shutil.rmtree(folder)
        total += size
        print(f"{size / 1024 ** 2:6.1f} GB  {folder}  ({reason})")
    print(f"{total / 1024 ** 2:6.1f} GB {'deleted' if delete else 'to delete; pass --delete'}")


if __name__ == "__main__":
    main()
