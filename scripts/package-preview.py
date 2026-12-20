#!/usr/bin/env python3
"""Package the tested release binary for this Mac. Run from the source checkout."""
import argparse, hashlib, json, plistlib, shutil, subprocess, tempfile, os
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("results", type=Path, help="Path to the successful native results.json")
parser.add_argument("--version", required=True)
parser.add_argument("--build", required=True)
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
os.chdir(root)
out = args.results.resolve().parent / "preview"
out.mkdir(exist_ok=True)
src = Path(".build/mcp-regression-root/release").resolve()
fixture = args.results
receipt = json.loads(fixture.read_text())


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


assert all(s["status"] == "passed" for s in receipt["suites"])
assert all(digest(k) == v for k, v in receipt["source_files_sha256"].items())
assert digest("Magpie/Info.plist") == receipt["info_plist_sha256"]
uid = "com.goodfeels.magpie.preview"
name = "Magpie Preview"
version = args.version
number = args.build
dest = root / "build" / (name + ".app")
dest.parent.mkdir(exist_ok=True)
if dest.exists():
    raise SystemExit("Test app already exists. Leave it intact.")


def run(*cmd):
    result = subprocess.run(cmd, timeout=100, capture_output=True, text=True)
    if result.returncode:
        print(result.stderr[:1800], flush=True)
    result.check_returncode()
    return result.stdout


def plist(path):
    return plistlib.loads(Path(path).read_bytes())


def put(path, items):
    path.write_bytes(plistlib.dumps(items))


def sign(path, *extra):
    run(
        "codesign",
        "--force",
        "--options",
        "runtime",
        "--timestamp=none",
        "--sign",
        "Apple Development",
        *extra,
        path
    )


def entitlements(source, key):
    target = out / Path(source).name
    target.write_text(Path(source).read_text().replace("$(" + key + ")", uid))
    assert plist(target)["com.apple.security.app-sandbox"]
    return target


run("./scripts/generate-app-icon.sh")
with tempfile.TemporaryDirectory(dir=out) as work:
    app = Path(work) / dest.name
    c = app / "Contents"
    for sub in ["MacOS", "Resources", "Library/LaunchAgents", "Library/LaunchServices", "Frameworks"]:
        (c / sub).mkdir(parents=True)
    info = plist("Magpie/Info.plist")
    info.pop("MIXPANEL_TOKEN", None)
    info.pop("SUFeedURL", None)
    info["MagpiePreviewBuild"] = True
    info.update(
        CFBundleIdentifier=uid,
        CFBundleDisplayName=name,
        CFBundleName=name,
        CFBundleShortVersionString=version,
        CFBundleVersion=number,
        SUEnableAutomaticChecks=False,
        SUAutomaticallyUpdate=False,
    )
    put(c / "Info.plist", info)
    (c / "PkgInfo").write_bytes(b"APPL????")
    for file in ("AppIcon.icns", "Assets.car"):
        shutil.copy2(Path("Magpie/Resources") / file, c / "Resources" / file)
    for bundle in src.glob("*.bundle"):
        shutil.copytree(bundle, c / "Resources" / bundle.name, symlinks=True)
    exe = c / "MacOS/Magpie"
    shutil.copy2(src / "Magpie", exe)
    run("install_name_tool", "-add_rpath", "@loader_path/../Frameworks", exe)
    assert "@loader_path/../Frameworks" in run("otool", "-l", exe)
    keeper = c / "Library/LaunchServices/MagpieKeeper"
    agent = plist("Support/com.goodfeels.magpie.keeper.plist")
    agent["Label"] = uid + ".keeper"
    put(c / "Library/LaunchAgents" / (agent["Label"] + ".plist"), agent)
    ki = plist("MagpieKeeper/Info.plist")
    ki.update(
        CFBundleIdentifier=agent["Label"], CFBundleShortVersionString=version, CFBundleVersion=number
    )
    kip = out / "Keeper-Info.plist"
    put(kip, ki)
    print("Building the isolated login helper", flush=True)
    run(
        "swiftc",
        "-swift-version",
        "5",
        "-O",
        "-target",
        "arm64-apple-macosx13.0",
        "-module-name",
        "MagpieKeeper",
        "-module-cache-path",
        root / ".build/mcp-regression-root/modules",
        "-I",
        src,
        "MagpieKeeper/main.swift",
        src / "MagpieKeeperCore.o",
        "-Xlinker",
        "-sectcreate",
        "-Xlinker",
        "__TEXT",
        "-Xlinker",
        "__info_plist",
        "-Xlinker",
        kip,
        "-o",
        keeper,
    )
    fw = c / "Frameworks/Sparkle.framework"
    shutil.copytree(
        ".build/mcp-regression-root/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework",
        fw,
        symlinks=True,
    )
    ver = (fw / "Versions/Current").resolve()
    print("Signing nested code and app with local Apple Development identity", flush=True)
    sign(ver / "XPCServices/Installer.xpc")
    sign(ver / "XPCServices/Downloader.xpc", "--preserve-metadata=entitlements")
    sign(ver / "Autoupdate")
    sign(ver / "Updater.app")
    sign(fw)
    sign(
        keeper,
        "--entitlements",
        entitlements("Support/MagpieKeeper.entitlements", "MAGPIE_APPLICATION_BUNDLE_IDENTIFIER"),
    )
    sign(app, "--entitlements", entitlements("Magpie/Magpie.entitlements", "PRODUCT_BUNDLE_IDENTIFIER"))
    run("codesign", "--verify", "--deep", "--strict", app)
    for target, bid in [(keeper, agent["Label"]), (app, uid)]:
        state = subprocess.run(
            ["codesign", "-dvv", target], check=True, capture_output=True, text=True, timeout=15
        ).stderr
        assert "Identifier=" + bid + "\n" in state and "Authority=Apple Development:" in state
        content = run("codesign", "--display", "--entitlements", "-", "--xml", target)
        assert plistlib.loads(content.encode())["com.apple.security.app-sandbox"] and uid in content
    app.rename(dest)
    run("codesign", "--verify", "--deep", "--strict", dest)
    details = {
        "source_test_receipt": str(fixture),
        "source_revision": receipt["git_head"],
        "package_script_sha256": digest(__file__),
        "source_release_binary_sha256": digest(src / "Magpie"),
        "test_binary_sha256": digest(dest / "Contents/MacOS/Magpie"),
        "app": str(dest),
        "version": version,
        "build": number,
        "bundle_id": uid,
        "signature": "Apple Development, deep strict verification passed",
        "platform": run("sw_vers", "-productVersion").strip(),
        "arch": run("uname", "-m").strip(),
        "analytics": False,
        "automatic_update_checks": False,
    }
    (out / "package.json").write_text(json.dumps(details, indent=2) + "\n")
    print(json.dumps(details, indent=2))
