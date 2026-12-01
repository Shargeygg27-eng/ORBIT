# Build 19 — IPC recovery investigation

Build 18 device report: iOS CONNECTED, external reply, snapshot and independent HELLO nil. Exact OS/signing cause remains unknown. Build 19 adds a one-byte echo, OSLog events for start and receipt, installed Mach-O XML entitlement inspection with bounds checks, bundle/build/principal class, team and App ID prefix comparisons, count/status of matching preferences, and explicit removal of only disconnected ORBIT configurations. The report excludes raw team IDs, credentials, profile links, and addresses. DER-only entitlements are reported as unknown, not missing.

Optional telemetry fallback uses only the actual Apple-authorized ORBIT-specific App Group when both installed signatures include it and FileManager returns a container. No new mandatory entitlement; no local server, private API or sandbox bypass. The app supplies a per-start UUID and the extension publishes bounded session-matched snapshots; timestamps and identity checked. If the certificate does not authorize the group, fallback is unavailable. Geodata still requires standard IPC. No claims that signature metadata proves trust or fixes the OS IPC defect. Device test required.

Existing routing, engines, protection and UI retained. No unsafe direct network probe added; HTTPS tests remain separately labelled. Main and dual CI retained. 
