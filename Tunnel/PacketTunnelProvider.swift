import Foundation
import NetworkExtension
import Darwin
import Network

final class PacketTunnelProvider: NEPacketTunnelProvider {
    private let queue = DispatchQueue(label: "com.orbitvpn.tunnel.lifecycle")
    private let engine = OrbitEngineSelector()
    private var bridge: PacketBridge?
    private var generation = 0
    private var readPending = false
    private var pendingStart: ((Error?) -> Void)?
    private var activeNetwork: OrbitNetworkSettings?
    private var startedAt: Date?
    private var watchdog: DispatchSourceTimer?
    private var activeProfile: String?
    private var activeProfileID: UUID?
    private var alternatives: [OrbitFailoverPlan.Candidate] = []
    private var failoverCount = 0
    private var pathMonitor: NWPathMonitor?
    private var pathSignature: String?
    private var pathAvailable = true
    private var recovery = OrbitRecoveryPolicy()
    private var recoveryTask: DispatchWorkItem?
    private var recoveryCount = 0
    private var lastRecovery: Date?
    private var healthySince: Date?
    private var recovering = false
    private var failClosed = false
    private var sessionID = UUID()
    private var memoryPeak: UInt64?
    private var memoryBaseline: UInt64?
    private var memoryState: OrbitPerformancePolicy.Memory = .unknown
    private var memoryError: String?
    private var telemetryTimer: DispatchSourceTimer?
    private let telemetryCache = OrbitTelemetryCache()
    private var engineVersion: String?
    private var lastTelemetrySample = Date.distantPast
    private var recoveryReason: String?
    private var startupMilliseconds: Int?
    private var engineStartupMilliseconds: Int?
    private var bridgeStartupMilliseconds: Int?
    private func elapsedMilliseconds(since start: UInt64) -> Int {
        Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
    }
    private var constrained: Bool {
        ProcessInfo.processInfo.isLowPowerModeEnabled || [.serious, .critical].contains(ProcessInfo.processInfo.thermalState)
    }
    private var dashboardProbeTask: Task<Void, Never>?
    private var dashboardProbeID = UUID()
    private var dashboardTCPState = "pending"
    private var dashboardTCPMilliseconds: Int?
    private var dashboardProbeAt = Date.distantPast
    private var traffic = OrbitTunnelTrafficMeter()
    private var engineHealth: Bool = false
    private var engineHealthTime: UInt64 = 0
    private func checkEngineHealth(force: Bool = false) -> Bool {
        let now = DispatchTime.now().uptimeNanoseconds
        if !force, engineHealthTime > 0, now - engineHealthTime < 3_000_000_000 { return engineHealth }
        engineHealth = engine.running()
        engineHealthTime = DispatchTime.now().uptimeNanoseconds
        return engineHealth
    }
    private var bridgeFallbackReason: String?
    private var localProxyPort: Int?
    private var bridgeUnsafeToReplace = false
    private var observedNetwork: String?
    private var observationEpisode = UUID()
    private var activeProfileRevision: String?
    private var activePolicyRevision: String?
    private var failedEngines: Set<OrbitNetworkSettings.Engine> = []
    private var lastEngineRecovery: String?

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        let startupClock = DispatchTime.now().uptimeNanoseconds
        telemetryCache.invalidate(code: "starting")
        guard let profile = options?["serverLink"] as? String,
              !profile.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            completionHandler(TunnelFailure.missingProfile)
            return
        }
        do { try OrbitAssetIntegrity.verify() } catch { completionHandler(TunnelFailure.invalidConfig); return }
        let network: OrbitNetworkSettings
        let plan: OrbitFailoverPlan?
        let profileID = (options?["orbitProfileID"] as? String).flatMap(UUID.init(uuidString:))
        do {
            network = try OrbitNetworkSettings.decode(options?[OrbitNetworkSettings.optionKey] as? Data)
            plan = try OrbitFailoverPlan.decode(options?[OrbitFailoverPlan.optionKey] as? Data, primary: profile)
        }
        catch { completionHandler(error); return }
        queue.async {
            guard self.pendingStart == nil, self.bridge == nil, self.activeNetwork == nil, !self.bridgeUnsafeToReplace else {
                completionHandler(TunnelFailure.busy); return
            }
            // The extension also checks saved OS policy, not only app-supplied flags.
            if network.effectiveStrictProtection {
                guard let config = self.protocolConfiguration as? NETunnelProviderProtocol,
                      config.includeAllNetworks, !config.excludeLocalNetworks,
                      !config.excludeAPNs, !config.excludeCellularServices else {
                    completionHandler(TunnelFailure.invalidConfig); return
                }
            }
            OrbitGeoStore.shared.activate()
            self.failClosed = false
            self.memoryPeak = nil
            self.memoryBaseline = nil
            self.memoryState = .unknown
            self.recoveryReason = nil
            self.startupMilliseconds = nil
            self.engineStartupMilliseconds = nil
            self.bridgeStartupMilliseconds = nil
            self.traffic = OrbitTunnelTrafficMeter()
            self.bridgeFallbackReason = nil
            self.localProxyPort = nil
            self.failedEngines.removeAll()
            self.lastEngineRecovery = nil
            self.generation += 1
            let session = self.generation
            self.pendingStart = completionHandler
            self.setTunnelNetworkSettings(self.networkSettings(network)) { error in
                self.queue.async {
                    guard session == self.generation, self.pendingStart != nil else { return }
                    if let error { self.finishStart(error); return }
                    do {
                        try self.startBridge(profile: profile, network: network)
                        self.activeProfile = profile
                        self.activeProfileRevision = OrbitNetworkObservation.profileRevision(profile)
                        self.activePolicyRevision = OrbitNetworkObservation.policyRevision(network)
                        self.observationEpisode = UUID()
                        self.observedNetwork = nil
                        self.activeProfileID = profileID ?? plan?.primaryID
                        self.alternatives = network.effectiveRecovery ? (plan?.alternatives ?? []).filter {
                            (try? OrbitConfigEngine.validateSelection($0.link, settings: network)) != nil
                        } : []
                        self.failoverCount = 0
                        self.activeNetwork = network
                        self.startedAt = Date()
                        _ = self.sampleMemory()
                        self.sessionID = UUID()
                        self.recoveryCount = 0
                        self.lastRecovery = nil
                        self.recovery.reset()
                        self.healthySince = Date()
                        self.startWatchdog()
                        self.startPathMonitor()
                        self.startupMilliseconds = self.elapsedMilliseconds(since: startupClock)
                        self.startDashboardProbe(profile)
                        self.publishTelemetry()
                        self.startTelemetryTimer()
                        self.finishStart(nil)
                        self.readPackets()
                    } catch {
                        self.stopEngine()
                        self.finishStart(error)
                    }
                }
            }
        }
    }

    private func startBridge(profile: String, network: OrbitNetworkSettings) throws {
        guard !bridgeUnsafeToReplace else { throw TunnelFailure.busy }
        let engineClock = DispatchTime.now().uptimeNanoseconds
        let port: Int
        do { port = try engine.start(profile: profile, settings: network, avoiding: failedEngines) }
        catch {
            try? engine.stop()
            guard OrbitGeoStore.shared.rollback() else { throw error }
            do { port = try engine.start(profile: profile, settings: network, avoiding: failedEngines) }
            catch {
                try? engine.stop()
                guard OrbitGeoStore.shared.rollback() else { throw error }
                port = try engine.start(profile: profile, settings: network, avoiding: failedEngines)
            }
        }
        let bridgeClock = DispatchTime.now().uptimeNanoseconds
        if startupMilliseconds == nil { engineStartupMilliseconds = elapsedMilliseconds(since: engineClock) }
        localProxyPort = port
        engineHealthTime = 0
        let requested = network.effectiveBridge
        let choice: OrbitNetworkSettings.Bridge = bridgeFallbackReason == nil ? requested : .outline
        do {
            try attachBridge(choice, port: port, mtu: network.mtu)
        } catch {
            guard choice == .hev, stopPacketBridgeForFallback() else { stopBridge(); throw error }
            bridgeFallbackReason = "HEV: ошибка запуска"
            do { try attachBridge(.outline, port: port, mtu: network.mtu) }
            catch { stopBridge(); throw error }
        }
        if startupMilliseconds == nil { bridgeStartupMilliseconds = elapsedMilliseconds(since: bridgeClock) }
        engineVersion = engine.version()
        engineHealth = true
        engineHealthTime = DispatchTime.now().uptimeNanoseconds
    }

    private func attachBridge(_ choice: OrbitNetworkSettings.Bridge, port: Int, mtu: Int) throws {
        let next = PacketBridgeFactory.make(choice)
        bridge = next
        let flow = packetFlow
        let meter = traffic
        try next.start(port: port, mtu: mtu) { [weak flow] packet in
            guard let flow, let first = packet.first else { return false }
            let version = first >> 4
            guard version == 4 || version == 6 else { return false }
            let written = flow.writePackets([packet], withProtocols: [NSNumber(value: version == 6 ? AF_INET6 : AF_INET)])
            if written { meter.addReceived(packet.count) }
            return written
        }
        guard next.isConnected else { throw TunnelFailure.bridgeStart }
    }

    // Only fall back after native HEV has fully stopped. Never run two packet
    // bridges simultaneously or install a DIRECT route as a fallback.
    private func stopPacketBridgeForFallback() -> Bool {
        guard let hev = bridge as? HEVPacketBridge else { return false }
        hev.stop()
        guard hev.safeToReplace else { bridgeUnsafeToReplace = true; return false }
        bridge = nil
        return true
    }

    private func tryRuntimeBridgeFallback() -> Bool {
        guard bridge is HEVPacketBridge, bridgeFallbackReason == nil,
              let network = activeNetwork, let port = localProxyPort, engine.running(),
              stopPacketBridgeForFallback() else { return false }
        generation += 1
        bridgeFallbackReason = "HEV: потеря моста"
        do {
            try attachBridge(.outline, port: port, mtu: network.mtu)
            observationEpisode = UUID()
            healthySince = Date()
            publishTelemetry()
            readPackets()
            return true
        } catch {
            stopBridge()
            return false
        }
    }

    @discardableResult private func sampleMemory() -> UInt64? {
        let sample = OrbitTunnelMemory.read()
        memoryError = sample.error
        guard let value = sample.bytes else { memoryState = .unknown; return nil }
        memoryBaseline = min(memoryBaseline ?? value, value)
        memoryState = OrbitPerformancePolicy.memory(current: value, baseline: memoryBaseline)
        memoryPeak = max(memoryPeak ?? value, value)
        return value
    }

    private func startPathMonitor() {
        pathMonitor?.cancel()
        pathSignature = nil
        pathAvailable = true
        let monitor = NWPathMonitor()
        let id = sessionID
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self, self.sessionID == id, self.activeNetwork != nil else { return }
            self.pathAvailable = path.status == .satisfied
            let signature = path.availableInterfaces.filter { path.usesInterfaceType($0.type) }
                .map { $0.name }.sorted().joined(separator: ",")
            let previous = self.pathSignature
            let priorKind = self.observedNetwork
            self.observedNetwork = !self.pathAvailable ? nil :
                path.usesInterfaceType(.wifi) ? "wifi" :
                path.usesInterfaceType(.cellular) ? "cellular" :
                path.usesInterfaceType(.wiredEthernet) ? "wired" : "other"
            if priorKind != self.observedNetwork || previous != signature {
                self.observationEpisode = UUID()
                self.healthySince = self.pathAvailable && !self.recovering && self.bridge != nil ? Date() : nil
            }
            // Observe network type even with automatic recovery disabled.
            guard self.activeNetwork?.effectiveRecovery == true else { self.pathSignature = self.pathAvailable ? signature : nil; return }
            if !self.pathAvailable {
                if self.bridge != nil { self.beginRecovery(TunnelFailure.bridgeDisconnected) }
                return
            }
            self.pathSignature = signature
            if self.recovering {
                self.scheduleRecovery()
            } else if let previous, previous != signature {
                self.beginRecovery(TunnelFailure.bridgeDisconnected)
            }
        }
        pathMonitor = monitor
        monitor.start(queue: queue)
    }

    private func beginRecovery(_ error: Error) {
        guard !failClosed else { return }
        guard activeNetwork?.effectiveRecovery == true, activeProfile != nil else { failTunnel(error); return }
        guard !recovering else { return }
        switch error as? TunnelFailure {
        case .packetWrite?: recoveryReason = "Ошибка передачи пакета"
        case .bridgeDisconnected?: recoveryReason = "Потеря моста или ядра"
        default: recoveryReason = "Отказ сетевого пути или туннеля"
        }
        recovering = true
        reasserting = true
        cancelDashboardProbe()
        telemetryCache.invalidate(code: "recovering")
        healthySince = nil
        generation += 1
        stopBridge()
        scheduleRecovery()
    }

    private func scheduleRecovery() {
        guard recovering, !failClosed, pathAvailable, recoveryTask == nil else { return }
        guard let delay = recovery.nextDelay() else { failTunnel(TunnelFailure.bridgeDisconnected); return }
        let id = sessionID
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.sessionID == id, self.recovering else { return }
            self.recoveryTask = nil
            guard self.pathAvailable, let profile = self.activeProfile, let network = self.activeNetwork else { return }
            self.recoveryCount += 1
            self.lastRecovery = Date()
            var candidate = profile
            var candidateID = self.activeProfileID
            // Retry the current profile first, then consume at most two alternatives.
            if self.recovery.attempts > 1, !self.alternatives.isEmpty {
                let next = self.alternatives.removeFirst()
                candidate = next.link
                candidateID = next.id
            }
            do {
                try self.startBridge(profile: candidate, network: network)
                if candidate != profile { self.failoverCount += 1 }
                self.activeProfile = candidate
                self.activeProfileRevision = OrbitNetworkObservation.profileRevision(candidate)
                self.observationEpisode = UUID()
                self.activeProfileID = candidateID
                self.recovering = false
                self.reasserting = false
                self.healthySince = Date()
                self.startDashboardProbe(candidate)
                self.publishTelemetry()
                self.readPackets()
            } catch {
                self.stopBridge()
                self.scheduleRecovery()
            }
        }
        recoveryTask = task
        queue.asyncAfter(deadline: .now() + .seconds(delay), execute: task)
    }

    private func networkSettings(_ network: OrbitNetworkSettings) -> NEPacketTunnelNetworkSettings {
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "192.0.2.1")
        let ipv4 = NEIPv4Settings(addresses: ["198.18.0.1"], subnetMasks: ["255.255.255.0"])
        ipv4.includedRoutes = [.default()]
        settings.ipv4Settings = ipv4
        let ipv6 = NEIPv6Settings(addresses: ["fd00::1"], networkPrefixLengths: [64])
        ipv6.includedRoutes = [.default()]
        settings.ipv6Settings = ipv6
        let dns = NEDNSSettings(servers: (try? network.tunnelDNSServers()) ?? OrbitNetworkSettings.DNS.cloudflare.addresses)
        dns.matchDomains = [""]
        settings.dnsSettings = dns
        settings.mtu = NSNumber(value: network.mtu)
        return settings
    }

    private func cancelDashboardProbe() {
        dashboardProbeTask?.cancel(); dashboardProbeTask = nil
        dashboardProbeID = UUID(); dashboardTCPState = "pending"; dashboardTCPMilliseconds = nil
    }

    private func startDashboardProbe(_ profile: String) {
        cancelDashboardProbe()
        dashboardProbeAt = Date()
        guard let endpoint = OrbitTCPProbe.endpoint(profile) else { dashboardTCPState = "unsupported"; return }
        let attempts = OrbitPerformancePolicy.probeAttempts(constrained: constrained, memory: memoryState)
        let token = dashboardProbeID
        // Only connect to the actual active VPN server endpoint; no HTTP payload or arbitrary host.
        dashboardProbeTask = Task { [weak self] in
            var delays: [Int] = []
            for _ in 0..<attempts {
                guard !Task.isCancelled else { return }
                if let sample = await OrbitTCPProbe.measure(endpoint, timeout: 4) { delays.append(sample) }
            }
            let sorted = delays.sorted()
            let delay = sorted.isEmpty ? nil : sorted[sorted.count / 2]
            guard !Task.isCancelled else { return }
            self?.queue.async { [weak self] in
                guard let self, self.dashboardProbeID == token, self.activeNetwork != nil, !self.recovering, !self.failClosed else { return }
                self.dashboardTCPMilliseconds = delay
                self.dashboardTCPState = delay == nil ? "timeout" : "measured"
                self.dashboardProbeTask = nil
                self.publishTelemetry()
            }
        }
    }

    /// Only the lifecycle queue mutates native engines. IPC serves encoded snapshots
    /// on the caller's queue; no engine calls, disk reads or network I/O in HELLO.
    private func publishTelemetry() {
        guard let network = activeNetwork else { telemetryCache.invalidate(code: "inactive"); return }
        let now = Date()
        lastTelemetrySample = now
        let bytes = sampleMemory()
        let interval = OrbitPerformancePolicy.probeSeconds(constrained: constrained, memory: memoryState)
        if telemetryCache.recentlyRequested, !recovering, !failClosed, pathAvailable, dashboardProbeTask == nil,
           now.timeIntervalSince(dashboardProbeAt) >= Double(interval), let profile = activeProfile {
            startDashboardProbe(profile)
        }
        let totals = traffic.snapshot()
        var reading = OrbitDashboardTelemetry(session: sessionID, sampledAt: now, startedAt: startedAt,
            profileID: activeProfileID, recovering: recovering, memoryBytes: bytes, peakBytes: memoryPeak,
            probeID: dashboardProbeID, tcpState: dashboardTCPState, tcpMilliseconds: dashboardTCPMilliseconds,
            sentBytes: totals.0, receivedBytes: totals.1)
        reading.memoryState = memoryState
        reading.memoryBaselineBytes = memoryBaseline
        reading.pathAvailable = pathAvailable
        reading.probeIntervalSeconds = interval
        reading.recoveryReason = recoveryReason
        reading.memoryError = memoryError
        var status = OrbitTunnelStatus(version: self.engineVersion, bridge: self.bridge?.name ?? "Не активен",
            bridgeConnected: self.bridge?.isConnected == true, engineRunning: self.engineHealth,
            dnsMode: network.effectiveDNSMode.rawValue, quietLogs: network.effectiveQuietLogs,
            hasDirectRules: network.effectiveSmartRouting || network.rules.contains { $0.enabled && $0.target == .direct },
            mtu: network.mtu, sampledAt: now, startedAt: self.startedAt,
            recovering: self.recovering, recoveryCount: self.recoveryCount, lastRecovery: self.lastRecovery,
            activeProfileID: self.activeProfileID, failoverCount: self.failoverCount, remainingAlternatives: self.alternatives.count)
        status.geodata = OrbitGeoStore.shared.activeLabel
        status.geoUpdatePending = OrbitGeoStore.shared.pending
        status.activeEngine = self.engine.activeName
        status.controllerVersion = "Rust · ABI 1"
        status.sessionIdentity = self.sessionID
        status.startupMilliseconds = self.startupMilliseconds
        status.engineStartupMilliseconds = self.engineStartupMilliseconds
        status.bridgeStartupMilliseconds = self.bridgeStartupMilliseconds
        if network.effectiveDNSMode == .doh {
            status.dnsFallbackConfigured = (try? network.fallbackDoHEndpoint()) != nil
            status.dnsTimeoutMs = network.effectiveDoHTimeout
            status.dnsCacheConfigured = network.effectiveDoHCache
        }
        status.lastEngineRecovery = self.lastEngineRecovery
        status.smartRouting = network.effectiveSmartRouting
        status.strictProtection = network.effectiveStrictProtection
        status.failClosed = self.failClosed
        status.ipv4DefaultRoute = true
        status.ipv6DefaultRoute = true
        status.memoryFootprintBytes = bytes
        status.memorySampledPeakBytes = self.memoryPeak
        status.requestedBridge = network.effectiveBridge.title
        status.bridgeFallbackReason = self.bridgeFallbackReason
        status.profileRevision = self.activeProfileRevision
        if status.engineRunning, status.bridgeConnected, !self.recovering, !self.failClosed,
           let since = self.healthySince, status.sampledAt.timeIntervalSince(since) >= 60,
           let kind = self.observedNetwork, let name = status.activeEngine, let revision = self.activePolicyRevision {
            status.networkObservation = .init(episode: self.observationEpisode, date: status.sampledAt, network: kind, engine: name, bridge: status.bridge, mtu: status.mtu, policyRevision: revision)
        }

        telemetryCache.publish(status: status, dashboard: reading)
    }

    private func startTelemetryTimer() {
        telemetryTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + .seconds(3), repeating: .seconds(3), leeway: .milliseconds(500))
        timer.setEventHandler { [weak self] in
            guard let self, self.activeNetwork != nil else { return }
            let interval: TimeInterval = self.telemetryCache.recentlyRequested && !self.constrained ? 3 : 9
            if Date().timeIntervalSince(self.lastTelemetrySample) >= interval - 0.5 { self.publishTelemetry() }
        }
        telemetryTimer = timer
        timer.resume()
    }

    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)? = nil) {
        if messageData.starts(with: OrbitGeoCommand.prefix) {
            queue.async {
                guard self.activeNetwork != nil, !self.recovering, !self.failClosed else { completionHandler?(Data([0])); return }
                do { try OrbitGeoStore.shared.receive(OrbitGeoCommand.decode(messageData)); completionHandler?(Data([1])) }
                catch { completionHandler?(Data([0])) }
            }
            return
        }
        completionHandler?(telemetryCache.reply(to: messageData))
    }

    private func startWatchdog() {
        watchdog?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + .seconds(10), repeating: .seconds(10), leeway: .seconds(2))
        timer.setEventHandler { [weak self] in
            guard let self, !self.recovering, self.bridge != nil else { return }
            let engineRunning = self.checkEngineHealth(force: true)
            if self.bridge?.isConnected != true || !engineRunning {
                if !engineRunning, self.activeNetwork?.effectiveEngine == .automatic, let choice = self.engine.activeChoice {
                    self.failedEngines.insert(choice)
                    self.lastEngineRecovery = choice.title + ": локальное ядро недоступно"
                }
                if !self.tryRuntimeBridgeFallback() { self.beginRecovery(TunnelFailure.bridgeDisconnected) }
            } else if let since = self.healthySince, Date().timeIntervalSince(since) >= 60 {
                self.recovery.reset()
                self.failedEngines.removeAll()
            }
            self.publishTelemetry()
        }
        watchdog = timer
        timer.resume()
    }

    private func finishStart(_ error: Error?) {
        let callback = pendingStart
        pendingStart = nil
        callback?(error)
    }

    private func readPackets() {
        guard (bridge != nil || failClosed), !readPending else { return }
        guard failClosed || bridge?.isConnected == true else {
            if !tryRuntimeBridgeFallback() { beginRecovery(TunnelFailure.bridgeDisconnected) }; return
        }
        readPending = true
        let session = generation
        packetFlow.readPackets { [weak self] packets, _ in
            guard let self else { return }
            self.queue.async {
                self.readPending = false
                guard session == self.generation else { self.readPackets(); return }
                if self.failClosed { self.readPackets(); return }
                guard let bridge = self.bridge else { return }
                do {
                    var sent = 0
                    for packet in packets { if try bridge.write(packet) { sent += packet.count } }
                    self.traffic.addSent(sent)
                    self.readPackets()
                } catch { if !self.tryRuntimeBridgeFallback() { self.beginRecovery(TunnelFailure.packetWrite) } }
            }
        }
    }

    private func failTunnel(_ error: Error) {
        recoveryReason = "Восстановление не удалось"
        generation += 1
        if activeNetwork?.effectiveStrictProtection == true {
            // Keep the installed routes while this provider remains alive.
            // No bridge and no DIRECT fallback. User may explicitly disconnect.
            failClosed = true
            cancelDashboardProbe()
            recovering = true
            reasserting = true
            recoveryTask?.cancel()
            recoveryTask = nil
            stopBridge()
            publishTelemetry()
            readPackets()
            return
        }
        stopEngine()
        cancelTunnelWithError(error)
    }

    private func stopEngine() {
        telemetryTimer?.cancel(); telemetryTimer = nil
        telemetryCache.invalidate(code: "inactive")
        cancelDashboardProbe()
        watchdog?.cancel()
        watchdog = nil
        sessionID = UUID()
        pathMonitor?.cancel()
        pathMonitor = nil
        recoveryTask?.cancel()
        recoveryTask = nil
        recovering = false
        failClosed = false
        reasserting = false
        activeNetwork = nil
        activeProfile = nil
        activeProfileRevision = nil
        activePolicyRevision = nil
        observedNetwork = nil
        activeProfileID = nil
        alternatives.removeAll()
        startedAt = nil
        healthySince = nil
        stopBridge()
    }

    private func stopBridge() {
        bridge?.stop()
        if let hev = bridge as? HEVPacketBridge, !hev.safeToReplace { bridgeUnsafeToReplace = true }
        bridge = nil
        localProxyPort = nil
        engineHealth = false; engineHealthTime = 0; engineVersion = nil
        try? engine.stop()
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        queue.async {
            self.generation += 1
            self.stopEngine()
            self.finishStart(TunnelFailure.cancelled)
            completionHandler()
        }
    }
}

 
/// Counts successful packet-flow writes only. A meter belongs to one VPN session.
/// The bridge output callback may arrive on a native thread.
private final class OrbitTunnelTrafficMeter: @unchecked Sendable {
    private let lock = NSLock()
    private var sent: UInt64 = 0
    private var received: UInt64 = 0
    func addSent(_ bytes: Int) { lock.lock(); sent &+= UInt64(max(0, bytes)); lock.unlock() }
    func addReceived(_ bytes: Int) { lock.lock(); received &+= UInt64(max(0, bytes)); lock.unlock() }
    func snapshot() -> (UInt64, UInt64) { lock.lock(); defer { lock.unlock() }; return (sent, received) }
}

