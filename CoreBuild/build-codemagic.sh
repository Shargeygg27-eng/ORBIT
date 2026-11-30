#!/usr/bin/env bash
set -euo pipefail
test "${CM_BRANCH:-}" = main || { echo "Only main is supported"; exit 1; }
export GITHUB_SHA="$(git -C "$CM_BUILD_DIR" rev-parse HEAD)"
export RUNNER_TEMP="$(mktemp -d)"
CACHE="$HOME/.orbit-ci-cache"
mkdir -p "$CACHE" "$RUNNER_TEMP/work"
cd "$RUNNER_TEMP/work"
export PATH="$HOME/.cargo/bin:$HOME/go/bin:$PATH"
command -v go >/dev/null || brew install go
export GOTOOLCHAIN=go1.27.3
go version
xcodebuild -version
test "$(xcodebuild -version | head -1)" = "Xcode 26.3"
# Codemagic does not preinstall Rust on every macOS image.
if ! command -v rustup >/dev/null; then
  curl --proto '=https' --tlsv1.2 -fsSL --retry 3 https://sh.rustup.rs -o "$RUNNER_TEMP/rustup-init.sh"
  /bin/sh "$RUNNER_TEMP/rustup-init.sh" -y --profile minimal --default-toolchain stable --no-modify-path
fi
export PATH="$HOME/.cargo/bin:$PATH"
rustup toolchain install stable --profile minimal
rustup default stable
rustup target add --toolchain stable aarch64-apple-ios
rustc --version
rustup target list --installed
command -v xcodegen >/dev/null || brew install xcodegen
for dest in orbit-source orbit-app; do
  git clone --quiet --local --no-hardlinks "$CM_BUILD_DIR" "$dest"
  git -C "$dest" checkout --quiet --detach "$GITHUB_SHA"
done
git clone --depth 1 --branch v26.11.9 https://github.com/XTLS/libXray.git libXray
git clone --depth 1 --branch v26.11.9 https://github.com/XTLS/Xray-core.git Xray-core
git clone --depth 1 --branch client_ios/v1.15.2 https://github.com/Jigsaw-Code/outline-apps.git outline-apps
git clone --depth 1 --branch 2.20.0 --recurse-submodules --shallow-submodules https://github.com/heiher/hev-socks5-tunnel.git hev
core_key="$({ xcodebuild -version; go version; for d in libXray Xray-core outline-apps; do git -C "$d" rev-parse HEAD; done; shasum -a 256 orbit-source/CoreBuild/orbit_asset_dir.go.txt orbit-source/CoreBuild/EngineLab/*.go orbit-source/CoreBuild/capture-core-source.sh orbit-source/CoreBuild/build-codemagic.sh; } | shasum -a 256 | cut -d' ' -f1)"
CORE_CACHE="$CACHE/core-$core_key.tar"
echo '=== Add verified asset directory bridge ==='
(
cp orbit-source/CoreBuild/orbit_asset_dir.go.txt libXray/orbit_asset_dir.go
)
if [ -s "$CORE_CACHE" ] && tar -tf "$CORE_CACHE" >/dev/null; then
  tar -C "$RUNNER_TEMP" -xf "$CORE_CACHE"
