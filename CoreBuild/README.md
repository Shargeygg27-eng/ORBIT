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

## DNS and privacy implementation status

- Remote DoH mode uses Xray v26.11.9 DNS outbound A/AAAA interception and a resolver routed through the selected proxy, without configured plaintext fallback. Non-address DNS records return empty answers; document this limitation in UI. This does not claim complete device leak protection, and proxy-server hostname bootstrap, application-owned encrypted DNS, and iOS system exceptions need device testing.
- Plain DNS mode routes captured TCP/UDP port 53 through the proxy before user DIRECT rules.
- DoT is not exposed by the inspected upstream DNS server dispatcher. FakeDNS needs address-pool and destination restoration tests before a selectable option. Neither is presented as implemented.
- Access logs disabled; core log level none by default, warnings opt-in. This is not a claim about OS logs or external servers.
- Domain strategy and ordered rules are real configuration fields. Test generated config against the actual core and verify behavior on device.

## Required release feature: ORBIT Intelligence chat

Approved product requirement: a separate glass Intelligence button on the dashboard opens a native SwiftUI conversational assistant in the approved Dark Violet visual language.

- Offline-first deterministic intent/action engine, available on all supported iOS devices (including those without Apple Intelligence). Russian UI and intent handling; explicit supported actions and graceful clarification for unknown requests.
- Optional Foundation Models conversational layer on supported iOS versions and devices only, gated by runtime model availability. Do not require Apple Intelligence, external model APIs, accounts, or paid AI subscriptions. The deterministic layer remains functional when the model is unavailable.
- Integrate typed, bounded tools with real app operations: connection status, selected profile, measured latency and reachability, DNS/IP/IPv6 diagnostics, server recommendations based on measured results, subscription refresh, routing review, connection error analysis, and configuration rollback when the corresponding underlying feature is implemented.
- Read-only diagnostics by explicit request; show measurement time and unknown/unavailable values honestly. No fabricated test results or unsupported security assurances. Distinguish HTTP latency from ICMP and estimates from measurements.
- Present an action preview and require explicit confirmation before changing DNS/routing, switching or reconnecting VPN, applying remote StealthSurf changes, or restoring configurations. Never execute arbitrary model-generated commands, scripts, or configuration.
- No secrets in model context: exclude API keys, credentials, raw connection URIs, private config JSON and unredacted logs. No third-party AI calls or telemetry. Keep chat history ephemeral by default; allow clearing it.
- Tests: unsupported intents, unavailable model fallback, stale/missing metrics, credential redaction, cancellation, confirmation gating, and correct dispatch to real app operations. Verify on supported physical devices before release.
- Status: approved release requirement, not implemented yet. Do not expose demo results or inert action buttons in release.

### Mandatory local-first assistant (clarification)

The complete supported network-assistant workflow must work on iOS 17+ without Apple Intelligence, regardless of region or Apple account eligibility. Implement Russian-language intent matching, context-aware follow-up, typed actions and deterministic diagnostic explanations locally in Swift as the primary engine. No model download, external AI API or region workaround is required. Foundation Models may optionally improve phrasing on supported devices but must never gate a feature. Clearly distinguish offline conversation from network measurements that require connectivity. Do not market the deterministic assistant as a general-purpose LLM; an optional bundled language model would require separate memory, battery and distribution testing. Acceptance tests must cover an unavailable Apple model and offline operation. Status: requirement only, implementation pending.

## Security milestone
- Profile vault: AES-256-GCM sealed file, device-only unlocked Keychain key, atomic migration from protected servers.json, no automatic overwrite if loading fails. Device backup excluded on a best-effort basis. Physical iOS migration and signing tests pending.
- Security Center: live extension status using a narrow NE app-message command; no profile or credentials in status payload. Reports core and bridge state, active DNS, routing and log policy. Does not claim leak-test results.
- Watchdog: periodic engine/bridge state checks; cancels tunnel when unhealthy. This is not a kill switch or automatic recovery. iOS leak and recovery tests remain required.
- Build workflow runs on explicit manual dispatch or a workflow-only change; core cache keyed by pinned versions and Xcode. Ordinary feature commits do not build.

