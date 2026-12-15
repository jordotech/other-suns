#!/usr/bin/env python3
"""Choose a TestFlight version and write the build's What to Test notes."""

from pathlib import Path
import re
import subprocess
import sys


def git(*args):
    return subprocess.check_output(["git", *args], text=True).strip()


def plan(version, mode, notes_path, previous):
    if not re.fullmatch(r"(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*)){2}", version):
        sys.exit("Set MARKETING_VERSION to major.minor.patch.")

    record = git("log", "--first-parent", "-1", "--format=%B",
                 "--grep=^chore: record TestFlight build [0-9]*$")
    source = re.search(r"^TestFlight-Source: ([0-9a-f]{40})$", record, re.MULTILINE)
    if source:
        previous = source[1]
    if re.fullmatch(r"[0-9a-f]{40}", previous) and subprocess.run(
        ["git", "merge-base", "--is-ancestor", previous, "HEAD"], stderr=subprocess.DEVNULL
    ).returncode == 0:
        history = [f"{previous}..HEAD"]
    else:
        history = ["-10", "HEAD"]

    features = {}
    fixes = {}
    for subject in git("log", "--no-merges", "--format=%s", *history).splitlines():
        match = re.fullmatch(r"(feat|fix|perf)(?:\([^)]+\))?!?:\s+(.+)", subject)
        if match:
            title = re.sub(r"\s+\(#\d+\)$", "", match[2]).strip()
            if title:
                section = features if match[1] == "feat" else fixes
                section[title[0].upper() + title[1:]] = None

    sections = [heading + "\n" + "\n".join(f"• {title}" for title in items)
                for heading, items in [("New features", features), ("Fixes and improvements", fixes)] if items]
    notes = "\n\n".join(sections) or "Maintenance build. No new features or fixes to test."
    Path(notes_path).write_text(notes + "\n", encoding="utf-8")

    major, minor, patch = map(int, version.split("."))
    if mode == "auto" and features:
        return f"{major}.{minor + 1}.0"
    if mode == "auto" and fixes:
        return f"{major}.{minor}.{patch + 1}"
    return version


if __name__ == "__main__":
    version, mode, notes_path, *previous = sys.argv[1:]
    print(plan(version, mode, notes_path, previous[0] if previous else ""))
