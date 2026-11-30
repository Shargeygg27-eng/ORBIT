#!/bin/bash
set -euo pipefail
export PATH="$HOME/.cargo/bin:$PATH"
command -v rustc >/dev/null || { echo "error: Rust toolchain is required for ORBIT controller"; exit 1; }
ROOT="${SRCROOT:?}"
OUT="${DERIVED_FILE_DIR:?}/libOrbitController.a"
WORK="${DERIVED_FILE_DIR}/orbit-controller"
mkdir -p "$WORK"
# Xcode sets SDKROOT to the iOS SDK; explicitly use macOS for host tests.
HOST_SDK="$(xcrun --sdk macosx --show-sdk-path)"
SDKROOT="$HOST_SDK" MACOSX_DEPLOYMENT_TARGET=13.0 rustc --edition=2021 --test "$ROOT/RustController/src/lib.rs" -o "$WORK/controller-tests"
"$WORK/controller-tests"
# Host-only Swift checks. No rebuilding of the cached Go or HEV frameworks.
xcrun --sdk macosx swiftc -sdk "$HOST_SDK" -target "$(uname -m)-apple-macosx13.0" \
    "$ROOT/Shared/OrbitProfile.swift" "$ROOT/Shared/OrbitTransportOptions.swift" \
    "$ROOT/Shared/OrbitNetworkSettings.swift" "$ROOT/Shared/OrbitNativeProfile.swift" \
    "$ROOT/Shared/OrbitEngineCompatibility.swift" "$ROOT/Shared/OrbitConfigEngine.swift" \
    "$ROOT/Shared/OrbitNetworkObservation.swift" "$ROOT/Shared/OrbitRoutePreview.swift" "$ROOT/CoreBuild/ConfigEngineChecks.swift" \
    -o "$WORK/config-checks"
"$WORK/config-checks"
export IPHONEOS_DEPLOYMENT_TARGET="${IPHONEOS_DEPLOYMENT_TARGET:-17.0}"
libs=()
for arch in ${ARCHS:?}; do
    case "${PLATFORM_NAME}:$arch" in
      iphoneos:arm64) target=aarch64-apple-ios ;;
      iphonesimulator:arm64) target=aarch64-apple-ios-sim ;;
      iphonesimulator:x86_64) target=x86_64-apple-ios ;;
      *) echo "error: Unsupported controller architecture ${PLATFORM_NAME}:$arch"; exit 1 ;;
    esac
    targetlib="$(rustc --print target-libdir --target "$target")"
    if ! compgen -G "$targetlib/libcore-*.rlib" >/dev/null; then
        command -v rustup >/dev/null || { echo "error: missing Rust target $target"; exit 1; }
        rustup target add "$target"
    fi
    obj="$WORK/$target.o"
    lib="$WORK/lib-$target.a"
    rustc --edition=2021 --crate-name orbit_controller --crate-type=lib --emit=obj \
      -C panic=abort -C opt-level=s -C embed-bitcode=no --target "$target" \
      "$ROOT/RustController/src/lib.rs" -o "$obj"
    rm -f "$lib"
    xcrun ar -crs "$lib" "$obj"
    libs+=("$lib")
done
if [ "${#libs[@]}" -eq 1 ]; then cp "${libs[0]}" "$OUT"; else xcrun lipo -create "${libs[@]}" -output "$OUT"; fi
test -s "$OUT"
