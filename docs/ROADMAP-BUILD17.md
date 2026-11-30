# ORBIT Build 17 — Final Release Candidate

Based on successful Build 16. This is a release candidate, not a device-tested stable release.

- Network measurement generation and cancellation: prevent old results after connection, active profile or recovery changes; invalidate old speed/latency values. Fixed HTTPS endpoints cannot redirect.
- Dashboard IPC clears readings on error and rejects a conflicting fresh tunnel identity.
- IPA validation checks ARM64 on both executables, exact app/extension bundle identifiers and executables, extension principal class, unique safe archive paths, complete resource manifest, identical embedded geodata in app and extension, absence of embedded provisioning profiles. Existing source revision and version checks remain.
- Build 17 uses main, macOS 26, Xcode 26.3, same core and icon caches. No changes to main globe, signing entitlements, routing, DNS or engine selection.

## Required device acceptance
- Install unsigned IPA after user signing in ESign/GBox, verify app/extension identities, upgrade and clean install separately without deleting existing working app.
- Connect on Wi-Fi and cellular; verify TCP, memory, IP, tunnel/engine confirmation and startup telemetry. Repeat after reconnect, switching server, recovery and background/foreground.
- Test StealthSurf API login/import/update and profile persistence. Check all four compatible engines separately. Verify SPECTRE consent and cancellations, no secrets in exported reports, Intelligence recommendations, strict mode and fail-closed in a controlled environment.
- Record actual memory, energy and performance; do not infer device results from CI.

## Unfinished roadmap
Real through-tunnel proof, comprehensive protocol/core benchmarks, multi-route and seamless migration where supported, Rust expansion, dynamic buffers, trained local model, fuller history/rollback, ASN/IP reputation, DNS leak testing, UDP/STUN, encrypted portable backup, production/sideload separation and extended reverse-engineering protection remain open. No automatic claim of completion or security guarantee.
