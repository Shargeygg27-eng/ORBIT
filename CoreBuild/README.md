# Combined core migration

Target: libXray and Xray-core v26.11.9, Outline client_ios/v1.15.2, SwiftyXrayCore 1.1.0 bridge baseline.

Upstream build recipe: https://github.com/dima-u/SwiftyXrayCore/blob/1.1.0/build.sh
Upstream SOCKS patch: https://github.com/dima-u/SwiftyXrayCore/blob/1.1.0/outline-xray-mixin.patch

The existing recipe copies legacy wrappers from libXray v25.10.15. Do not blindly change the version: adapt wrappers to Invoke API v3 and preserve the Outline packet interface. Build both packages in a single gomobile bind invocation. Keep SOCKS listener loopback-only, validate UDP and TCP, and stop both components on failure. Preserve upstream license notices.

Acceptance gates: compile combined framework, inspect exported headers and arm64 slice, compile ORBIT against it, validate configuration conversion and start/stop, then test signed physical-device TCP, UDP, DNS, reconnect and memory. Until these gates pass, retain existing dependency and do not expose new features as working.


## Required release feature: Network Engine settings (approved)

Location: Settings → Advanced → Network Engine (Сетевой движок).
Match the approved ORBIT dark violet / glass interface. Display the actual active
Xray version and actual active bridge separately from the preferred selection.

- Outline: supported built-in bridge once verified.
- HEV Socks5 Tunnel: integrate as a second built-in bridge, subject to public
  iOS API compatibility and device verification. No private file-descriptor APIs.
- ORBIT Adaptive: automatic bridge selection based on measured stability,
  throughput and memory, available only when both bridges have passed tests.
- Apply selection only through a controlled VPN reconnect with user consent.
  Persist the preference, retain the previous known-good selection and provide
  explicit recovery if the new bridge fails. Never silently route outside VPN.
- No downloaded executable modules. No enabled placeholder controls.
- Acceptance: both bridges compile and pass physical-device TCP, UDP, DNS,
  IPv4/IPv6, reconnect, failure/rollback and memory tests before enabling the
  full selector. Unsupported choices must be clearly unavailable, not simulated.

Status: requested release requirement; modular bridge source exists, but HEV,
adaptive selection, preference persistence and the settings screen are not yet
implemented or verified.
