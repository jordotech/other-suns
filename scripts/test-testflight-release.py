#!/usr/bin/env python3
"""Verify TestFlight version and notes planning with synthetic Git history."""

from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


with tempfile.TemporaryDirectory() as directory:
    repo = Path(directory)

    def git(*args):
        return subprocess.check_output(["git", "-C", repo, *args], text=True).strip()

    def commit(message):
        git("commit", "--allow-empty", "-m", message)
        return git("rev-parse", "HEAD")

    def plan(mode="auto", previous=""):
        notes = repo / "notes.txt"
        version = subprocess.check_output([
            "python3", ROOT / "scripts/plan-testflight-release.py", "1.0.2",
            mode, notes, previous,
        ], cwd=repo, text=True).strip()
        return version, notes.read_text()

    git("init", "-q", "-b", "main")
    git("config", "user.name", "TestFlight fixture")
    git("config", "user.email", "fixture@example.invalid")
    commit("feat: old feature")
    previous = commit("fix: already shipped")
    commit("chore: update CI credentials")
    assert plan(previous=previous) == ("1.0.2", "Maintenance build. No new features or fixes to test.\n")
    commit("fix(reader): keep the selected tab (#123)")
    assert plan(previous=previous) == ("1.0.3", "Fixes and improvements\n• Keep the selected tab\n")

    source = commit("feat(remix): reveal the original photo (#124)")
    assert plan(previous=previous) == (
        "1.1.0", "New features\n• Reveal the original photo\n\nFixes and improvements\n• Keep the selected tab\n",
    )
    assert plan("keep", previous)[0] == "1.0.2"

    unseen = commit("fix: preserve a discarded slot")
    commit(f"chore: record TestFlight build 74\n\nTestFlight-Source: {source}")
    assert plan()[1] == "Fixes and improvements\n• Preserve a discarded slot\n"
    commit(f"chore: record TestFlight build 75\n\nTestFlight-Source: {unseen}")
    assert plan()[0] == "1.0.2"

print("TestFlight release planning checks passed.")
