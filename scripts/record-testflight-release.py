#!/usr/bin/env python3
"""Record an uploaded local main build without staging unrelated changes."""
from pathlib import Path
import re
import subprocess
import sys


def git(*args):
    return subprocess.check_output(['git', *args], text=True).strip()


def record(source, base_version, version, build):
    if not re.fullmatch(r'[0-9a-f]{40}', source) or not re.fullmatch(r'[1-9][0-9]*', build):
        sys.exit('Invalid uploaded source or build number.')
    if not re.fullmatch(r'(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*)){2}', version):
        sys.exit('Invalid uploaded marketing version.')
    if git('branch', '--show-current') != 'main' or git('status', '--porcelain') or git('rev-parse', 'HEAD') != source:
        sys.exit('Build uploaded, but checkout changed during shipping. Release was not recorded; do not upload again before reconciling it.')
    git('fetch', 'origin', 'main')
    git('merge', '--ff-only', 'FETCH_HEAD')
    project = Path('project.yml')
    content = project.read_text()
    version_pattern = r'(?m)^(    MARKETING_VERSION: *")([0-9.]+)(" *)$'
    build_pattern = r'(?m)^(    CURRENT_PROJECT_VERSION: *")([0-9]+)(" *)$'
    current_version = re.search(version_pattern, content)
    current_build = re.search(build_pattern, content)
    if not current_version or not current_build:
        sys.exit('Build uploaded, but project.yml version settings could not be found.')
    if current_version[2] != base_version or int(current_build[2]) >= int(build):
        sys.exit('Build uploaded, but main has newer release settings. Refusing to overwrite them.')
    content = re.sub(version_pattern, lambda m: m[1] + version + m[3], content, count=1)
    content = re.sub(build_pattern, lambda m: m[1] + build + m[3], content, count=1)
    project.write_text(content)
    git('commit', '--only', '-m', f'chore: record TestFlight build {build}\n\nTestFlight-Source: {source}', '--', 'project.yml')
    git('push', 'origin', 'HEAD:main')
    print(f'Recorded TestFlight {version} ({build}) from {source}.')


if __name__ == '__main__':
    record(*sys.argv[1:])