private final class OrbitTelemetryCache: @unchecked Sendable {
    private let lock = NSLock()
    private let identity = OrbitIPCIdentity.current
    private var snapshot: Data?
    private var statusData: Data?
    private var dashboardData: Data?
    private var code = "inactive"
    private var lastRequest = Date.distantPast
    var recentlyRequested: Bool {
        lock.lock(); defer { lock.unlock() }
        return Date().timeIntervalSince(lastRequest) < 30
    }
    func invalidate(code: String) {
        lock.lock(); defer { lock.unlock() }
        self.code = code; snapshot = nil; statusData = nil; dashboardData = nil
    }
    func publish(status: OrbitTunnelStatus, dashboard: OrbitDashboardTelemetry) {
        let encoder = JSONEncoder()
        let envelope = OrbitTelemetryEnvelope(identity: identity, code: "ready", status: status, dashboard: dashboard)
        let a = try? encoder.encode(status), b = try? encoder.encode(dashboard), c = try? encoder.encode(envelope)
        lock.lock(); defer { lock.unlock() }
        guard let a, let b, let c else {
            code = "encode_error"; snapshot = nil; statusData = nil; dashboardData = nil; return
        }
        code = "ready"; statusData = a; dashboardData = b; snapshot = c
    }
    func reply(to request: Data) -> Data? {
        lock.lock(); defer { lock.unlock() }
        lastRequest = Date()
        if request == OrbitTelemetryEnvelope.hello { return try? JSONEncoder().encode(identity) }
        if request == OrbitTunnelStatus.request { return statusData }
        if request == OrbitDashboardTelemetry.request { return dashboardData }
        if request == OrbitTelemetryEnvelope.request, let snapshot { return snapshot }
        let replyCode = request == OrbitTelemetryEnvelope.request ? code : "unknown_command"
        return try? JSONEncoder().encode(OrbitTelemetryEnvelope(identity: identity, code: replyCode, status: nil, dashboard: nil))
    }
}
