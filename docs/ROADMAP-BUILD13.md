# ORBIT Build 13 — Performance (candidate)

Based on verified Build 12. Main globe composition and VPN button remain unchanged. Candidate: adaptive UI polling, low-power observation, bounded TCP probe frequency and attempt count, advisory memory growth monitoring (not an iOS memory limit), directional packet throughput, explicit external reachability test using the existing IP check, privacy-safe diagnostic sharing, and indexed subscription updates. Pure performance policy checks in CI. Main branch only, macOS 26, pinned Xcode 26.3, same core cache keys; first main run may need to populate branch-scoped caches.

Still pending: device measurements, robust through-tunnel connectivity proof (no automatic recovery based on a single HTTP failure), sequential core benchmark, native Rust expansion, dynamic buffers, smart multiplexing, startup profiling, comprehensive connection event history, TCP/UDP protocol breakdown, and remaining Build 12 visual/device QA. Existing security/routing and engine compatibility rules remain intact. No production or performance claims until tested on iPhone.

## Future milestone

[Build 15 — ORBIT SHIELD / SPECTRE](ROADMAP-BUILD15.md): approved privacy and network audit module inspired by RKNHardering.
