#!/usr/bin/env python3
"""Exercise the real local shipping recipes with fake Apple tools and a local Git remote."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    repo = root / 'repo'
    repo.mkdir()
    bin_dir = root / 'bin'
    bin_dir.mkdir()
    key_dir = root / 'private keys'
    key_dir.mkdir()
    key_path = key_dir / 'AuthKey_fixture.p8'
    key_path.write_text('synthetic key')
    events = root / 'events.jsonl'
    env = dict(os.environ, PATH=f'{bin_dir}:{os.environ["PATH"]}',
               APP_STORE_CONNECT_API_KEY='fixture', ISSUER_ID='fixture-issuer',
               API_PRIVATE_KEYS_DIR=str(key_dir), EVENTS=str(events))

    def git(*args):
        return subprocess.check_output(['git', *args], cwd=repo, text=True, stderr=subprocess.DEVNULL).strip()

    def commit(message):
        git('add', '.')
        git('commit', '--allow-empty', '-m', message)
        return git('rev-parse', 'HEAD')

    shutil.copy(ROOT / 'justfile', repo)
    project = (ROOT / 'project.yml').read_text()
    project = re.sub(r'MARKETING_VERSION: *"[^"]+"', 'MARKETING_VERSION: "1.0.0"', project)
    project = re.sub(r'CURRENT_PROJECT_VERSION: *"[^"]+"', 'CURRENT_PROJECT_VERSION: "53"', project)
    (repo / 'project.yml').write_text(project)
    (repo / 'scripts').mkdir()
    for name in ['plan-testflight-release.py', 'record-testflight-release.py']:
        if (ROOT / 'scripts' / name).exists():
            shutil.copy(ROOT / 'scripts' / name, repo / 'scripts')
    mock = bin_dir / 'mock'
    mock.write_text('''#!/usr/bin/env python3
import json, os, re, sys
from pathlib import Path
name = Path(sys.argv[0]).name
a = sys.argv[1:]
with open(os.environ['EVENTS'], 'a') as f: f.write(json.dumps([name, *a]) + '\\n')
if name == 'xcodebuild':
    if '-showBuildSettings' in a:
        p = Path('project.yml').read_text()
        value = lambda key: re.search(key + r': *"([^"]+)"', p)[1]
        print(json.dumps([{'target':'OtherSuns', 'buildSettings': {
            'PRODUCT_BUNDLE_IDENTIFIER':'com.jordotech.othersuns',
            'MARKETING_VERSION':value('MARKETING_VERSION'),
            'CURRENT_PROJECT_VERSION':value('CURRENT_PROJECT_VERSION')}}]))
    if '-exportArchive' in a:
        Path('build/Other Suns.ipa').touch()
elif name == 'xcrun':
    if '--upload-app' in a:
        if not Path(a[a.index('--file') + 1]).exists(): sys.exit('upload: no such file')
        sys.exit(int(os.environ.get('FAIL_UPLOAD', '0')))
    print('fixture-jwt')
elif name == 'swift':
    sys.stdin.read()
    if '--notes-file' not in a:
        print(max(int(a[4]), 99) + 1)
''')
    mock.chmod(0o755)
    for name in ['xcodegen', 'xcodebuild', 'xcrun', 'swift']:
        (bin_dir / name).symlink_to(mock)
    (repo / '.gitignore').write_text('build/\n')
    subprocess.run(['git', 'init', '--bare', '-q', str(root / 'origin.git')], check=True)
    git('init', '-q', '-b', 'main')
    git('config', 'user.name', 'Release test')
    git('config', 'user.email', 'release@example.invalid')
    source = commit('feat: previously shipped')
    commit(f'chore: record TestFlight build 53\n\nTestFlight-Source: {source}')
    source = commit('feat: show the article image')
    git('remote', 'add', 'origin', str(root / 'origin.git'))
    git('push', '-u', 'origin', 'main')

    def ship(recipe='release', fail=False):
        result = subprocess.run(['just', recipe], cwd=repo, env=dict(env, FAIL_UPLOAD=str(int(fail))),
                                capture_output=True, text=True)
        if result.returncode and not fail:
            raise AssertionError(result.stdout + result.stderr)
        return result

    def archives():
        return [row for row in map(json.loads, events.read_text().splitlines())
                if row[0] == 'xcodebuild' and 'archive' in row]

    def exports():
        return [row for row in map(json.loads, events.read_text().splitlines())
                if row[0] == 'xcodebuild' and '-exportArchive' in row]

    failed = ship(fail=True)
    assert failed.returncode != 0
    assert 'MARKETING_VERSION=1.1.0' in archives()[-1], archives()[-1]
    export = exports()[-1]
    for flag, value in [
        ('-authenticationKeyPath', str(key_path)),
        ('-authenticationKeyID', 'fixture'),
        ('-authenticationKeyIssuerID', 'fixture-issuer'),
    ]:
        assert flag in export and export[export.index(flag) + 1] == value, export
    assert git('rev-parse', 'HEAD') == source, 'A failed upload must not record a release.'
    ship()
    assert 'MARKETING_VERSION=1.1.0' in archives()[-1]
    assert 'CURRENT_PROJECT_VERSION=100' in archives()[-1]
    assert 'TestFlight-Source: ' + source in git('log', '-1', '--format=%B')
    assert 'MARKETING_VERSION: "1.1.0"' in (repo / 'project.yml').read_text()
    assert git('rev-parse', 'HEAD') == git('rev-parse', 'origin/main')
    ship('release')
    assert 'MARKETING_VERSION=1.1.0' in archives()[-1], 'Do not bump twice for the same features.'
    commit('fix: preserve the image on reopening')
    git('push')
    ship('release-external')
    assert 'MARKETING_VERSION=1.1.1' in archives()[-1]
    promoted = json.loads(events.read_text().splitlines()[-1])
    assert promoted[-4:] == ['com.jordotech.othersuns', '1.1.1', '102', '--promote-external'], promoted
    git('switch', '-c', 'feature-uat')
    commit('feat: an unfinished experiment')
    git('push', '-u', 'origin', 'feature-uat')
    source = git('rev-parse', 'HEAD')
    ship('testflight')
    assert 'MARKETING_VERSION=1.1.1' in archives()[-1]
    assert git('rev-parse', 'HEAD') == source, 'UAT must not record a release on the feature branch.'

    account_env = dict(env, APP_STORE_CONNECT_API_KEY='', ISSUER_ID='')
    subprocess.run(['just', 'export'], cwd=repo, env=account_env, check=True, capture_output=True, text=True)
    assert not any(arg.startswith('-authenticationKey') for arg in exports()[-1])

    key_path.unlink()
    export_count = len(exports())
    missing_key = subprocess.run(['just', 'export'], cwd=repo, env=env, capture_output=True, text=True)
    assert missing_key.returncode != 0 and 'App Store Connect key file' in missing_key.stderr
    assert len(exports()) == export_count
    print('Local shipping checks passed, including authenticated export and Xcode account fallback.')
