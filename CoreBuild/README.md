# Combined core migration

Target: libXray and Xray-core v26.11.9, Outline client_ios/v1.15.2, SwiftyXrayCore 1.1.0 bridge baseline.

Upstream build recipe: https://github.com/dima-u/SwiftyXrayCore/blob/1.1.0/build.sh
Upstream SOCKS patch: https://github.com/dima-u/SwiftyXrayCore/blob/1.1.0/outline-xray-mixin.patch

The existing recipe copies legacy wrappers from libXray v25.10.15. Do not blindly change the version: adapt wrappers to Invoke API v3 and preserve the Outline packet interface. Build both packages in a single gomobile bind invocation. Keep SOCKS listener loopback-only, validate UDP and TCP, and stop both components on failure. Preserve upstream license notices.

Acceptance gates: compile combined framework, inspect exported headers and arm64 slice, compile ORBIT against it, validate configuration conversion and start/stop, then test signed physical-device TCP, UDP, DNS, reconnect and memory. Until these gates pass, retain existing dependency and do not expose new features as working.
