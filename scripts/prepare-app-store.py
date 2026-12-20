#!/usr/bin/env python3
"""Create and verify an unsigned local Mac App Store archive. No upload or installation."""
from datetime import datetime, timezone
import argparse
import json
from pathlib import Path
import plistlib
import subprocess

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--version", help="Marketing version for this local archive")
parser.add_argument("--build-number", type=int, help="Build number for this local archive")
args = parser.parse_args()
work = root / "build/store"
work.mkdir(parents=True, exist_ok=True)
info = plistlib.loads((root / "Magpie/Info.plist").read_bytes())
info = {k: v for k, v in info.items() if not k.startswith("SU") and k != "MIXPANEL_TOKEN"}
info["LSApplicationCategoryType"] = "public.app-category.productivity"
if args.version:
    info["CFBundleShortVersionString"] = args.version
if args.build_number:
    info["CFBundleVersion"] = str(args.build_number)
(work / "Info.plist").write_bytes(plistlib.dumps(info))


def run(*args, timeout=120):
    subprocess.run(args, cwd=root, check=True, timeout=timeout)


run("./scripts/generate-app-icon.sh")
run("xcodegen", "generate", "--spec", "project-store.yml")
project = root / "MagpieStore.xcodeproj"
resolved = project / "project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
resolved.parent.mkdir(parents=True, exist_ok=True)
lock = json.loads((root / "Package.resolved").read_text())
lock["pins"] = [p for p in lock["pins"] if p["identity"] in ("grdb.swift", "keyboardshortcuts")]
assert len(lock["pins"]) == 2
resolved.write_text(json.dumps(lock, indent=2) + "\n")
archive = work / datetime.now(timezone.utc).strftime("Magpie-%Y%m%dT%H%M%SZ.xcarchive")
run(
    "xcodebuild",
    "-project",
    project,
    "-scheme",
    "MagpieStore",
    "-configuration",
    "Release",
    "-derivedDataPath",
    work / "DerivedData",
    "-destination",
    "generic/platform=macOS",
    "-onlyUsePackageVersionsFromResolvedFile",
    "-archivePath",
    archive,
    "CODE_SIGNING_ALLOWED=NO",
    "archive",
    timeout=900,
)
contents = archive / "Products/Applications/Magpie.app/Contents"
plist = plistlib.loads((contents / "Info.plist").read_bytes())
assert plist["CFBundleIdentifier"] == info["CFBundleIdentifier"]
for key in ("CFBundleShortVersionString", "CFBundleVersion", "LSApplicationCategoryType"):
    assert plist[key] == info[key]
assert not any(k.startswith("SU") or k == "MIXPANEL_TOKEN" for k in plist)
assert not (contents / "Library/LaunchAgents").exists()
assert (contents / "Resources/AppIcon.icns").is_file()
assert (contents / "Resources/PrivacyInfo.xcprivacy").is_file()
assert not any(
    "Sparkle" in p.name or "Mixpanel" in p.name or "MagpieKeeper" in p.name for p in contents.rglob("*")
)
exe = contents / "MacOS/Magpie"
architectures = subprocess.check_output(["lipo", "-archs", exe], text=True).split()
assert set(architectures) == {"arm64", "x86_64"}, architectures
deps = subprocess.check_output(["otool", "-L", exe])
assert b"Sparkle" not in deps and b"Mixpanel" not in deps
print("PASS MAG-STORE unsigned universal archive", archive)
