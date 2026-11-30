# ORBIT 0.2 — Xray integration candidate
Uses SwiftyXrayKit 1.1.0 (Apache-2.0), a patched Xray-core wrapper: https://github.com/dima-u/SwiftyXrayKit . This is not INCY source or its exact binary. Dependencies are resolved on macOS, not included in this archive.

Single VLESS/VMess link, real NetworkExtension session control, IPv4/IPv6 routes, DNS, engine start/stop. The link is passed as a transient tunnel option. No subscription lists, geo assets, measured IP/latency/throughput or verified leak protection yet. The globe remains 2D.

Generate Xcode project with XcodeGen, resolve packages and build on Xcode 16+ or use the included GitHub Actions workflow. Unsigned IPA requires compatible signing for both targets; do not strip packet-tunnel entitlement. The package API, TUN settings, startup, DNS, IPv6, disconnect/reconnect, memory use and actual traffic must be validated on a real device. No Xcode build was run here. Verify dependency provenance and licenses before distribution.

## 0.3
Imports HTTPS subscriptions containing plain or base64-encoded VLESS/VMess links, or direct links. Stores entries locally with file protection. No automatic refresh or QR import yet. Diagnostics are user-triggered while VPN status is connected: public IP via ipify, HTTPS request duration (not ICMP ping), and a 5 MB Cloudflare download throughput estimate. These external services receive requests and see the apparent public IP. No upload speed test. The tests do not prove leak prevention. Xray package API and device behavior remain unverified until macOS build and device testing.

## 0.4 — Orbital interface
SceneKit procedural 3D globe, latitude/longitude grid, animated orbital markers, camera gestures and VPN-status-driven orbit colors. The markers are decorative, not geolocated servers. No external texture assets. Swift parsing is not an iOS SDK build. The existing Xray bridge remains unverified. To build, push the contents of this archive (including .github) to a GitHub repository, open Actions, select Build unsigned xray, and Run workflow. Download the artifact if the build succeeds. Signing the app and embedded extension requires compatible profiles. No cloud run has been started here.


## 1.0.0 candidate (not a production release)

This experimental branch preserves the existing main branch. Includes the original SwiftyXrayKit 1.1.0 and xray-rust-mobile v0.10.1 SDK (core 3cef7c4, MPL-2.0), engine selection, automatic fallback on profile import failure, smart/global routing, a four-tab settings interface, app information, protected server profile storage and release symbol stripping. Smart routing defaults to direct for known Russian domains and IPs and the listed private networks; other traffic goes through the selected proxy. Neither classification accuracy nor DNS leakage prevention is guaranteed. Routing data is downloaded with publisher checksums during CI, not refreshed on-device. The application version is a candidate; no physical-device testing or compatibility with arbitrary sideload certificates has yet been confirmed.

Not implemented in this candidate: sing-box, Mihomo, full automatic server probing/failover, on-device geodata updating, user routing exceptions, raw JSON editor, manual transport overrides, advanced leak protection, independent security audit, comprehensive ORBIT SHIELD measures and the remaining agreed optimization tasks. No App Attest. Do not treat unavailable features as implemented. Ferrum is unofficial, not XTLS Xray-core. Source and licenses: https://github.com/aimalygin/xray-rust/tree/v0.10.1 and https://github.com/aimalygin/xray-rust-mobile/tree/v0.10.1 ; https://github.com/dima-u/SwiftyXrayKit . Review third-party notices and distribution obligations before public release.



## Candidate 2

Device-only build (no simulator). Adds startup failure fallback between existing engines, optional Ferrum startup probe, bounded app-process reconnection, server switching with disconnect/reconnect, TLS fingerprint selection and gRPC multi mode for compatible links, protected JSON outbound editor, domain routing exceptions, optional LAN routing, engine/runtime diagnostics and bundled routing asset integrity checks. Release compiler stripping and optimization are enabled. These are source-level changes, not verified on-device. Recovery is not a kill switch and does not guarantee traffic stays tunneled during disconnection. Integrity manifest is not a cryptographic signature against an attacker who can replace the whole application. sing-box, Mihomo, upstream Xray update, device geodata refresh, split DNS, complete auto-server selection, independent security audit, advanced reverse-engineering protection and leak prevention are not completed. App Attest intentionally excluded.
