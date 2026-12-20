#!/usr/bin/env python3
"""Check the locally built test bundle. Never launch the installed app. No copy or paste events."""
from pathlib import Path
import os, pty, selectors, subprocess, hashlib, time, json, plistlib, sys

root = Path(__file__).resolve().parents[1]
folder = Path(sys.argv[1]).resolve().parent
receipt = json.loads((folder / "package.json").read_text())
app = Path(receipt["app"])
exe = app / "Contents/MacOS/Magpie"
info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
assert app.resolve() == root / "build" / "Magpie Preview.app"
assert hashlib.sha256(exe.read_bytes()).hexdigest() == receipt["test_binary_sha256"]
assert info["CFBundleIdentifier"] == "com.goodfeels.magpie.preview"
assert info["MagpiePreviewBuild"] and "SUFeedURL" not in info
assert not info["SUEnableAutomaticChecks"] and not info.get("MIXPANEL_TOKEN")
subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True, timeout=20)
print("PASS local test identity, settings and signature", flush=True)
helper = folder / "CloseTest.swift"
helper.write_text(
    """
import AppKit
let pid = pid_t(CommandLine.arguments[1])!
let path = URL(fileURLWithPath: CommandLine.arguments[2]).standardizedFileURL
guard let running = NSRunningApplication(processIdentifier: pid),
      running.bundleIdentifier == "com.goodfeels.magpie.preview",
      running.executableURL?.standardizedFileURL == path else { exit(2) }
guard running.terminate() else { exit(3) }
"""
)
close = folder / "CloseTest"
subprocess.run(
    ["swiftc", "-module-cache-path", root / ".build/mcp-regression-root/modules", helper, "-o", close],
    check=True,
    timeout=60,
)
master, slave = pty.openpty()
args = [
    str(exe),
    "-KeyboardShortcuts_toggleClipboardHistory",
    "NO",
    "-launchAtLoginDesired",
    "NO",
    "-SUEnableAutomaticChecks",
    "NO",
    "-hasCompletedOnboarding",
    "NO",
    "-mcpClipboardHistoryAccess",
    "NO",
]
print("Launching", args, flush=True)
process = subprocess.Popen(
    args, stdin=subprocess.DEVNULL, stdout=slave, stderr=slave, start_new_session=True
)
os.close(slave)
log = b""
try:
    with selectors.DefaultSelector() as sel:
        sel.register(master, selectors.EVENT_READ)
        timeout = time.monotonic() + 12
        while (
            time.monotonic() < timeout
            and process.poll() is None
            and b"[Magpie] Onboarding appeared:" not in log
        ):
            if not sel.select(0.15):
                continue
            try:
                chunk = os.read(master, 8192)
            except OSError:
                break
            if not chunk:
                break
            log += chunk
    assert (
        b"[Magpie] Launch: bundleID=com.goodfeels.magpie.preview" in log
    ), "test delegate did not launch"
    assert b"[Magpie] Onboarding appeared:" in log and process.poll() is None, "welcome screen missing"
    assert b"Database unavailable" not in log and b"Failed to save" not in log
    print("PASS signed GUI starts and presents first-run onboarding", flush=True)
    subprocess.run([close, str(process.pid), exe], timeout=6, check=True)
    assert process.wait(timeout=8) == 0
    print("PASS test app quit cleanly", flush=True)
finally:
    os.close(master)
    if process.poll() is None:
        process.terminate()
        try:
            process.wait(timeout=3)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait(timeout=3)
    for line in log.decode("utf8", "replace").splitlines():
        if (
            line.startswith("[Magpie] Launch:")
            or line.startswith("[Magpie] Onboarding appeared")
            or "dyld[" in line
        ):
            print(line)
print("Smoke script SHA256", hashlib.sha256(Path(__file__).read_bytes()).hexdigest(), flush=True)