## Recovery and network diagnostics milestone
- Optional in-extension recovery on interface changes and detected local engine/bridge failures; public NWPathMonitor API; same profile/settings retained in memory, no silent fallback to DIRECT. Three bounded attempts (2/5/10 seconds), budget reset after 60 seconds of local engine health; manual stop cancels pending recovery. Offline waits for path availability; not a system kill switch or proof of internet connectivity. Physical network transition tests pending.
- HTTP metrics: three HTTPS requests, success count and latency range (not ICMP packet loss/jitter), timestamp and connection-state checks. External requests run only after user initiates diagnostic. iOS status alone cannot prove all requests used VPN; real egress/leak tests pending.

## Adaptive server selection (first stage)
- Actual Xray v3 pingBatch HTTPS proxy checks in separate app process, one profile at a time, explicit user action while ORBIT is disconnected; app framework statically linked, tunnel retains independent process. No endpoint-only ping claims. Probe target www.gstatic.com/generate_204, six-second HTTP timeout. Other VPNs may affect results; this is not a full tunnel DNS or routing test. Physical iOS probe/memory tests pending.
- StealthSurf and other imported profiles share encrypted vault samples (last 5); same UUID and unchanged link retain samples, changed link resets samples, stale in-flight results discarded. Selection uses only recent successful checks (15 min); speed/stability modes and opt-in pre-connect choice. No automatic live failover or per-network history yet.

## Adaptive failover and network class
- Classify probe results by Wi-Fi/cellular/wired/other using NWPathMonitor; cancel scans on class change. Ranking excludes other classes and stale samples. No SSID or location access. Up to two fresh, distinct backup profiles snapshot on explicit opt-in and passed to extension as start options, never persisted in VPN preferences. Recovery setting also required. Retry active profile first; if local restart fails, consume alternatives within existing bounded recovery budget. Same routing/DNS policy used. Actual profile ID and failover count reported by extension. No automatic remote outage detection, no continuous latency probing, no live refresh of session snapshot. New profiles and changed links take effect on next connection. Physical device tests pending.

## Transport overrides
- Xray v26.11.9 source-backed optional TLS/REALITY fingerprint, Mux (not Vision), TLS hello fragmentation via a dedicated dialerProxy for selected TCP/TLS transports, XHTTP padding and XMUX when no extra override is present. Profile credentials, SNI and protocol retained. Default is unchanged. No general Noise toggle: UDP and transport-specific requirements need separate validation. Settings validation through testXray on selected profile before saving; tunnel validates each effective configuration again. Adaptive probes use the same local overrides and samples are keyed by override revision. Physical interoperability and DPI tests pending; no claim of guaranteed bypass.

## Network engine / HEV gate
- Network engine screen shows bundled Xray version separately from live extension-reported core/bridge. Outline is the only selectable implementation in this milestone; HEV and automatic bridge selection explicitly unavailable until validation. Server Adaptive remains independent.
- HEV 2.20.0 upstream public API `hev_socks5_tunnel_main_from_str` accepts caller-owned descriptor; Darwin uses a 4-byte network-order address family header and readv/writev. Proposed public packetFlow adapter uses an application-created AF_UNIX SOCK_DGRAM socketpair, not a system utun descriptor or KVC. Upstream license MIT; redistribution of dependency notices must be reviewed before bundling.
- Dedicated CI validates native macOS packet framing using local ICMP echo and two start/stop cycles, then cross-compiles iOS arm64 static XCFramework. This is only feasibility evidence, not SOCKS5 end-to-end testing or a physical iOS result. TCP/UDP/DNS/IPv6, cancellation, memory and signed device tests still required. HEV not linked to app in this commit.

## Experimental HEV integration
- HEV 2.20.0 statically linked only in tunnel extension; caller-owned AF_UNIX SOCK_DGRAM pair with Darwin family header. No private TUN access. Outline remains default. Explicit experimental selection saved in network settings, applied on next connection; same Xray/routing/StealthSurf pipeline. Native early-exit check is not a readiness/remote reachability guarantee. Bounded nonblocking queue, output cancellation, 3-second join budget, poison latch prevents native overlap after timeout. No adaptive bridge selection yet. Separate HEV cache and dependency notices copied into IPA. macOS framing and iOS cross-compile already passed in run 46327764580; app integration compile and signed device TCP/UDP/DNS/IPv6/memory/restart tests pending.