else
echo '=== Prepare combined module ==='
(
curl -fsSL https://raw.githubusercontent.com/dima-u/SwiftyXrayCore/1.1.0/outline-xray-mixin.patch -o "$RUNNER_TEMP/outline.patch"
mkdir -p outline-apps/orbitextra
cp orbit-source/CoreBuild/EngineLab/*.go outline-apps/orbitextra/
cd outline-apps
git apply "$RUNNER_TEMP/outline.patch"
go mod edit -go=1.27.3
go get github.com/xtls/libxray@v0.0.0-00010101000000-000000000000 github.com/sagernet/sing-box@v1.14.6 github.com/metacubex/mihomo@v1.19.34
go mod tidy
go mod download
)

echo '=== Install mobile binder ==='
(
cd libXray
go install golang.org/x/mobile/cmd/gomobile
go install golang.org/x/mobile/cmd/gobind
gomobile init
)

echo '=== Compile combined framework ==='
(
cd outline-apps
go test -v -tags with_quic,with_utls -count=1 -timeout 120s ./orbitextra
gomobile bind -target=ios/arm64 -iosversion=17.0 -tags=with_quic,with_utls -ldflags='-s -w' -o "$RUNNER_TEMP/OrbitCore.xcframework" ./client/go/outline/platerrors ./client/go/outline/tun2socks ./client/go/outline github.com/xtls/libxray ./orbitextra
)

echo '=== Capture corresponding Go source and license notices ==='
(
bash orbit-source/CoreBuild/capture-core-source.sh
)
  rm -f "$CACHE"/core-*.tar
  tar -C "$RUNNER_TEMP" -cf "$CORE_CACHE.tmp" OrbitCore.xcframework OrbitCore-source.tar.gz OrbitCore-notices
  mv "$CORE_CACHE.tmp" "$CORE_CACHE"
fi
test -s "$RUNNER_TEMP/OrbitCore-source.tar.gz"
echo '=== Inspect exported interfaces ==='
(
set -e
ROOT="$RUNNER_TEMP/OrbitCore.xcframework"
/usr/libexec/PlistBuddy -c 'Print :AvailableLibraries' "$ROOT/Info.plist"
find "$ROOT" -name '*.h' -exec sh -c 'echo "=== $1 ==="; cat "$1"' _ {} \;
find "$ROOT" -name module.modulemap -exec cat {} \;
find "$ROOT" -type f -name OrbitCore -exec file {} \;
)
echo '=== Install locally built framework ==='
(
mkdir -p orbit-app/Frameworks
ditto "$RUNNER_TEMP/OrbitCore.xcframework" orbit-app/Frameworks/OrbitCore.xcframework
)
hev_key="$({ xcodebuild -version; git -C hev rev-parse HEAD; git -C hev submodule status --recursive; } | shasum -a 256 | cut -d' ' -f1)"
HEV_CACHE="$CACHE/hev-$hev_key.tar"
if [ -s "$HEV_CACHE" ] && tar -tf "$HEV_CACHE" >/dev/null; then
  tar -C "$RUNNER_TEMP" -xf "$HEV_CACHE"
else
echo '=== Compile HEV iOS static framework ==='
(
cd hev
set -euo pipefail
make PP="xcrun --sdk iphoneos clang" CC="xcrun --sdk iphoneos clang" CFLAGS="-arch arm64 -miphoneos-version-min=17.0" LFLAGS="-arch arm64 -miphoneos-version-min=17.0" static
ROOT="$RUNNER_TEMP/hev-ios-bundle"
mkdir -p "$ROOT/include/HevSocks5Tunnel"
cp src/hev-main.h module.modulemap "$ROOT/include/HevSocks5Tunnel/"
libtool -static -o "$ROOT/libhev-socks5-tunnel.a" bin/libhev-socks5-tunnel.a third-part/lwip/bin/liblwip.a third-part/yaml/bin/libyaml.a third-part/hev-task-system/bin/libhev-task-system.a
xcodebuild -create-xcframework -library "$ROOT/libhev-socks5-tunnel.a" -headers "$ROOT/include" -output "$ROOT/HevSocks5Tunnel.xcframework"
mkdir -p "$ROOT/licenses"
cp LICENSE "$ROOT/licenses/HEV-LICENSE.txt"
for dep in lwip yaml hev-task-system; do
  find "third-part/$dep" -maxdepth 2 -type f \( -iname 'license*' -o -iname 'copying*' \) | while read -r notice; do
    cp "$notice" "$ROOT/licenses/$dep-$(basename "$notice").txt"
  done
done
)
  rm -f "$CACHE"/hev-*.tar
  tar -C "$RUNNER_TEMP" -cf "$HEV_CACHE.tmp" hev-ios-bundle
  mv "$HEV_CACHE.tmp" "$HEV_CACHE"
fi
echo '=== Install HEV framework ==='
(
ditto "$RUNNER_TEMP/hev-ios-bundle/HevSocks5Tunnel.xcframework" orbit-app/Frameworks/HevSocks5Tunnel.xcframework
)
mkdir -p "$CACHE/orbit-geo-v1" "$CACHE/orbit-art-v1"
ln -s "$CACHE/orbit-geo-v1" "$RUNNER_TEMP/orbit-geo"
ln -s "$CACHE/orbit-art-v1" "$RUNNER_TEMP/orbit-art"
echo '=== Download and verify geographic databases ==='
(
set -euo pipefail
ROOT="$RUNNER_TEMP/orbit-geo"
mkdir -p "$ROOT"
if [ ! -f "$ROOT/geoip.dat" ]; then
  curl -fsSL --retry 3 https://github.com/v2fly/geoip/releases/download/202611080027/geoip.dat -o "$ROOT/geoip.dat"
fi
if [ ! -f "$ROOT/geosite.dat" ]; then
  curl -fsSL --retry 3 https://github.com/v2fly/domain-list-community/releases/download/20261129021924/dlc.dat -o "$ROOT/geosite.dat"
fi
cd "$ROOT"
echo "eedb24b3b9fcba27e06b92c0428dab90d9496083091ae4cf39e11387fd99d0e2  geoip.dat" | shasum -a 256 -c -
echo "b48730b86bba8e04b62a89f9a91cc31f58224d6e9f54c0f957fb726b6c0d9a43  geosite.dat" | shasum -a 256 -c -
)

echo '=== Prepare GeoIP and GeoSite catalog ==='
(
python3 orbit-app/CoreBuild/geo_catalog.py "$RUNNER_TEMP/orbit-geo"
)

echo '=== Prepare offline globe artwork ==='
(
set -euo pipefail
ROOT="$RUNNER_TEMP/orbit-art"
mkdir -p "$ROOT"
if [ ! -s "$ROOT/OrbitEarthDay.jpg" ]; then
  curl -fsSL --retry 2 --max-time 60 https://assets.science.nasa.gov/content/dam/science/esd/eo/images/bmng/bmng-topography-bathymetry/january/world.topo.bathy.200401.3x5400x2700.jpg -o "$ROOT/day-source.jpg"
  sips -z 1536 3072 "$ROOT/day-source.jpg" --out "$ROOT/OrbitEarthDay.jpg"
fi
if [ ! -s "$ROOT/OrbitEarthNight.jpg" ]; then
  curl -fsSL --retry 2 --max-time 60 https://assets.science.nasa.gov/content/dam/science/esd/eo/images/imagerecords/144000/144898/BlackMarble_2016_01deg.jpg -o "$ROOT/night-source.jpg"
  sips -z 1536 3072 "$ROOT/night-source.jpg" --out "$ROOT/OrbitEarthNight.jpg"
fi
if [ ! -s "$ROOT/OrbitCloudAlpha.png" ]; then
  if curl -fsSL --max-time 20 https://assets.science.nasa.gov/content/dam/science/esd/eo/content-feature/bluemarble/images/cloud_combined_2048.jpg -o "$ROOT/cloud-source.jpg" || curl -fsSL --max-time 20 https://eoimages.gsfc.nasa.gov/images/imagerecords/57000/57747/cloud_combined_2048.jpg -o "$ROOT/cloud-source.jpg"; then
    swift orbit-app/CoreBuild/CloudAlpha.swift "$ROOT/cloud-source.jpg" "$ROOT/OrbitCloudAlpha.png"
  else
    echo "::warning::NASA cloud layer unavailable; optional cloud layer omitted."
  fi
fi
cp "$ROOT/OrbitEarthDay.jpg" "$ROOT/OrbitEarthNight.jpg" orbit-app/App/
if [ -s "$ROOT/OrbitCloudAlpha.png" ]; then cp "$ROOT/OrbitCloudAlpha.png" orbit-app/App/; fi
)
icon_key="$({ xcodebuild -version; shasum -a 256 orbit-app/CoreBuild/ReleaseIcon.swift orbit-app/App/OrbitEarthDay.jpg; } | shasum -a 256 | cut -d' ' -f1)"
ICON_CACHE="$CACHE/icon-$icon_key.png"
if [ ! -s "$ICON_CACHE" ]; then
  swiftc -typecheck orbit-app/CoreBuild/ReleaseIcon.swift
  swift orbit-app/CoreBuild/ReleaseIcon.swift "$RUNNER_TEMP/orbit-release-icon.png" orbit-app/App/OrbitEarthDay.jpg
  test "$(sips -g pixelWidth -g pixelHeight "$RUNNER_TEMP/orbit-release-icon.png" | grep -c 1024)" = 2
  rm -f "$CACHE"/icon-*.png
  cp "$RUNNER_TEMP/orbit-release-icon.png" "$ICON_CACHE"
fi
cp "$ICON_CACHE" "$RUNNER_TEMP/orbit-release-icon.png"
echo '=== Install cached icon ==='
(
ROOT=orbit-app/App/Assets.xcassets
mkdir -p "$ROOT/AppIcon.appiconset"
printf '%s' '{"info":{"author":"xcode","version":1}}' > "$ROOT/Contents.json"
printf '%s' '{"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}' > "$ROOT/AppIcon.appiconset/Contents.json"
test -s "$RUNNER_TEMP/orbit-release-icon.png"
cp "$RUNNER_TEMP/orbit-release-icon.png" "$ROOT/AppIcon.appiconset/icon.png"
test "$(sips -g pixelWidth -g pixelHeight "$ROOT/AppIcon.appiconset/icon.png" | grep -c 1024)" = 2
)
echo '=== Test profile parsing and network settings ==='
(
cd orbit-app
swiftc Shared/OrbitProfile.swift CoreBuild/ProfileChecks.swift -o "$RUNNER_TEMP/profile-checks"
"$RUNNER_TEMP/profile-checks"
swiftc Shared/OrbitProfile.swift Shared/OrbitTransportOptions.swift Shared/OrbitNetworkSettings.swift CoreBuild/NetworkChecks.swift -o "$RUNNER_TEMP/network-checks"
"$RUNNER_TEMP/network-checks"
swiftc Shared/OrbitProfile.swift Shared/OrbitTransportOptions.swift Shared/OrbitNetworkSettings.swift Shared/OrbitNativeProfile.swift CoreBuild/NativeProfileChecks.swift -o "$RUNNER_TEMP/native-checks"
"$RUNNER_TEMP/native-checks"
swiftc Shared/OrbitRecoveryPolicy.swift CoreBuild/RecoveryChecks.swift -o "$RUNNER_TEMP/recovery-checks"
"$RUNNER_TEMP/recovery-checks"
swiftc Shared/OrbitAdaptiveRank.swift CoreBuild/AdaptiveChecks.swift -o "$RUNNER_TEMP/adaptive-checks"
"$RUNNER_TEMP/adaptive-checks"
swiftc Shared/OrbitProfile.swift Shared/OrbitAdaptiveRank.swift Shared/OrbitFailoverPlan.swift CoreBuild/FailoverChecks.swift -o "$RUNNER_TEMP/failover-checks"
"$RUNNER_TEMP/failover-checks"
swiftc Shared/OrbitProfile.swift Shared/OrbitTransportOptions.swift CoreBuild/TransportChecks.swift -o "$RUNNER_TEMP/transport-checks"
"$RUNNER_TEMP/transport-checks"
swiftc Shared/OrbitProfile.swift Shared/OrbitAssistantSubscription.swift CoreBuild/AssistantSubscriptionChecks.swift -o "$RUNNER_TEMP/assistant-checks"
"$RUNNER_TEMP/assistant-checks"
)

echo '=== Test performance policy ==='
(
cd orbit-app
swiftc Shared/OrbitPerformancePolicy.swift CoreBuild/PerformanceChecks.swift -o "$RUNNER_TEMP/performance-checks"
"$RUNNER_TEMP/performance-checks"
)

echo '=== Test SPECTRE policy ==='
(
cd orbit-app
swiftc Shared/OrbitSpectrePolicy.swift CoreBuild/SpectreChecks.swift -o "$RUNNER_TEMP/spectre-checks"
"$RUNNER_TEMP/spectre-checks"
)

echo '=== Test Intelligence policy ==='
(
cd orbit-app
swiftc Shared/OrbitAdaptiveRank.swift Shared/OrbitIntelligencePolicy.swift CoreBuild/IntelligenceChecks.swift -o "$RUNNER_TEMP/intelligence-checks"
"$RUNNER_TEMP/intelligence-checks"
)

echo '=== Test StealthSurfConnect package ==='
(
cd orbit-app/StealthSurfConnect
swift test
)

echo '=== Fetch Ferrum license ==='
(
mkdir -p orbit-app/App/Ferrum-Licenses
curl -fsSL --retry 3 https://raw.githubusercontent.com/aimalygin/xray-rust/v0.10.1/LICENSE -o orbit-app/App/Ferrum-Licenses/LICENSE.txt
printf '%s\n' 'Ferrum 0.10.1 (MPL-2.0): https://github.com/aimalygin/xray-rust/tree/v0.10.1' 'SDK: https://github.com/aimalygin/xray-rust-mobile/tree/v0.10.1' > orbit-app/App/Ferrum-Licenses/SOURCE.txt
)

echo '=== Generate project and resolve packages ==='
(
cd orbit-app
xcodegen generate
xcodebuild -resolvePackageDependencies -project ORBIT.xcodeproj -scheme ORBIT
)

echo '=== Compile ORBIT with combined core ==='
(
cd orbit-app
xcodebuild -project ORBIT.xcodeproj -scheme ORBIT -configuration Release -sdk iphoneos -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
)

echo '=== Package unsigned IPA ==='
(
cd orbit-app
set -euo pipefail
APP="build/Build/Products/Release-iphoneos/ORBIT.app"
test -d "$APP"
mkdir -p Payload
ditto "$APP" "Payload/ORBIT.app"
xcrun lipo -verify_arch arm64 Payload/ORBIT.app/ORBIT
xcrun lipo -verify_arch arm64 Payload/ORBIT.app/PlugIns/OrbitTunnel.appex/OrbitTunnel
/usr/libexec/PlistBuddy -c "Delete :OrbitFerrumVersion" Payload/ORBIT.app/Info.plist 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :OrbitFerrumVersion string 0.10.1" Payload/ORBIT.app/Info.plist
test "$(git -C ../orbit-source rev-parse HEAD)" = "$GITHUB_SHA"
test "$(git rev-parse HEAD)" = "$GITHUB_SHA"
/usr/libexec/PlistBuddy -c "Add :OrbitSourceRevision string $GITHUB_SHA" Payload/ORBIT.app/Info.plist
for DEST in "Payload/ORBIT.app" "Payload/ORBIT.app/PlugIns/OrbitTunnel.appex"; do
  test -d "$DEST"
  cp "$RUNNER_TEMP/orbit-geo/"{geoip.dat,geosite.dat,orbit-geo-catalog.json} "$DEST/"
done
ditto "$RUNNER_TEMP/hev-ios-bundle/licenses" "Payload/ORBIT.app/HEV-Licenses"
mkdir -p Payload/ORBIT.app/LicenseNotices
cp LICENSE THIRD_PARTY_NOTICES.md Payload/ORBIT.app/LicenseNotices/
ditto "$RUNNER_TEMP/OrbitCore-notices" Payload/ORBIT.app/LicenseNotices/Go
python3 CoreBuild/resource_manifest.py Payload/ORBIT.app
/usr/bin/zip -qry ORBIT-Singularity-1.0.0.ipa Payload
python3 CoreBuild/verify_ipa.py ORBIT-Singularity-1.0.0.ipa "$GITHUB_SHA"
shasum -a 256 ORBIT-Singularity-1.0.0.ipa > ORBIT-Singularity-1.0.0.ipa.sha256
)

echo '=== Assemble matching source archive ==='
(
bash orbit-source/CoreBuild/package-corresponding-source.sh
)

DEST="$CM_BUILD_DIR/codemagic-artifacts"
mkdir -p "$DEST"
cp orbit-app/ORBIT-Singularity-1.0.0.ipa orbit-app/ORBIT-Singularity-1.0.0.ipa.sha256 orbit-app/ORBIT-Singularity-1.0.0-source.tar.gz orbit-app/THIRD_PARTY_NOTICES.md "$DEST/"
