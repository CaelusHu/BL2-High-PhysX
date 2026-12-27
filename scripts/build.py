"""Build the offline distribution from upstream releases and an explicit file list."""
import argparse
import hashlib
import json
import os
from pathlib import Path
from shutil import copyfile
from difflib import SequenceMatcher
import subprocess
import tarfile
import tempfile
import urllib.request
import zipfile
import struct

ROOT = Path(__file__).resolve().parents[1]
DEPS = json.loads((ROOT/'dependencies.json').read_text(encoding='utf-8-sig'))
VERSION = '1.0.0'
NAME = 'BL2-High-PhysX-v' + VERSION


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def verify(path, expected):
    if digest(path) != expected.lower():
        raise ValueError(f'SHA-256 mismatch: {path.name}')


def check_x86(file):
    buf = file.read_bytes()
    pos = struct.unpack_from('<I', buf, 60)[0]
    if not buf.startswith(b'MZ') or buf[pos:pos+6] != b'PE\0\0L\x01':
        raise ValueError(f'Expected a 32-bit DLL: {file.name}')


def get(asset, cache):
    archive = cache/asset['name']
    if not archive.exists():
        print('Downloading', asset['url'])
        with urllib.request.urlopen(asset['url'], timeout=90) as response:
            data = response.read()
        if hashlib.sha256(data).hexdigest() != asset['sha256'].lower():
            raise ValueError('Download verification failed')
        archive.write_bytes(data)
    verify(archive, asset['sha256'])
    return archive


def stage(root, cache, reference):
    # Stage both pinned archives before invoking the compiler.
    dx, ux = [get(a, cache) for a in DEPS['assets']]
    payload = root/'payload'
    payload.mkdir()
    # Keep only the Win32 D3D9 bridge from the graphics archive.
    with tarfile.open(dx, 'r:gz') as t:
        dll, = [m for m in t if m.isfile() and m.name.endswith('/x32/d3d9.dll')]
        (payload/'d3d9.dll').write_bytes(t.extractfile(dll).read())
    verify(payload/'d3d9.dll', DEPS['dxvk_x32'])
    with tempfile.TemporaryDirectory(prefix='bl2-ux-') as temp:
        with zipfile.ZipFile(ux) as z:
            z.extractall(temp)
        src, = list(Path(temp).glob('*/loader/physx_loader.c'))
        # Apply the local change only to the reviewed upstream revision.
        verify(src, DEPS['loader_source'])
        raw = src.read_bytes()
        src.write_bytes(raw.replace(b'\r\n',b'\n'))
        project = src.parent.parent
        subprocess.run(['git','apply','--whitespace=nowarn',str(ROOT/'patches'/'bl2-cpu.patch')],
                       cwd=project,check=True)
        before = raw.splitlines(keepends=True)
        old = raw.replace(b'\r\n', b'\n').splitlines(keepends=True)
        new = src.read_bytes().replace(b'\r\n', b'\n').splitlines(keepends=True)
        lines = []
        for op, i, j, a, b in SequenceMatcher(None, old, new, autojunk=False).get_opcodes():
            lines.extend(before[i:j] if op == 'equal' else new[a:b])
        src.write_bytes(b''.join(lines))
        verify(src, DEPS['patched_source'])
        if reference:
            verify(reference, DEPS['installed_loader'])
            loader = reference
        else:
            if os.name != 'nt':
                raise SystemExit('The upstream x86 loader requires MSVC on Windows.')
            env = dict(os.environ)
            for name in ['VSCMD_VER','CL','_CL_','LINK','_LINK_']:
                env.pop(name,None)
            subprocess.run(['cmd.exe','/d','/c','build.bat'],cwd=src.parent,env=env,check=True)
            loader = src.parent/'PhysXLoader.dll'
        copyfile(loader,payload/'PhysXLoader.dll')
    for path in payload.glob('*.dll'):
        check_x86(path)
    # Generate the quiet eight-thread preset without a machine-wide override.
    for name, value in {
        'physx_par.txt': '8 0',
        'par_overlay.txt':'off',
        'par_nofps.txt':'',
        'par_nokeys.txt':'',
        'par_bl2_cpu.txt':"CPU PhysX for Borderlands 2. Remove this file to use NVIDIA's driver setting.",
    }.items():
        (payload/name).write_bytes(value.encode('ascii'))
    public = [
        'Install.cmd', 'Restore.cmd', 'Verify.cmd', 'Check.cmd',
        'THIRD_PARTY.md', 'profiles/high.json', 'scripts/BL2.ps1',
        'patches/bl2-cpu.patch', 'dependencies.json', 'benchmarks/README.md',
        'benchmarks/settings.json', 'benchmarks/recalculate.py', 'benchmarks/results.csv',
        'benchmarks/native.csv', 'benchmarks/dxvk.csv', 'benchmarks/overlay-8.csv',
        'benchmarks/high-6.csv', 'benchmarks/high-8.csv', 'benchmarks/high-12.csv',
    ]
    public += ['licenses/' + license for license in ('DXVK.txt', 'UnhobbleX.txt', 'Jolt.txt', 'overlay-font.txt')]
    for relative in public:
        dest = root / relative
        dest.parent.mkdir(parents=True, exist_ok=True)
        copyfile(ROOT / relative, dest)
    readme = (ROOT / 'README.md').read_text(encoding='utf-8-sig')
    player_text, separator, notes = readme.partition('<!-- maintainer-section -->')
    if not separator:
        raise ValueError('Missing README section boundary')
    footer = notes.strip().splitlines()[-1]
    links = '[Third-party notices](THIRD_PARTY.md) · [Performance data](benchmarks/results.csv)'
    player_text = '\n\n'.join([player_text.rstrip(), links, footer]) + '\n'
    (root / 'README.md').write_text(player_text, encoding='utf-8')
    # The manifest covers exactly seven files and the high settings preset.
    files = {f.name:digest(f) for f in sorted(payload.iterdir())}
    manifest = dict(version=VERSION,files=files,steam_loader=DEPS['steam_loader'],
                    profile=digest(root/'profiles'/'high.json'))
    (root/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n',encoding='ascii')
    print('PhysXLoader SHA-256',files['PhysXLoader.dll'])
    return files


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--cache',type=Path,default=ROOT/'.cache')
    parser.add_argument('--out',type=Path,default=ROOT/'dist')
    parser.add_argument('--reference-loader',type=Path,help='Accept only the exact previously tested build by SHA-256.')
    args=parser.parse_args()
    for d in (args.cache,args.out):
        d.mkdir(parents=True,exist_ok=True)
    target=args.out/(NAME+'.zip')
    with tempfile.TemporaryDirectory(dir=args.out) as tmp:
        folder=Path(tmp)/NAME
        folder.mkdir()
        files=stage(folder,args.cache,args.reference_loader)
        for f in ('README.md','scripts/BL2.ps1','Install.cmd','Restore.cmd','Verify.cmd','THIRD_PARTY.md'):
            if not (folder/f).is_file():raise FileNotFoundError(f)
        release=Path(tmp)/target.name
        with zipfile.ZipFile(release,'w',zipfile.ZIP_DEFLATED,compresslevel=8) as z:
            for f in sorted(folder.rglob('*')):
                if f.is_file():
                    z.write(f,NAME+'/'+f.relative_to(folder).as_posix())
        with zipfile.ZipFile(release) as z:
            assert z.testzip() is None
        release.replace(target)
    (args.out/(target.name+'.sha256')).write_text(digest(target)+'  '+target.name+'\n',encoding='ascii')
    print('Ready',target)


if __name__=='__main__':main()
