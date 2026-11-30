#!/usr/bin/env bash
set -euo pipefail
ROOT="$RUNNER_TEMP/orbit-core-source"
mkdir -p "$ROOT" "$RUNNER_TEMP/OrbitCore-notices"
# Retain the actual patched source tree, local replace targets, module checksums
# and complete Go module source trees for the binary just built.
(cd outline-apps; go list -m -json all > "$ROOT/go-modules.json"; go mod download -json > "$ROOT/go-downloads.json")
(cd libXray; go mod download -json golang.org/x/mobile > "$ROOT/mobile-module.json")
cp "$RUNNER_TEMP/outline.patch" "$ROOT/outline-xray-mixin.patch"
for repo in libXray Xray-core outline-apps; do
  git -C "$repo" rev-parse HEAD >> "$ROOT/upstream-revisions.txt"
  mkdir -p "$ROOT/$repo"
  tar -C "$repo" --exclude=.git -cf - . | tar -C "$ROOT/$repo" -xf -
done
go version > "$ROOT/go-version.txt"
xcodebuild -version > "$ROOT/xcode-version.txt"
python3 - "$ROOT" "$RUNNER_TEMP/OrbitCore-notices" <<'PY'
import json, pathlib, shutil, sys
root, notices = map(pathlib.Path, sys.argv[1:])
def stream(path):
    s = path.read_text()
    d = json.JSONDecoder()
    while s.strip():
        s = s.lstrip()
        obj, end = d.raw_decode(s)
        yield obj
        s = s[end:]
for metadata in ['go-downloads.json', 'mobile-module.json']:
    for m in stream(root / metadata):
        if m.get('Error'):
            raise RuntimeError(m['Error'])
        if not m.get('Dir'):
            continue
        p = pathlib.Path(m['Dir'])
        name = m['Path'] + '@' + m['Version']
        dest = root / 'modules' / name
        if not dest.exists():
            shutil.copytree(p, dest, symlinks=True)
        for f in p.iterdir():
            if f.is_file() and f.name.lower().startswith(('license','copying','notice','copyright')):
                out = notices / name / f.name
                out.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(f, out)
for name in ['libXray','Xray-core','outline-apps']:
    for p in (root / name).rglob('*'):
        if p.is_file() and p.name.lower().startswith(('license','copying','notice','copyright')) and p.stat().st_size < 2000000:
            out = notices / name / p.relative_to(root / name)
            out.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(p, out)
PY
test -f "$ROOT/outline-apps/go.sum"
test -d "$ROOT/modules/github.com/sagernet/sing-box@v1.14.6"
test -d "$ROOT/modules/github.com/metacubex/mihomo@v1.19.34"
tar -C "$ROOT" -czf "$RUNNER_TEMP/OrbitCore-source.tar.gz" .
