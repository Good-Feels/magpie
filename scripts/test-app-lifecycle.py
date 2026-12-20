#!/usr/bin/env python3
"""Run the native Magpie lifecycle, hotkey and paste fixtures on macOS."""
import argparse
from datetime import datetime, timezone
import hashlib
import os
from pathlib import Path
import plistlib
import platform
import subprocess
import tempfile
import uuid

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--check-public-title", action="store_true", help="Fetch only the published Magpie user guide in MAG-019")
parser.add_argument("--root-scratch", type=Path, default=root / ".build/regression-root")
args = parser.parse_args()
scratch = args.root_scratch.resolve()
products = scratch / "debug"
fixtures = root / "Tests/Fixtures"
keyboard = scratch / "checkouts/KeyboardShortcuts/Sources/KeyboardShortcuts"
sqlite = scratch / "checkouts/GRDB.swift/Sources/GRDBSQLite/module.modulemap"
objects = list((products / "ExecutableModules").glob("Magpie-*-testable.o"))
if len(objects) != 1 or not sqlite.exists():
    parser.error("Run scripts/test-regressions.py first with the same --root-scratch.")
out = root / "test-results" / datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ-lifecycle")
out.mkdir(parents=True)
print(out, flush=True)

with (out / "lifecycle.log").open("w") as log, tempfile.TemporaryDirectory() as directory:
    def run(argv, **options):
        print(subprocess.list2cmdline(list(map(str, argv))), file=log, flush=True)
        subprocess.run(argv, cwd=root, check=True, stdout=log, stderr=subprocess.STDOUT, **options)

    temp = Path(directory)
    run(["git", "rev-parse", "HEAD"], timeout=10)
    print(platform.platform(), file=log)
    for path in [Path(__file__), fixtures / "AppLifecycleFixture.swift", fixtures / "SimulatedHotKeys.swift",
                 fixtures / "PasteReceiver.swift", root / "Magpie/Info.plist", objects[0]]:
        print(path.name, hashlib.sha256(path.read_bytes()).hexdigest(), file=log)
    compiler = ["swiftc", "-swift-version", "5", "-parse-as-library", "-module-cache-path", scratch / "modules"]
    # Substitute only the Carbon adapter, leaving the pinned shortcut library's dispatcher intact.
    simulated = temp / "KeyboardShortcuts.o"
    run([*compiler, "-whole-module-optimization", "-emit-module", "-emit-module-path",
         temp / "KeyboardShortcuts.swiftmodule", "-module-name", "KeyboardShortcuts", "-emit-object",
         *sorted(p for p in keyboard.glob("*.swift") if p.name != "CarbonKeyboardShortcuts.swift"),
         fixtures / "SimulatedHotKeys.swift", "-o", simulated], timeout=90)

    contents = temp / "MagpieLifecycle.app/Contents"
    executable = contents / "MacOS/MagpieLifecycle"
    executable.parent.mkdir(parents=True)
    info = plistlib.loads((root / "Magpie/Info.plist").read_bytes())
    for key in ["MIXPANEL_TOKEN", "SUEnableDownloaderService", "SUEnableInstallerLauncherService"]:
        info.pop(key, None)
    info.update(CFBundleIdentifier="com.goodfeels.magpie.lifecycle." + uuid.uuid4().hex,
                CFBundleExecutable=executable.name, CFBundleName="Magpie Lifecycle QA",
                CFBundleDisplayName="Magpie Lifecycle QA", SUEnableAutomaticChecks=False,
                SUFeedURL="https://example.invalid/appcast.xml")
    (contents / "Info.plist").write_bytes(plistlib.dumps(info))
    run([*compiler, "-I", temp, "-I", products, "-F", products, "-Xcc", f"-fmodule-map-file={sqlite}",
         fixtures / "AppLifecycleFixture.swift", objects[0], simulated,
         *[products / (lib + ".o") for lib in ("GRDB", "ClipboardEngine", "MagpieKeeperCore", "Mixpanel")],
         "-lsqlite3", "-framework", "Sparkle", "-Xlinker", "-rpath", "-Xlinker", products,
         "-profile-generate", "-o", executable], timeout=90)
    run(["swiftc", "-module-cache-path", scratch / "modules", fixtures / "PasteReceiver.swift",
         "-o", temp / "PasteReceiver"], timeout=90)
    extra = ["--check-public-title"] if args.check_public_title else []
    run([executable, temp, "-SUEnableAutomaticChecks", "NO", *extra], timeout=35,
        env=dict(os.environ, CFFIXED_USER_HOME=directory, LLVM_PROFILE_FILE=directory + "/qa-%p.profraw"))
for line in (out / "lifecycle.log").read_text().splitlines():
    if line.startswith(("PASS ", "BLOCKED ")):
        print(line)
