# ORBIT 0.2 — Xray integration candidate
Uses SwiftyXrayKit 1.1.0 (Apache-2.0), a patched Xray-core wrapper: https://github.com/dima-u/SwiftyXrayKit . This is not INCY source or its exact binary. Dependencies are resolved on macOS, not included in this archive.

Single VLESS/VMess link, real NetworkExtension session control, IPv4/IPv6 routes, DNS, engine start/stop. The link is passed as a transient tunnel option. No subscription lists, geo assets, measured IP/latency/throughput or verified leak protection yet. The globe remains 2D.

Generate Xcode project with XcodeGen, resolve packages and build on Xcode 16+ or use the included GitHub Actions workflow. Unsigned IPA requires compatible signing for both targets; do not strip packet-tunnel entitlement. The package API, TUN settings, startup, DNS, IPv6, disconnect/reconnect, memory use and actual traffic must be validated on a real device. No Xcode build was run here. Verify dependency provenance and licenses before distribution.

## 0.3
Imports HTTPS subscriptions containing plain or base64-encoded VLESS/VMess links, or direct links. Stores entries locally with file protection. No automatic refresh or QR import yet. Diagnostics are user-triggered while VPN status is connected: public IP via ipify, HTTPS request duration (not ICMP ping), and a 5 MB Cloudflare download throughput estimate. These external services receive requests and see the apparent public IP. No upload speed test. The tests do not prove leak prevention. Xray package API and device behavior remain unverified until macOS build and device testing.

## 0.4 — Orbital interface
SceneKit procedural 3D globe, latitude/longitude grid, animated orbital markers, camera gestures and VPN-status-driven orbit colors. The markers are decorative, not geolocated servers. No external texture assets. Swift parsing is not an iOS SDK build. The existing Xray bridge remains unverified. To build, push the contents of this archive (including .github) to a GitHub repository, open Actions, select Build unsigned xray, and Run workflow. Download the artifact if the build succeeds. Signing the app and embedded extension requires compatible profiles. No cloud run has been started here.
