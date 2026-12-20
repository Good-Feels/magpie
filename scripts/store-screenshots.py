#!/usr/bin/env python3
"""Generate English Mac screenshots in a private test app with sample data only."""
import hashlib, os, pathlib, plistlib, struct, subprocess, tempfile, uuid
from datetime import datetime, timezone

root = pathlib.Path(__file__).resolve().parents[1]
scratch = root / '.build/mcp-regression-root'
products = scratch / 'debug'
objects = list((products / 'ExecutableModules').glob('Magpie-*-testable.o'))
assert len(objects) == 1, 'Run native suite first with --root-scratch .build/mcp-regression-root'
out = root / 'build/store/screenshots' / datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%SZ')
out.mkdir(parents=True)
print(out, flush=True)
fixture = root / 'Tests/Fixtures/StoreScreenshots.swift'
sqlite = scratch / 'checkouts/GRDB.swift/Sources/GRDBSQLite/module.modulemap'
with tempfile.TemporaryDirectory() as temp, (out / 'run.log').open('w') as log:
    def run(args, **kwargs):
        print(subprocess.list2cmdline(list(map(str,args))),file=log,flush=True)
        subprocess.run(args, cwd=root, stdout=log, stderr=subprocess.STDOUT, check=True, timeout=90, **kwargs)

    run(['git','rev-parse','HEAD'])
    run(['sw_vers'])
    for p in [pathlib.Path(__file__), fixture, objects[0], root / 'docs/assets/app-icon.png']:
        print(p.name,hashlib.sha256(p.read_bytes()).hexdigest(),file=log)
    contents = pathlib.Path(temp) / 'Screens.app/Contents'
    exe = contents / 'MacOS/Screens'
    exe.parent.mkdir(parents=True)
    (contents / 'Info.plist').write_bytes(plistlib.dumps(dict(CFBundleExecutable='Screens', LSUIElement=True,
        CFBundleIdentifier='com.goodfeels.magpie.screens.'+uuid.uuid4().hex,CFBundlePackageType='APPL')))
    run(['swiftc','-swift-version','5','-parse-as-library','-module-cache-path',scratch/'modules',
         '-I',products,'-F',products,'-Xcc',f'-fmodule-map-file={sqlite}',fixture,objects[0],
         *[products/(s+'.o') for s in ('GRDB','ClipboardEngine','MagpieKeeperCore','Mixpanel','KeyboardShortcuts')],
         '-lsqlite3','-framework','Sparkle','-Xlinker','-rpath','-Xlinker',products,'-profile-generate','-o',exe])
    run([exe,temp,out],env=dict(os.environ,CFFIXED_USER_HOME=temp,LLVM_PROFILE_FILE=temp+'/qa-%p.profraw'))
    files = sorted(out.glob('*.png'))
    assert len(files)==3
    for path in files:
        data = path.read_bytes()
        assert struct.unpack('>IIBB',data[16:26]) == (2560,1600,8,2)
        print(path.name,hashlib.sha256(data).hexdigest(),file=log)
        print(path.name, len(data))