## Geographic routing and experimental FakeDNS
- GeoIP and GeoSite use pinned v2fly release assets (202611080027 / 20261129021924) verified by SHA-256; build-time catalog lists real category names. Bundled at both executable roots for Xray's default asset lookup in app validation and extension. No runtime downloader or dynamic update yet; duplicated assets increase IPA size. Data license/provenance review required before distribution.
- Rules support exact domain, suffix, GeoIP, GeoSite, TCP/UDP and sniffed protocol (HTTP/TLS/QUIC), plus original IP/port. Ads preset adds a real geosite:category-ads-all BLOCK rule. Explicit first-match order, DNS protection first, no arbitrary external paths. Unknown catalog categories rejected before save; core validates again at startup.
- FakeDNS opt-in, dual-stack separate synthetic pools, real DoH for internal lookups, Xray fake reverse mapping with routeOnly, AsIs, no DIRECT or IP/GeoIP rules when enabled. Unmapped fake pool addresses blocked before user rules. This conservative implementation may temporarily break DNS-cached connections after reconnect; physical TCP/UDP/AAAA, bootstrap and leak tests pending. No claim of guaranteed privacy or DPI bypass. Other routing and DNS options unchanged.

## ORBIT Studio — two-theme release requirement (approved)
- Both Dark Violet (default) and Celestial Edition must ship in the same final IPA; switching themes must never change VPN state, profiles, credentials, Xray or extension process. No separate theme-only IPA requested.
- Implemented foundation: shared SwiftUI appearance environment, persistent theme selection, glow intensity, deterministic star field, rotation preference with Reduce Motion respected, optical-glass variants and real Studio screen. Existing SceneKit globe remains a transitional visualization. No claim of final photorealistic globe or native Liquid Glass yet.
- Final design milestone: common real geographic globe engine with surface textures, city lights, separate cloud layer, real server coordinates, interactive camera focus, connected pulse, optical lighting, spring transitions, optional first-launch cinematic, optional sound/haptics, Intelligence Aura, OLED Black and energy-aware animation. Dark Violet retains approved minimalist composition; Celestial Edition enriches visual effects without exposing new VPN behavior. Native Liquid Glass where supported, iOS 17 fallback. All must be integrated and tested together in the final design build; do not trigger intermediate build merely for theme foundation.

## Strict protection milestone
- Opt-in NEVPNProtocol.includeAllNetworks with local/APNs/cellular exclusions disabled; validates read-back of saved iOS profile and extension protocol configuration. Existing users retain default mode. No new entitlements, no Always-On/MDM claim. Apple documents unavoidable control-plane, VPN server, captive portal, cellular and companion exceptions; explicitly stopping or OS terminating the provider can release protection. Strict settings reject DIRECT rules. Hostname bootstrap and physical traffic leak behavior not proven.
- If local recovery is disabled or exhausted, strict active provider keeps installed network settings, enters reasserting state, stops bridge/core and drains packets without forwarding. Explicit disconnect remains available. Does not cover failure before tunnel initialization or process death. App reports actual active strict flag and fail-closed state separately from saved OS policy. No automatic re-enable after manual stop.
- Explicit IPv4/IPv6 reachability and egress addresses from ipify; no baseline leak verdict, no DNS leak verdict. Physical iOS tests and test fixture for transition and process termination still required. Theme foundation included in same compile, no extra theme build.

