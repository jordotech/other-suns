#!/usr/bin/env python3
"""Check which build files clean-build-files.py deletes, in a synthetic home and repository."""

from datetime import datetime, timedelta
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile

SCRIPT = Path(__file__).resolve().parent / "clean-build-files.py"

with tempfile.TemporaryDirectory() as directory:
    top = Path(directory).resolve()
    repo = top / "repo"
    derived = top / "home/Library/Developer/Xcode/DerivedData"
    (repo / "scripts").mkdir(parents=True)
    shutil.copy(SCRIPT, repo / "scripts")
    (repo / "project.yml").write_text("name: Fixture\n")

    def git(*args):
        subprocess.check_call(["git", "-C", repo, "-c", "user.name=Fixture",
                               "-c", "user.email=fixture@example.com", *args],
                              stdout=subprocess.DEVNULL)

    git("init", "-q", "-b", "main")
    git("commit", "-q", "--allow-empty", "-m", "Start")
    git("worktree", "add", "-q", "--detach", top / "idle")
    git("worktree", "add", "-q", "--detach", top / "busy")
    (top / "clone").mkdir()

    def build_files(folder, checkout, days):
        (folder / "Build").mkdir(parents=True)
        used = datetime.now() - timedelta(days=days)
        with (folder / "info.plist").open("wb") as file:
            plistlib.dump({"WorkspacePath": f"{checkout}/Fixture.xcodeproj",
                           "LastAccessedDate": used}, file)
        for path in [folder / "Build", folder / "info.plist", folder]:
            os.utime(path, (used.timestamp(), used.timestamp()))
        return folder

    gone = [
        build_files(derived / "Fixture-gone", top / "removed", 0),
        build_files(derived / "Fixture-idle", top / "idle", 9),
        build_files(top / "idle/build/dd", top / "idle", 9),
    ]
    kept = [
        build_files(derived / "Fixture-primary", repo, 9),
        build_files(repo / "build/RunDerivedData", repo, 9),
        build_files(derived / "Fixture-busy", top / "busy", 0),
        build_files(top / "busy/build/dd", top / "busy", 0),
        build_files(derived / "Fixture-clone", top / "clone", 9),
        build_files(derived / "Another-gone", top / "removed", 9),
        derived / "Fixture-logs",
        top / "idle/build/App.xcarchive",
    ]
    for folder in kept[-2:]:
        folder.mkdir()

    def clean(*args):
        subprocess.check_call(["python3", repo / "scripts/clean-build-files.py", *args],
                              env={**os.environ, "HOME": str(top / "home")},
                              stdout=subprocess.DEVNULL)

    clean()
    assert all(folder.exists() for folder in gone + kept), "a dry run deleted something"
    clean("--delete")
    assert not any(folder.exists() for folder in gone), [f for f in gone if f.exists()]
    assert all(folder.exists() for folder in kept), [f for f in kept if not f.exists()]

print("Build file cleanup checks passed.")
