#!/usr/bin/env python3
"""Verify the current release locally, or compare it to the public Sparkle update."""
import argparse
import hashlib
from pathlib import Path
import plistlib
import subprocess
import tempfile
import xml.etree.ElementTree as ET


def run(*args):
    subprocess.run(args, check=True, timeout=95)


def download(url, target):
    run("curl", "-fsSL", "--retry", "2", "--max-time", "25", "--proto", "=https",
        "--proto-redir", "=https", "-o", target, url)


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--published", action="store_true", help="also verify the public downloads")
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
dist = root / "dist"
app = dist / "Magpie.app"
feed = root / "appcast.xml"
sign_update = root / ".build/artifacts/sparkle/Sparkle/bin/sign_update"
info = plistlib.loads((root / "Magpie/Info.plist").read_bytes())
version = info["CFBundleShortVersionString"]
build = info["CFBundleVersion"]
tag = "v" + version
base = f"https://github.com/Good-Feels/magpie/releases/download/{tag}/"
namespace = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"
bundle = plistlib.loads((app / "Contents/Info.plist").read_bytes())
for key in ("CFBundleIdentifier", "CFBundleShortVersionString", "CFBundleVersion",
            "SUPublicEDKey", "SUFeedURL", "SUScheduledCheckInterval"):
    assert info[key] == bundle[key], key
assert bundle["CFBundleIdentifier"] == "com.goodfeels.magpie"
assert (app / "Contents/Resources/ReleaseNotes.md").read_bytes() == (
    root / f"docs/releases/{version}.md").read_bytes()
run("codesign", "--verify", "--deep", "--strict", app)
run("spctl", "--assess", "--type", "execute", "--verbose", app)
run("codesign", "--verify", "--strict", dist / "Magpie.dmg")
run("xcrun", "stapler", "validate", dist / "Magpie.dmg")
run("spctl", "--assess", "--type", "open", "--context", "context:primary-signature",
    "--verbose", dist / "Magpie.dmg")
run(sign_update, "--verify", feed)
items = ET.parse(feed).findall("./channel/item")
versions = [i.findtext(namespace + "version") for i in items]
assert versions.count(build) == 1 and int(build) == max(map(int, versions)), versions
item = items[versions.index(build)]
assert item.findtext(namespace + "shortVersionString") == version
assert item.findtext(namespace + "minimumSystemVersion") == bundle["LSMinimumSystemVersion"]
enclosure = item.find("enclosure")
dmg = dist / "Magpie.dmg"
assert enclosure.get("url") == base + dmg.name
assert int(enclosure.get("length")) == dmg.stat().st_size
run(sign_update, "--verify", dmg, enclosure.attrib[namespace + "edSignature"])
digest = hashlib.sha256(dmg.read_bytes()).hexdigest()
checksum = dist / "Magpie.dmg.sha256"
assert checksum.read_text().split() == [digest, dmg.name]
print(f"Verified {tag} ({build}) {digest}", flush=True)

if args.published:
    with tempfile.TemporaryDirectory() as tmp:
        for url, path in [(bundle["SUFeedURL"], feed), (base + dmg.name, dmg),
                          (base + checksum.name, checksum)]:
            target = Path(tmp) / path.name
            download(url, target)
            assert target.read_bytes() == path.read_bytes(), f"Public file differs: {url}"
            print(f"Verified public {url}", flush=True)
