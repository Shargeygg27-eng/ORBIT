#!/usr/bin/env bash
set -euo pipefail
ROOT="$RUNNER_TEMP/orbit-corresponding-source"
mkdir -p "$ROOT/ORBIT" "$ROOT/GoCore" "$ROOT/HEV" "$ROOT/assets"
# git archive excludes .git credentials and unrelated runner files.
git -C orbit-source archive HEAD | tar -C "$ROOT/ORBIT" -xf -
tar -C "$ROOT/GoCore" -xzf "$RUNNER_TEMP/OrbitCore-source.tar.gz"
tar -C hev --exclude=.git -cf - . | tar -C "$ROOT/HEV" -xf -
git -C hev rev-parse HEAD > "$ROOT/HEV-revision.txt"
git -C hev submodule status --recursive > "$ROOT/HEV-submodules.txt"
git clone --depth 1 --branch v0.10.1 https://github.com/aimalygin/xray-rust.git "$ROOT/Ferrum"
git clone --depth 1 --branch v0.10.1 https://github.com/aimalygin/xray-rust-mobile.git "$ROOT/FerrumSDK"
git -C "$ROOT/Ferrum" rev-parse HEAD > "$ROOT/Ferrum-revision.txt"
git -C "$ROOT/FerrumSDK" rev-parse HEAD > "$ROOT/FerrumSDK-revision.txt"
rm -rf "$ROOT/Ferrum/.git" "$ROOT/FerrumSDK/.git"
find orbit-app -name Package.resolved -not -path '*/checkouts/*' -print | head -1 > "$ROOT/swift-resolution-path.txt"
RESOLVED=$(cat "$ROOT/swift-resolution-path.txt")
test -s "$RESOLVED"
cp "$RESOLVED" "$ROOT/Package.resolved"
cp "$RUNNER_TEMP/orbit-geo/"{geoip.dat,geosite.dat,orbit-geo-catalog.json} "$ROOT/assets/"
cp "$RUNNER_TEMP/orbit-art/"*.jpg "$ROOT/assets/"
if [ -f "$RUNNER_TEMP/orbit-art/OrbitCloudAlpha.png" ]; then cp "$RUNNER_TEMP/orbit-art/OrbitCloudAlpha.png" "$ROOT/assets/"; fi
cp orbit-app/App/Assets.xcassets/AppIcon.appiconset/icon.png "$ROOT/assets/"
cp orbit-app/THIRD_PARTY_NOTICES.md orbit-app/LICENSE "$ROOT/"
cp orbit-app/ORBIT-Singularity-1.0.0.ipa.sha256 "$ROOT/"
git -C orbit-source rev-parse HEAD > "$ROOT/ORBIT-revision.txt"
tar -C "$ROOT" -czf orbit-app/ORBIT-Singularity-1.0.0-source.tar.gz .
test -s orbit-app/ORBIT-Singularity-1.0.0-source.tar.gz
