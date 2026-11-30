# ORBIT — third-party notices and corresponding source

ORBIT's own source in this release is licensed under GNU GPL version 3 (GPL-3.0-only); see LICENSE. Existing third-party copyrights and licenses are preserved. ORBIT is independent of the upstream projects. No affiliation or endorsement is implied.

## Components and source
- Xray-core v26.11.9 — MPL-2.0: https://github.com/XTLS/Xray-core/tree/v26.11.9
- libXray v26.11.9 — MIT: https://github.com/XTLS/libXray/tree/v26.11.9
- sing-box v1.14.6 — GPL-3.0-or-later: https://github.com/SagerNet/sing-box/tree/v1.14.6
- Mihomo v1.19.34 — GPL-3.0: https://github.com/MetaCubeX/mihomo/tree/v1.19.34
- Outline client_ios/v1.15.2 and SOCKS patch from SwiftyXrayCore 1.1.0 (Apache-2.0): https://github.com/Jigsaw-Code/outline-apps/tree/client_ios/v1.15.2 ; https://github.com/dima-u/SwiftyXrayCore/tree/1.1.0
- Ferrum and mobile SDK v0.10.1 — MPL-2.0: https://github.com/aimalygin/xray-rust/tree/v0.10.1 ; https://github.com/aimalygin/xray-rust-mobile/tree/v0.10.1 . SDK uses its upstream checksum-pinned XCFramework.
- HEV Socks5 Tunnel 2.20.0 — MIT, including submodules under their own terms: https://github.com/heiher/hev-socks5-tunnel/tree/2.20.0
- GeoIP and domain-list-community data: https://github.com/v2fly/geoip ; https://github.com/v2fly/domain-list-community . Exact data versions and checksums are in the build workflow.
- Earth artwork: NASA Earth Observatory Blue Marble, Black Marble and cloud imagery. See the exact asset URLs in the workflow. Artwork and third-party data retain their own terms, not ORBIT's code license.

For the matching source archive, use the **ORBIT-Singularity-1.0.0-Source** artifact alongside the **ORBIT-Singularity-1.0.0-IPA** artifact in the same workflow run: https://github.com/Shargeygg27-eng/ORBIT/actions . Both are provided without charge with the same retention period. Preserve both when redistributing. The source archive includes the exact ORBIT revision, patched Go source and module versions, complete downloaded module source trees, HEV submodules, Ferrum upstream release source, Swift package resolution, build scripts and asset inputs. The build workflow and CoreBuild/README.md describe the build steps; the GPL grants rights to modify, rebuild and redistribute subject to its terms. Use your own valid iOS signing credentials for the app and Packet Tunnel extension. This IPA is unsigned. No proprietary signing keys are included.
