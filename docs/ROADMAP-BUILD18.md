# ORBIT Alpha 1.1 — Build 18 stabilization

Base e21de4fc (Build 17). Device report: iOS CONNECTED and external response, but both provider requests returned nil. Exact reason remains unknown until signed-device testing. No new entitlements, App Groups, automatic privacy downgrade, main screen layout change or engine removal.

## Implemented
- Versioned snapshot IPC: one encoded status/dashboard with matching session, profile, timestamp and recovery state; lock-protected reply cache; HELLO independent of lifecycle queue. Explicit inactive/recovering/encoding error states; legacy commands remain available. Periodic sampling 3/9 seconds, probe retries only during recent IPC use. Stale data rejected. App selects matching active provider manager, rate-limited rebind, reports safe domain/code and HELLO. No false confirmation.
- SPECTRE local inspection available regardless of IPC; specific block reason. Mixed DIRECT observation explicitly labelled and separately consented; no claim of privacy and no change of routing. Shield IP check retains existing behavior with DIRECT warning. External checks remain unavailable without confirmed healthy session.
- Memory task_info error, TCP unsupported/timeout/no IPC differentiated, HTTPS timing shown separately; packet pressure drops not counted as sent. Monotonic HTTP timing, stale rate not reported as zero in export.
- Intelligence external response accepted after failover if fresh and after latest recovery; measurements invalidated on session/profile/engine/bridge/recovery change.
- Adaptive scans full collection with bounded concurrency, batches encrypted writes, indexed record lookup, chronological scoring. HEV reuses receive buffer; SceneKit reuses marker nodes and shared geometry; QR authorization revoked on leaving screen/background. No change to visual assets.
- Dual GitHub runner matrix macOS 15 / 26, independent success/failure, unique IPA and corresponding-source artifact names. Single-runner manual option retained. Both finish independently (no unsafe automatic cancellation); unchanged core/cache keys, Xcode 26.3, source/IPA validation.
- New protocol tests: round trip, HELLO, cache invalidation, identity, stale/mismatched session, inactive state, unknown command, TCP vs UDP endpoints. Existing tests retained.

## Acceptance and outstanding audit
Device test required: after GBox signing compare actual HELLO result and bundle/build match, fresh memory and TCP for compatible profile, packet counters, SPECTRE local/mixed/strict, recovery, engine switching, QR, subscriptions and visuals. No claims that nil IPC is cured if iOS cannot deliver the message. No new mandatory entitlement; signed IPA unavailable for inspection. No private APIs or unsafe loopback/shared container fallback. App Groups would need valid signed shared-container permissions and explicit design review.
Remaining items: live core/transport benchmarks, full SBOM/CVE/license audit, dynamic memory/CPU/GPU/battery profiling, robust route/DNS/UDP proof, deeper native adapter feature parity, full architectural modularization, DB redesign, new Rust network components, production/sideload separation, full third-party code audit. No arbitrary performance or security claim. Preserve all prior functions and visual assets; compare before/after on device.

## Regression checklist
- Existing four engines and automatic mode, HEV/Outline, DNS/DoH/FakeDNS/split, rules, transport options, fail-closed, recovery, manual and adaptive selection.
- Profile vault, import/QR, StealthSurfConnect and subscriptions, geodata update/rollback, local network memory, Intelligence and SPECTRE/SHIELD.
- Globe rotation, textures, glow, markers, gestures, startup and connection animations, Liquid Glass, settings and accessibility controls.
- Unsigned IPA with existing Network Extension entitlements; no forced signing or entitlement changes. Both CI artifacts include matching source and checksums.
