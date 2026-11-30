# Experimental engines
Real pinned sing-box v1.14.6 and Mihomo v1.19.34 adapters, compiled with the existing libXray/Outline Go runtime in an isolated CI lab. The loopback test exercises sequential startup, local SOCKS HTTP traffic and shutdown; no external endpoints, credentials or application changes. iOS arm64 gomobile binding checks the shared-runtime build. This is not a distributable IPA, a VPN device test, or a full adapter for imported profiles. Smart routing, DNS, strict mode, UDP, profile translation, recovery, memory and stop/restart safety require separate verification.

Both new upstream engines are GPL-family software. No release binary is uploaded by this workflow. Before adding to the distributable app, confirm licensing and corresponding source obligations for the combined binary. Sources:
- https://github.com/SagerNet/sing-box/tree/v1.14.6
- https://github.com/MetaCubeX/mihomo/tree/v1.19.34
