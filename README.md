# ORBIT 0.2 — Xray integration candidate
Uses SwiftyXrayKit 1.1.0 (Apache-2.0), a patched Xray-core wrapper: https://github.com/dima-u/SwiftyXrayKit . This is not INCY source or its exact binary. Dependencies are resolved on macOS, not included in this archive.

Single VLESS/VMess link, real NetworkExtension session control, IPv4/IPv6 routes, DNS, engine start/stop. The link is passed as a transient tunnel option. No subscription lists, geo assets, measured IP/latency/throughput or verified leak protection yet. The globe remains 2D.

Generate Xcode project with XcodeGen, resolve packages and build on Xcode 16+ or use the included GitHub Actions workflow. Unsigned IPA requires compatible signing for both targets; do not strip packet-tunnel entitlement. The package API, TUN settings, startup, DNS, IPv6, disconnect/reconnect, memory use and actual traffic must be validated on a real device. No Xcode build was run here. Verify dependency provenance and licenses before distribution.

## 0.3
Imports HTTPS subscriptions containing plain or base64-encoded VLESS/VMess links, or direct links. Stores entries locally with file protection. No automatic refresh or QR import yet. Diagnostics are user-triggered while VPN status is connected: public IP via ipify, HTTPS request duration (not ICMP ping), and a 5 MB Cloudflare download throughput estimate. These external services receive requests and see the apparent public IP. No upload speed test. The tests do not prove leak prevention. Xray package API and device behavior remain unverified until macOS build and device testing.

## 0.4 — Orbital interface
SceneKit procedural 3D globe, latitude/longitude grid, animated orbital markers, camera gestures and VPN-status-driven orbit colors. The markers are decorative, not geolocated servers. No external texture assets. Swift parsing is not an iOS SDK build. The existing Xray bridge remains unverified. To build, push the contents of this archive (including .github) to a GitHub repository, open Actions, select Build unsigned xray, and Run workflow. Download the artifact if the build succeeds. Signing the app and embedded extension requires compatible profiles. No cloud run has been started here.


## Singularity 1.0.0 integration candidate

Based on the verified Singularity pre-alpha commit 974f886 (not the older main branch). Preserves existing Go Xray v26.11.9/Outline/HEV, adaptive ranking, StealthSurf account/config/subscription integration, encrypted vault, DNS modes, recovery, strict fail-closed policy and artwork/intro. Adds Ferrum v0.10.1 (MPL-2.0) through the existing SOCKS packet bridge, explicit engine selection and automatic startup fallback, smart geographic routing enabled by default except strict or FakeDNS sessions, pinned geodata integrity checking, optional startup probe, gRPC multi mode and random TLS fingerprint, split StealthSurf settings tabs, app information and release stripping. Ferrum is experimental and accepts ordinary DNS only; Go-specific DoH/FakeDNS use Xray. Default engine stays Xray to preserve the known working path. Existing adaptive probes use Xray. Routing is best effort, not guaranteed classification. This is not a production security audit. No simulator. App Attest excluded.

Pending: sing-box and Mihomo native integration (separate Go runtime/linking and GPL distribution review), full independent ORBIT SHIELD, runtime geodata updates, separate local DNS resolver, Ferrum-specific advanced probing and device testing. No claim of full reverse engineering resistance or zero leaks.

Glass settings revision: neutral black/white settings backgrounds and borders, red active switches only, compact groups, circular navigation, and custom segmented StealthSurf editor. Home globe and Singularity intro unchanged. Packaging explicitly inserts the Ferrum version in the unsigned application plist before mandatory IPA verification.

Reference config UI: grouped radio protocol rows and descriptive red square toggles, separate main/advanced/JSON pages. Raw SNI/REALITY/WARP/filter fields remain in the full settings JSON and are not rewritten by the visual editor. Loopback failover uses documented use_loopbacks. Xray JSON access opens the actual editor when a full configuration was returned by the API. Enhanced VLESS label is deliberately not mapped to an undocumented flag. Protocol variants are preserved when unchanged; choosing a server-side protocol does not imply a native ORBIT adapter exists. No live API or visual device test.


## Network and SHIELD candidate

Split DNS for Go Xray: domain-scoped domestic DoH and default proxied DoH with no unmatched fallback to domestic; excluded from strict, FakeDNS and manual Ferrum. Runtime geodata update downloads fixed v2fly HTTPS release assets/checksums in the app, checks SHA-256 and transfers bounded chunks to the live extension. The extension independently validates both complete files, atomically stages a generation, keeps the previous generation and applies after reconnect; failed startup rolls back. Xray selects the verified asset directory through an explicit Go bridge; Ferrum uses its SDK asset directory. Existing catalog remains the bundled category list. Opt-in daily check on app-observed connections, not iOS background scheduling. SHA-256 from the same HTTPS publisher is not a digital signature. SHIELD adds app resource manifest verification, excludes signature/provisioning files and redacts app VPN errors. These checks do not protect against modification of the executable and manifest together. No Apple App Attest. No on-device verification yet. Mihomo and sing-box not included in this IPA.


## Unified engine integration (build-only)
All four native engines in the same project, Go cores bound in one framework. Native profile conversion is intentionally limited to reviewed VLESS TCP TLS/REALITY, Trojan TCP TLS, SOCKS and Shadowsocks URI profiles. Unsupported fields/transports fail rather than losing semantics. For new engines, plain DNS and global mode with no Smart Routing, strict mode or custom rules are required; auto selection skips incompatible engines and falls back on startup error. The listener watchdog is not proof of remote connectivity. Device, UDP, profile coverage and common rule/DNS parity remain unverified. Reference UI unchanged. The repository has no declared license; public uploads of combined GPL binaries are disabled until distribution and corresponding-source obligations are resolved. Existing reference and network artifacts remain separate.


## Liquid Glass / 60 FPS UI
Based directly on successful Unified build 8. Keeps NASA day/night and cloud textures, SceneKit rotation, actual server data, all four engine adapters, geodata/DNS and existing protection. Replaces dashboard chrome with centered glass power button (no caption beneath), expandable bottom locations panel with blur, configuration entry and grouped settings with direct functional destinations. Provider configuration opens its matching StealthSurf editor where available; generic profiles open transport settings. Native interactive glass controls on iOS 26+, material fallback on iOS 17–25. The procedural startup animation and globe target 60 FPS, reduce glyph preparation and multisampling cost, retain motion/low-power accommodations; actual device performance is not measured. Intelligence is an on-device rule-based chat, expanded for routing/engine guidance and chat UI, not a hosted LLM. No binary upload until licensing resolved; CI build verification only.


## License and unsigned test builds
ORBIT-owned code on this branch is GPL-3.0-only. See LICENSE and THIRD_PARTY_NOTICES.md for upstream licenses and source locations. Download the matching Source and IPA artifacts from the same GitHub Actions run. Third-party components and artwork keep their original terms. Signed-device operation and distribution-specific license obligations are not independently certified.
