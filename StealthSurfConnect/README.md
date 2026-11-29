# StealthSurfConnect
Standalone Swift package, iOS 16+. Add as local package to ORBIT. Instantiate Client with a locally entered key; store using KeyStore on iOS. First call profile(), then configs(). Never log response bodies or keys. Config settings changes may recreate configurations, remove additional WG devices and reset omitted flags: do not expose updateSettings until a UI can review the full desired settings and warn the user. Refresh connection data after successful writes; do not retry mutations automatically. No live credentials used. Linux build validates only the non-Security code; iOS Keychain and actual API calls remain untested. Docs: https://docs.stealthsurf.net/api/methods/configs and https://docs.stealthsurf.net/api

## v0.2
Xray JSON editor, DNS and transport validation, server statistics, typed updated connection. Xray requires full current server JSON and extended settings. No live requests or automatic reconnect. Local validation does not replace server validation.

## v0.3
AWG generate/update/regenerate and device listing. `awg_params` replaces overrides: supply the complete reviewed set. Updates may revoke extra devices. The SwiftUI `StealthSurfConsoleView` is a login/list prototype; mutation controls and VPN reconnect are not wired. Linux tests do not compile Apple-only UI or Keychain. No live credentials used.

## v0.4
Adds SettingsDraft and an iOS configuration detail screen with a full JSON editor, explicit confirmation and manual export of the returned connection URL. The draft preserves supplied unknown fields; changing location clears previous server selection. The complete writable payload must be supplied manually; no automatic fetch or merge is implemented. Linux Swift tests pass (10); iOS UI, live API and ORBIT integration are untested. No automatic VPN reconnection.

## v0.5
ORBIT-inspired SwiftUI console and editor, shared glass modifier with iOS 26 SDK native glass and older material fallback. UI not compiled on Linux. Full JSON still required; no new API methods or ORBIT repository changes.

## v0.6
Visual draft editor for protocol, location ID and transport. Requires complete settings JSON as input; no automatic server-side settings hydration yet. Review generated JSON before applying. iOS UI not tested.

## v0.7
Typed location catalog and active-location picker. Full settings JSON is still required: the documented list response does not guarantee a complete settings snapshot. iOS UI not tested.

## v0.8
Visual custom DoH, gRPC multi-mode and Hysteria2 Salamander controls. Existing settings retained unless explicitly changed; full JSON review still required. 14 Linux tests passed. iOS UI and live API untested.

## v0.9
Automatic draft from GET /configs extended Xray metadata; incomplete snapshots fail closed. Visual confirmation no longer requires manual JSON. Server recreation can discard custom Xray rules; live/iOS validation pending.

## v0.10
Visual toggles for known WARP, REALITY, SNI, traffic and filtering flags. Unknown flags remain unavailable. Uses existing settings PATCH; no dedicated routing-rule editor. iOS UI and live API untested.

## v0.11
RoutingDraft preserves unrelated Xray fields; RoutingView edits existing rule targets and balancer strategies. iOS UI and live API not tested.

## v0.12
Domain rule creation, deletion and reordering in routing draft; changes require existing server confirmation. New rules append at end. iOS UI and live API not tested.

## v0.13
Host integration: initialize `StealthSurfConsoleView(onConnection:)` with an async throwing callback that securely imports the snapshot into the host VPN profile. The editor offers an explicit sync button which fetches the latest connection URL. No automatic reconnect or subscription collection management yet. Do not log or persist the URL unencrypted. Host must validate supported schemes and obtain user consent before reconnecting. iOS UI not tested here.

## v0.14
HostSyncCoordinator validates and imports a profile via VPNProfileHost, optionally reconnecting only an active profile with explicit consent. Import and reconnect failure are distinct outcomes. Host implementation must atomically verify active identity during reconnect, securely store profiles, and wire the consent UI. Existing console callback can call coordinator.apply(snapshot) for import only. No actual ORBIT adapter or live VPN test yet.

## v0.15
Adds typed custom subscription listing, details, creation from user configs, and reordering with current item ID validation. Mutations require explicit confirmation. No paid-option creation, subscription UI or live API verification. Subscription list may be cached; concurrent changes remain subject to server validation. 33 Linux tests passed.

## v0.16
Added SwiftUI subscription list, creation and ordering screens using Orbit glass components. Linux tests: 33 passed. iOS UI not type-checked or tested; no live API requests.
v0.17: subscription rename and deletion with confirmation; live API and iOS build pending.

## v0.18
Read-only account balance, monthly spend, and 7/30-day account traffic. Linux tests only; iOS UI syntax checked, live API not tested.

### v0.19 — transport hardening
Fixed HTTPS origin, strict endpoint path validation, disabled cookie and credential storage and local response caching. KeyStore.remove() supports local credential removal (not server revocation). Two endpoint tests added; 40 tests passed on Linux. Keychain and SwiftUI require iOS validation. No live API or ORBIT integration tested. Additional subscription options remain pending.

## v0.20
Account logout removes the local Keychain entry with confirmation. Refresh preserves the current session on failure; the input key is cleared after successful login. No server changes on logout. iOS runtime not tested.

## v0.21
ConnectionSnapshot rejects non-VPN URI schemes and raw whitespace/control characters. The conservative scheme allowlist is a local integration policy, not a verified exhaustive StealthSurf protocol list. Host must still parse and validate protocol-specific content, including decoded fields, before importing. HTTPS subscription URLs are intentionally not accepted by this individual-profile import path. ORBIT integration and live iOS/API testing remain pending.

## v0.22
Closure-based VPNHostAdapter connects existing host operations to HostSyncCoordinator. In ORBIT, construct the adapter with the real parser, atomic secure profile importer, active-profile lookup and identity-checked reconnect implementation. Retain one coordinator and pass `onConnection: { snapshot in _ = try await coordinator.apply(snapshot) }` to StealthSurfConsoleView. This imports only; reconnect requires separate explicit consent and handling of importedReconnectFailed. No actual ORBIT source changes or iOS build.
