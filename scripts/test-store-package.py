#!/usr/bin/env python3
"""Verify a Magpie Mac App Store export without installing or launching the app."""
import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import platform
import plistlib
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('package', type=Path)
args = parser.parse_args()
package = args.package.resolve()
out = root / 'test-results' / datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%SZ-store')
out.mkdir(parents=True)
print(out, flush=True)
team = 'HTPHAYLD9X'
bundle = 'com.goodfeels.magpie'


def run(*args):
    return subprocess.check_output(args, cwd=root, stderr=subprocess.PIPE, timeout=90)


def sha256(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()


def check(condition, check_name):
    if not condition:
        raise ValueError(check_name + ' failed')
    report['checks'].append(check_name)


report = dict(scenario='MAG-STORE-PACKAGE', status='failed', platform=platform.platform(),
              revision=run('git','rev-parse','HEAD').decode().strip(),
              script_sha256=sha256(Path(__file__)), package_sha256=sha256(package), checks=[])
try:
    signature = run('pkgutil', '--check-signature', package).decode()
    check('3rd Party Mac Developer Installer: Good Feels Inc (' + team + ')' in signature, 'installer identity')
    with tempfile.TemporaryDirectory() as work:
        expanded = Path(work) / 'contents'
        run('pkgutil', '--expand-full', package, expanded)
        apps = list(expanded.rglob('*.app'))
        check(len(apps) == 1 and apps[0].name == 'Magpie.app', 'single application')
        app = apps[0]
        run('codesign', '--verify', '--deep', '--strict', app)
        identity = subprocess.run(['codesign','-dv','--verbose=4',app], capture_output=True,
                                  text=True, check=True, timeout=30).stderr
        check('Authority=Apple Distribution: Good Feels Inc (' + team + ')' in identity, 'app signature')
        contents = app / 'Contents'
        info = plistlib.loads((contents / 'Info.plist').read_bytes())
        source = plistlib.loads((root / 'build/store/Info.plist').read_bytes())
        check(info['CFBundleIdentifier'] == bundle and info['LSApplicationCategoryType'] ==
              'public.app-category.productivity', 'bundle and category')
        check(all(source[k] == info[k] for k in ('CFBundleShortVersionString','CFBundleVersion')), 'version')
        report.update(version=info['CFBundleShortVersionString'], build=info['CFBundleVersion'])
        entitlements = plistlib.loads(run('codesign', '-d', '--entitlements', '-', '--xml', app))
        expected = plistlib.loads((root / 'Support/AppStore/Magpie.entitlements').read_bytes())
        expected.update({'com.apple.application-identifier':team+'.'+bundle,
                         'com.apple.developer.team-identifier':team})
        check(entitlements == expected, 'sandbox and signed entitlements')
        profile = plistlib.loads(run('security', 'cms', '-D', '-i', contents/'embedded.provisionprofile'))
        check(profile['Platform'] == ['OSX'] and profile['TeamIdentifier'] == [team] and
              profile['Entitlements']['com.apple.application-identifier'] == team+'.'+bundle and
              not profile.get('ProvisionedDevices') and not profile['Entitlements'].get('get-task-allow'),
              'Mac Store provisioning')
        binary = contents / 'MacOS/Magpie'
        check(set(run('lipo','-archs',binary).split()) == {b'arm64',b'x86_64'}, 'universal app')
        check(not any(k.startswith('SU') or k=='MIXPANEL_TOKEN' for k in info) and
              not any(any(k in path.name for k in ('Sparkle','Mixpanel','MagpieKeeper','LaunchAgents'))
                      for path in contents.rglob('*')), 'no direct updater, analytics or recovery agent')
        check((contents/'Resources/PrivacyInfo.xcprivacy').read_bytes() and
              plistlib.loads((contents/'Resources/PrivacyInfo.xcprivacy').read_bytes()) ==
              plistlib.loads((root/'Support/AppStore/PrivacyInfo.xcprivacy').read_bytes()), 'privacy manifest')
        check(b'https://good-feels.github.io/magpie/privacy.html' in binary.read_bytes(), 'privacy link')
    report['status'] = 'passed'
    print('PASS', report['scenario'], report['version'], report['build'])
except (ValueError, subprocess.SubprocessError, OSError, KeyError) as exc:
    report['failure'] = str(exc) if isinstance(exc, ValueError) else type(exc).__name__
    raise
finally:
    (out / 'results.json').write_text(json.dumps(report,indent=2)+'\n')