## Local Intelligence and subscriptions milestone
- Local Russian deterministic intent classifier, ephemeral bounded chat, safe intent labels only (no raw user secrets stored), real status, Adaptive recommendations and probes, explicit metrics, confirmed DoH change and subscription manager. Not a general-purpose LLM; no external AI or model dependency. Actions do not silently connect VPN or modify remote StealthSurf. Physical and UI tests pending.
- HTTPS subscription manager stores source metadata in encrypted profile vault (backward-compatible optional fields), rejects redirects, bounds response to 2 MB and 500 entries, rejects partially invalid refreshes, shows actual additions/removals/unchanged before applying. Atomic update preserves UUID, samples and favorites for unchanged links; no silent removal or active VPN restart. Manual refresh and removal only while disconnected for mutations; automatic background refresh not implemented. Existing manual/StealthSurf imports retained. Server search and favorites. No claim of support for arbitrary subscription formats. Tests for parser, diffs, intent and credential input.

## Premium appearance integration
- Two persistent themes share one application state and network layer. Real NASA Blue Marble topography/bathymetry and Black Marble 2016 night texture, downsampled and packaged offline by CI; optional NASA 2002 cloud texture converted to alpha. If cloud source unavailable, layer omitted honestly. Credits in Studio and this document: NASA Earth Observatory, Reto Stöckli, Robert Simmon, VIIRS Black Marble team. Links: https://science.nasa.gov/earth/earth-observatory/blue-marble-next-generation/base-topography-bathymetry/ and https://science.nasa.gov/earth/earth-observatory/earth-at-night/maps/ .
- Retain public SceneKit GPU rendering instead of a new custom Metal renderer for this milestone. Explicit geographic UV mesh, lighting, layered cloud sphere, atmosphere rim, selected-country focus and red markers based only on declared country flag or user assignment, one representative per country. No IP geolocation requests or fabricated server coordinates. Low-power and foreground animation gating, motion preference, OLED and haptics. Native SwiftUI Liquid Glass iOS 26+, fallback on iOS 17. Compact dashboard with real quick actions. StealthSurf overview reads real balance and traffic, no sample balances. Visual fidelity, texture orientation, cloud availability, accessibility layout and performance on device remain unverified. Command Center, optional cinematic/sound, full Metal effects and final integration remain pending.

## Final candidate integration
- App Intents / Shortcuts open specific app sections (not a system-level VPN toggle); available for supported Siri/Shortcuts and Action Button workflows. No widget/control center extension or new App Group entitlement in this candidate.
- Local Vision QR import from user-selected PhotosPicker image, explicit confirmation before import; QR profile display requires device-owner authentication. This is not a full app-wide Face ID lock. HTTPS import now directs to bounded, encrypted subscription manager rather than legacy download. Optional local connection-state history (off by default), no browsing or traffic records.
- Release icon, version metadata, IPA integrity, bundle structure, geo assets and required textures validated in CI; optional cloud presence logged. Still unsigned, physical iOS VPN handshake, HEV, strict routing and leak tests, performance, signing, complete visual acceptance required. Outstanding features: autonomous background subscription and geo updates, Control Center toggle/widget, full Face ID gate, encrypted backup, advanced split DNS, multi-hop, full JSON editor, Noise, additional unsupported transports, true throughput/packet-loss instrumentation, cinematic sound and full custom Metal renderer. Do not mark as a finished feature-complete release before testing.

## Clear Glass redesign
- Transparent card surfaces, full-width hit regions, themed controls, custom compact back headers, full-screen navigation; server filters and real stored HTTP sample sorting, grouped settings, Intelligence orb and action tiles, local history timeline; same visual language throughout StealthSurf editor and account/subscription/routing screens. Native system permissions, destructive confirmation, share and menu presentations remain native where needed. No VPN core, tunnel, signing or API mutations changed. Actual visual and accessibility validation on iPhone still required.

## Singularity pre-alpha
- One persistent SceneKit Earth through launch and dashboard; offline binary rain, gravitational distortion, scan and geometric ORBIT wordmark, 4.3-second total, tap to skip, opt-out in Studio, skipped with Reduce Motion or Low Power Mode. No network activity required by intro.
- Pan, pinch and inertial spin; manual rotation resumes automatic rotation after a brief idle interval when enabled. Red pins hidden during intro, shown during transition.
- Unified diagnostic rows and hidden scroll indicators in app and StealthSurf. Existing VPN and HEV bridge implementation unchanged.
- Visual timing, touch behavior and smoothness still require physical iPhone validation.
