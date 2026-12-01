import SwiftUI
#if canImport(StealthSurfConnect)
import StealthSurfConnect
#endif
import NetworkExtension
import UIKit

@main struct OrbitApp: App {
    var body: some Scene { WindowGroup { Dashboard() } }
}
struct Dashboard: View {
    @State private var link = ""
    @StateObject private var store = ServerStore()
    @StateObject private var metrics = NetworkMetrics()
    @StateObject private var vpn = VPNController()
    @StateObject private var adaptive = OrbitAdaptive()
    @StateObject private var history = OrbitSessionHistory()
    @State private var showHistory = false
    @State private var qrShare: OrbitServer?
    @AppStorage("orbit.shortcut.destination") private var shortcutDestination = ""
    @AppStorage("orbit.adaptive.mode") private var adaptiveMode = OrbitAdaptiveRank.Mode.stability.rawValue
    @AppStorage("orbit.adaptive.autoSelect") private var autoSelect = false
    @AppStorage("orbit.adaptive.failover") private var failover = false
    @State private var showAdaptive = false
    @State private var showTransport = false
    @State private var showEngine = false
    @State private var showStudio = false
    @State private var showIntelligence = false
    @State private var showSubscriptions = false
    @State private var subscriptionPrefill = ""
    @State private var serverSearch = ""
    @State private var serverFilter = "Все"
    @State private var sortByDelay = false
    @State private var globeFocus: UUID?
    @State private var rebirthToken = 0
    @State private var globePowerInFlight = false
    @State private var fullExitAddress = ""
    @State private var showFullExitAddress = false
    @State private var memoryHistory: [Double] = []
    @State private var pingHistory: [Double] = []
    @State private var lastTelemetry: OrbitDashboardTelemetry?
    @State private var lastConnectionStamp: OrbitConnectionStamp?
    @State private var confirmVPNReset = false
    @State private var thermalConstrained = ProcessInfo.processInfo.thermalState == .serious || ProcessInfo.processInfo.thermalState == .critical
    @State private var trafficRate = 0.0
    @State private var uploadRate = 0.0
    @State private var downloadRate = 0.0
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    private var performanceConstrained: Bool { economy || thermalConstrained || lowPower }
    private var pollSeconds: Int { OrbitPerformancePolicy.pollSeconds(constrained: performanceConstrained, laboratory: tab == 2 && settingsRoute == "Laboratory") }
    @State private var mapEditing: OrbitServer?
    @State private var mapCountry = "auto"
    @AppStorage("orbit.studio.haptics") private var haptics = true
    @AppStorage("orbit.studio.oled") private var oled = false
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(OrbitAppearance.themeKey) private var themeName = OrbitTheme.gravity.rawValue
    @AppStorage(OrbitAppearance.glowKey) private var glow = 0.65
    @AppStorage(OrbitAppearance.starsKey) private var stars = true
    @AppStorage(OrbitAppearance.motionKey) private var motion = true
    @AppStorage("orbit.studio.planetSize") private var planetSize = 1.0
    @AppStorage("orbit.studio.spinRate") private var spinRate = 1.0
    @AppStorage("orbit.studio.fps") private var frameRate = 60
    @AppStorage("orbit.studio.rebirthDuration") private var rebirthDuration = 2.5
    @AppStorage("orbit.studio.starDensity") private var starDensity = 1.0
    @AppStorage("orbit.studio.panelOpacity") private var panelOpacity = 0.018
    @AppStorage("orbit.studio.outlineWidth") private var outlineWidth = 0.5
    @AppStorage("orbit.studio.accent") private var accentName = OrbitAccent.red.rawValue
    @AppStorage("orbit.studio.economy") private var economy = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var appearance: OrbitAppearance {
        .init(theme: OrbitTheme(rawValue: themeName) ?? .gravity, glow: glow, stars: stars, motion: motion && !reduceMotion, oled: oled, planetSize: planetSize, spinRate: spinRate, fps: frameRate, rebirthDuration: rebirthDuration, density: starDensity, panelOpacity: panelOpacity, outlineWidth: outlineWidth, accent: OrbitAccent(rawValue: accentName) ?? .red, economy: performanceConstrained)
    }
    @AppStorage("orbit.studio.intro") private var introEnabled = true
    @State private var introFinished = false
    @State private var introSettling = false
    @State private var introRevealed = false
    private var introPresented: Bool {
        introEnabled && !reduceMotion && !lowPower && !introFinished && tab == 0
    }
    private var introHolding: Bool { introPresented && !introSettling }
    @State private var tab = 0
    @State private var showImport = false
    @State private var showStealthSurf = false
    @State private var showNetworkSettings = false
    @State private var networkScope = OrbitNetworkSettingsView.Scope.all
    @State private var adaptiveScope = OrbitAdaptiveView.Scope.all
    @State private var expandedLocations = false
    @State private var settingsRoute: String? = nil
    @State private var settingsSearch = ""
    @State private var directConfigID: Int? = nil
    @State private var showVPNError = false
    private var selectedServer: OrbitServer? { store.servers.first { $0.id == store.selected } }
    private var offline: Bool { [.invalid, .disconnected].contains(vpn.status) }
    private var red: Color { appearance.accent.color }
    @State private var showSecurity = false
    private var connected: Bool { vpn.status == .connected }
    private var homeStatusPolling: Bool {
        [.connected, .reasserting].contains(vpn.status) && scenePhase == .active
    }
    private var dashboardSample: OrbitDashboardTelemetry? {
        guard [.connected, .reasserting].contains(vpn.status), let sample = vpn.dashboardTelemetry,
              (0...Double(max(20, pollSeconds * 3))).contains(Date().timeIntervalSince(sample.sampledAt)) else { return nil }
        if let info = vpn.tunnelStatus, OrbitSpectrePolicy.fresh(info.sampledAt), let session = info.sessionIdentity,
           (sample.session != session || sample.profileID != info.activeProfileID) { return nil }
        return sample
    }
    private var homeTunnelMemory: String {
        guard active else { return "—" }
        guard let bytes = dashboardSample?.memoryBytes else { return vpn.dashboardChecking ? "…" : "—" }
        return String(format: "%.1f", locale: Locale(identifier: "ru_RU"), Double(bytes) / 1_000_000)
    }
    private var active: Bool { connected || vpn.status == .connecting || vpn.status == .reasserting }
    private var globePowerEnabled: Bool { !globePowerInFlight && !(adaptive.busy && !active) && vpn.status != .disconnecting }
    private var globeStatus: String {
        switch vpn.status {
        case .connected: return "VPN включён"
        case .connecting: return "Подключение…"
        case .reasserting: return "Восстановление…"
        case .disconnecting: return "Отключение…"
        default: return globePowerInFlight ? "Подключение…" : "VPN выключен"
        }
    }
    private var homeTCPValue: String {
        guard connected || vpn.status == .reasserting else { return "—" }
        guard let sample = dashboardSample else { return vpn.telemetryError.isEmpty ? "…" : "—" }
        if sample.recovering { return "…" }
        if let delay = sample.tcpMilliseconds { return String(delay) }
        return sample.tcpState == "unsupported" ? "—" : sample.tcpState == "timeout" ? "—" : "…"
    }
    private var homeTCPNote: String {
        guard active else { return "Нет соединения" }
        guard let sample = dashboardSample, !sample.recovering else { return vpn.telemetryError.isEmpty ? "Измерение…" : "Нет телеметрии" }
        switch sample.tcpState {
        case "measured": return "Сервер доступен"
        case "timeout": return "Нет ответа TCP"
        case "unsupported": return "Не TCP-профиль"
        default: return "Измерение…"
        }
    }
    private func recordTelemetry(_ sample: OrbitDashboardTelemetry?) {
        guard let sample, sample != lastTelemetry else { return }
        if let last = lastTelemetry, last.session == sample.session {
            let dt = sample.sampledAt.timeIntervalSince(last.sampledAt)
            uploadRate = OrbitPerformancePolicy.rate(previous: last.sentBytes, current: sample.sentBytes, seconds: dt) ?? 0
            downloadRate = OrbitPerformancePolicy.rate(previous: last.receivedBytes, current: sample.receivedBytes, seconds: dt) ?? 0
            trafficRate = uploadRate + downloadRate
        } else { memoryHistory = []; pingHistory = []; trafficRate = 0; uploadRate = 0; downloadRate = 0 }
        if let bytes = sample.memoryBytes {
            memoryHistory.append(Double(bytes) / 1_000_000)
            if memoryHistory.count > 30 { memoryHistory.removeFirst() }
        }
        if let delay = sample.tcpMilliseconds, lastTelemetry?.probeID != sample.probeID || pingHistory.isEmpty {
            pingHistory.append(Double(delay))
            if pingHistory.count > 30 { pingHistory.removeFirst() }
        }
        lastTelemetry = sample
    }
    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 680
            let inset: CGFloat = geo.size.width < 375 ? 12 : 18
            let globeHeight = max(120, min(geo.size.width * 0.96, geo.size.height - 411))
            let introCenter = geo.size.height * 0.39
            let statusHeight: CGFloat = 177
            let freeSpace = max(0, geo.size.height - (compact ? 3 : 6) - 54 - globeHeight - statusHeight - 26 - 136)
            let globeHomeCenter = CGFloat(54) + (compact ? 3 : 6) + freeSpace * 0.5 + globeHeight / 2
            let introShift = introCenter - globeHomeCenter
            ZStack {
                if tab == 2 { OrbitSettingsBackdrop() } else { OrbitSpaceBackground(minimal: tab == 0) }
                if introPresented {
                    OrbitBinaryRain(centerY: introCenter, planetRadius: globeHeight * 0.40)
                        .opacity(introHolding ? 1 : 0).allowsHitTesting(false)
                }
                if tab == 0 {
                    ZStack(alignment: .bottom) {
                        VStack(spacing: 0) {
                            homeHeader.opacity(introHolding ? 0 : 1)
                            Spacer(minLength: 0)
                            OrbitGlobe(connected: connected, motion: appearance.motion && scenePhase == .active && !expandedLocations && !showIntelligence && !showStealthSurf && !showImport && !showSubscriptions && !showEngine && !showNetworkSettings && !showTransport && !showAdaptive && !showSecurity && !showStudio && !showHistory, celestial: appearance.theme == .celestial, theme: appearance.theme, economy: appearance.economy, glow: appearance.intensity, size: appearance.size, spinRate: appearance.speed, frameRate: appearance.fps, rebirthDuration: appearance.duration, markers: introHolding ? [] : mapMarkers, selected: globeFocus, interactive: !introPresented && !expandedLocations, rebirthToken: rebirthToken, powerEnabled: globePowerEnabled, powerLabel: active ? "Отключить VPN" : "Подключить VPN", powerValue: globeStatus, onPower: toggleGlobeVPN, onInteract: { globeFocus = nil }, onSelect: { id in store.selected = id; globeFocus = id })
                                .frame(height: globeHeight)
                                .background { Circle().strokeBorder(appearance.theme.edge.opacity((appearance.economy ? 0.08 : 0.18) * appearance.intensity), lineWidth: 7).blur(radius: 17).padding(globeHeight * 0.10).allowsHitTesting(false) }
                                .scaleEffect(introHolding ? 1.04 : 1)
                                .offset(y: introHolding ? introShift : 0)
                                .opacity(introHolding && !introRevealed ? 0 : 1)
                                .zIndex(introPresented ? 2 : 0)
                            Text(active ? "КОСНИСЬ ЗЕМЛИ ДЛЯ ОТКЛЮЧЕНИЯ" : "КОСНИСЬ ЗЕМЛИ ДЛЯ ПОДКЛЮЧЕНИЯ")
                                .font(.system(size: 9, weight: .medium)).tracking(1).foregroundStyle(.secondary)
                                .frame(height: 16).opacity(introHolding ? 0 : 1)
                            connectionGlassCard
                                .frame(height: statusHeight).padding(.top, 10)
                                .opacity(introHolding ? 0 : 1)
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: 600, maxHeight: .infinity)
                        .padding(.horizontal, inset).padding(.top, compact ? 3 : 6).padding(.bottom, 136)
                        .blur(radius: expandedLocations ? 15 : 0)
                        .allowsHitTesting(!expandedLocations && !introPresented)
                        if expandedLocations {
                            Color.black.opacity(0.13).ignoresSafeArea().onTapGesture { toggleLocations(false) }
                                .accessibilityLabel("Закрыть список локаций").accessibilityAddTraits(.isButton)
                        }
                        locationCards(maxListHeight: max(130, geo.size.height * 0.44))
                            .frame(maxWidth: 600).padding(.horizontal, inset).padding(.bottom, compact ? 12 : 22)
                            .opacity(introHolding ? 0 : 1).allowsHitTesting(!introPresented)
                    }
                } else if tab == 1 {
                        ScrollView {
                            VStack(spacing: 12) {
                                header("Серверы")
                                HStack { Image(systemName: "magnifyingglass").foregroundStyle(.secondary); TextField("Поиск сервера", text: $serverSearch) }.padding(12).orbitPanel()
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 7) {
                                        ForEach(["Все", "Быстрые", "Избранное", "Подписки", "StealthSurf"], id: \.self) { filter in
                                            Button { serverFilter = filter } label: { Text(filter).font(.caption).padding(.horizontal, 10).frame(height: 40).background(serverFilter == filter ? appearance.theme.edge.opacity(0.09) : .clear, in: Capsule()).orbitPanel(20) }
                                        }
                                    }
                                }
                                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                                    OrbitActionTile(title: "Подписки", subtitle: "Управление", symbol: "list.bullet.rectangle") { showSubscriptions = true }
                                    OrbitActionTile(title: "ORBIT Adaptive", subtitle: "Подбор сервера", symbol: "waveform.path.ecg") { openAdaptive(.all) }
                                    OrbitActionTile(title: "Добавить", subtitle: "Профиль или QR", symbol: "plus.circle") { showImport = true }
                                    #if canImport(StealthSurfConnect)
                                    OrbitActionTile(title: "StealthSurf", subtitle: "Личный кабинет", symbol: "network") { directConfigID = nil; showStealthSurf = true }
                                    #endif
                                }
                                HStack { Text("Список серверов").font(.caption.weight(.medium)); Spacer(); Button { sortByDelay.toggle() } label: { Label(sortByDelay ? "Задержка" : "Избранное", systemImage: "arrow.up.arrow.down").font(.caption2).padding(8).orbitPanel(12) } }
                                if visibleServers.isEmpty { Text("Нет серверов в этой категории").font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(20).orbitPanel() }
                                VStack(spacing: 0) {
                                    ForEach(visibleServers) { server in
                                        HStack(spacing: 0) {
                                            Button { try? store.updateProfile(server.id, favorite: server.favorite != true) } label: { Image(systemName: server.favorite == true ? "star.fill" : "star").foregroundStyle(appearance.theme.edge).frame(width: 44, height: 48).contentShape(Rectangle()) }.accessibilityLabel("Избранное")
                                            Button { store.selected = server.id; globeFocus = server.mapLocation == nil ? nil : server.id; tab = 0; expandedLocations = false } label: {
                                                HStack(spacing: 8) {
                                                    VStack(alignment: .leading, spacing: 4) { Text(server.name).font(.system(size: 14, weight: .medium)).lineLimit(1); Text(server.stealthSurfConfigID != nil ? "StealthSurf" : server.subscription?.title ?? "Профиль").font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                                                    Spacer(minLength: 4)
                                                    Text(server.latestTCPProbe?.delay.map { "\($0) мс TCP" } ?? "—").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                                                    Image(systemName: store.selected == server.id ? "checkmark.circle.fill" : "chevron.right").font(.caption).foregroundStyle(appearance.theme.edge)
                                                }.padding(.trailing, 12).frame(minHeight: 52).contentShape(Rectangle())
                                            }
                                        }.background(store.selected == server.id ? appearance.theme.edge.opacity(0.065) : .clear, in: RoundedRectangle(cornerRadius: 12))
                                        .contextMenu {
                                            Button("Локация на планете") { mapCountry = server.mapCountry ?? "auto"; mapEditing = server }
                                            Button("Показать QR профиля") { qrShare = server }
                                        }
                                        if server.id != visibleServers.last?.id { Divider().opacity(0.23).padding(.horizontal, 12) }
                                    }
                                }.orbitPanel(17)

                            }
                        }
                        .frame(maxWidth: 600).padding(.horizontal, inset)
                } else {
                    VStack(spacing: 0) {
                        header(settingsRoute ?? "Настройки")
                        ScrollView {
                            VStack(alignment: .leading, spacing: 14) {
                                if settingsRoute == nil { HStack { Image(systemName: "magnifyingglass").foregroundStyle(.secondary); TextField("Поиск по настройкам", text: $settingsSearch) }.padding(14).orbitPanel(18) }
                                settingsContent
                            }
                                .padding(.horizontal, inset).padding(.vertical, 16)
                                .frame(maxWidth: 600)
                        }.frame(maxWidth: .infinity)
                    }.environment(\.orbitSettingsGlass, true).tint(.white)
                }
                if introPresented {
                    OrbitIntroForeground(centerY: introCenter, planetRadius: globeHeight * 0.42)
                        .opacity(introHolding ? 1 : 0).allowsHitTesting(false)
                    Color.clear.contentShape(Rectangle()).onTapGesture { finishIntro() }
                        .accessibilityLabel("Пропустить заставку").accessibilityAddTraits(.isButton)
                }
            }
        }.foregroundStyle(.white).buttonStyle(OrbitTapStyle()).preferredColorScheme(.dark)
        .environment(\.orbitAppearance, appearance)
        .scrollIndicators(.hidden)
        .task { do { try await vpn.load() } catch { vpn.errorMessage = "Не удалось загрузить конфигурацию VPN (код \((error as NSError).code))" }; handleShortcut() }
        .task(id: connected) {
            metrics.invalidateMeasurements()
            if connected { metrics.refreshExit(whileConnected: { vpn.status == .connected }) }
            else { metrics.clearExit() }
        }
        .onChange(of: vpn.dashboardTelemetry) { _, sample in recordTelemetry(sample) }
        .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)) { _ in
            thermalConstrained = [.serious, .critical].contains(ProcessInfo.processInfo.thermalState)
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name.NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .task(id: homeStatusPolling ? pollSeconds : 0) {
            guard homeStatusPolling else { return }
            while !Task.isCancelled && homeStatusPolling {
                vpn.refreshTelemetry()
                do { try await Task.sleep(nanoseconds: UInt64(pollSeconds) * 1_000_000_000) } catch { break }
            }
        }
        .task {
            guard introPresented else { introFinished = true; return }
            withAnimation(.easeInOut(duration: 0.85)) { introRevealed = true }
            try? await Task.sleep(nanoseconds: 3_650_000_000)
            guard !Task.isCancelled else { return }
            finishIntro()
        }
        .onChange(of: shortcutDestination) { _, _ in handleShortcut() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { handleShortcut(); if connected { metrics.refreshExit(whileConnected: { vpn.status == .connected }) } }
        }
        .onChange(of: vpn.tunnelStatus?.networkObservation?.episode) { _, _ in
            if vpn.status == .connected, let info = vpn.tunnelStatus { try? store.recordNetworkObservation(info) }
        }
        .onChange(of: OrbitConnectionStamp(vpn.tunnelStatus)) { _, new in
            guard let new, lastConnectionStamp != new else { return }
            lastConnectionStamp = new
            metrics.invalidateMeasurements(); metrics.clearExit()
            if connected && !new.recovering { metrics.refreshExit(whileConnected: { vpn.status == .connected }) }
        }
        .onChange(of: vpn.errorMessage) { _, value in if !value.isEmpty { showVPNError = true } }
        .alert("Подключение", isPresented: $showVPNError) { Button("ОК", role: .cancel) {} } message: { Text(vpn.errorMessage) }
        .onChange(of: vpn.status) { _, value in
            switch value {
            case .connected: history.record("VPN подключён"); vpn.refreshDashboardTelemetry(); vpn.refreshTunnelStatus()
            case .connecting: history.record("Подключение")
            case .reasserting: history.record("Восстановление"); vpn.refreshDashboardTelemetry(); vpn.refreshTunnelStatus()
            case .disconnected: history.record("VPN отключён"); memoryHistory = []; pingHistory = []; lastTelemetry = nil; lastConnectionStamp = nil; trafficRate = 0; uploadRate = 0; downloadRate = 0
            default: break
            }
        }
        .fullScreenCover(isPresented: $showHistory) { OrbitHistoryView(history: history) }
        .fullScreenCover(item: $qrShare) { OrbitQRShareView(server: $0) }
        #if canImport(StealthSurfConnect)
        .fullScreenCover(isPresented: $showStealthSurf) {
            NavigationStack {
                StealthSurfConsoleView(initialConfigID: directConfigID, onSync: { snapshots in
                    try await MainActor.run {
                        try store.syncStealthSurf(snapshots.map { ($0.configID, $0.connectionURL) })
                    }
                }, onConnection: { snapshot in
                    try await MainActor.run {
                        try store.importStealthSurf(configID: snapshot.configID, link: snapshot.connectionURL)
                    }
                })

            }
        }
        #endif
        .fullScreenCover(item: $mapEditing) { server in
            NavigationStack {
                List {
                    Picker("Страна", selection: $mapCountry) {
                        Text("Из флага в названии").tag("auto")
                        Text("Не показывать").tag("none")
                        ForEach(OrbitMapLocation.catalog) { Text($0.name).tag($0.id) }
                    }
                    Text("Точка обозначает заявленную страну, не точное положение сервера.").font(.caption)
                    Button("Сохранить") {
                        do { try store.updateProfile(server.id, country: mapCountry); mapEditing = nil }
                        catch { store.message = "Не удалось сохранить локацию." }
                    }
                }.orbitList().orbitPage("Локация сервера", onBack: { mapEditing = nil })
            }
        }
        .fullScreenCover(isPresented: $showIntelligence) { OrbitIntelligenceView(store: store, vpn: vpn, metrics: metrics, adaptive: adaptive) }
        .fullScreenCover(isPresented: $showSubscriptions, onDismiss: { subscriptionPrefill = "" }) { OrbitSubscriptionsView(store: store, vpn: vpn, initialURL: subscriptionPrefill) }
        .fullScreenCover(isPresented: $showStudio) { OrbitStudioView() }
        .fullScreenCover(isPresented: $showEngine) { OrbitEngineView(vpn: vpn, profile: selectedServer?.link) }
        .fullScreenCover(isPresented: $showTransport) { OrbitTransportView(store: store, vpn: vpn) }
        .fullScreenCover(isPresented: $showAdaptive) { OrbitAdaptiveView(store: store, vpn: vpn, adaptive: adaptive, scope: adaptiveScope) }
        .fullScreenCover(isPresented: $showSecurity) { OrbitSecurityView(store: store, vpn: vpn) }
        .fullScreenCover(isPresented: $showNetworkSettings) { OrbitNetworkSettingsView(vpn: vpn, scope: networkScope) }
        .fullScreenCover(isPresented: $showImport, onDismiss: { if !subscriptionPrefill.isEmpty { showSubscriptions = true } }) {
            NavigationStack {
                List {
                    TextEditor(text: $link).frame(minHeight: 100).textInputAutocapitalization(.never).autocorrectionDisabled()
                    OrbitQRImportButton(text: $link)
                    Button("Проверить и импортировать") {
                        let value = link.trimmingCharacters(in: .whitespacesAndNewlines)
                        if value.hasPrefix("https://") {
                            subscriptionPrefill = value; link = ""; showImport = false
                        } else {
                            Task { await store.add(value); if store.vaultAvailable { link = "" } }
                        }
                    }.disabled(store.busy || !store.vaultAvailable || link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if !store.vaultAvailable { Button("Открыть хранилище повторно") { store.reloadVault() } }
                    Text(store.message)
                    ForEach(store.servers) { server in
                        Button { store.selected = server.id; showImport = false } label: { HStack { Text(server.name); Spacer(); if store.selected == server.id { Image(systemName: "checkmark") } } }
                    }
                }.orbitList().orbitPage("Импорт профиля", onBack: { showImport = false })
            }
        }
    }
    private var homeHeader: some View {
        HStack(spacing: 9) {
            ZStack {
                Circle().stroke(red, lineWidth: 1.5).frame(width: 20, height: 20)
                Ellipse().stroke(red, lineWidth: 1.5).frame(width: 34, height: 11).rotationEffect(.degrees(-42))
            }.frame(width: 35, height: 35).accessibilityHidden(true)
            Text("ORBIT").font(.system(size: 22, weight: .semibold)).tracking(1)
            Text("VPN").font(.system(size: 22, weight: .light)).foregroundStyle(.secondary)
            Spacer()
            Button { withAnimation(appearance.motion ? .easeInOut(duration: 0.2) : nil) { settingsRoute = nil; tab = 2 } } label: {
                Image(systemName: "gearshape").font(.system(size: 22, weight: .regular))
                    .frame(width: 44, height: 44).orbitGravityGlass(22)
            }.accessibilityLabel("Настройки")
        }.frame(height: 54)
    }
    private func header(_ title: String) -> some View {
        ZStack {
            Text(title).font(.system(size: 21, weight: .semibold)).multilineTextAlignment(.center).padding(.horizontal, 48)
            HStack {
                Button {
                    if tab == 2, settingsRoute != nil { settingsRoute = nil }
                    else { tab = 0; settingsRoute = nil }
                } label: {
                    Image(systemName: "chevron.left").font(.system(size: 21, weight: .medium)).foregroundStyle(red)
                        .frame(width: 44, height: 44)
                }.accessibilityLabel("Назад")
                Spacer()
            }.padding(.horizontal, 10)
        }.frame(height: 54).frame(maxWidth: .infinity)
    }
    // The Earth is now the sole VPN power control on the dashboard.
    private func toggleGlobeVPN() {
        guard globePowerEnabled, !introPresented, !expandedLocations else { return }
        if haptics { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
        if !active && store.link.isEmpty { toggleLocations(true); return }
        globePowerInFlight = true
        // Both directions use the same local visual effect. VPN work starts immediately.
        if appearance.motion && !appearance.economy && !ProcessInfo.processInfo.isLowPowerModeEnabled { rebirthToken &+= 1 }
        Task {
            defer { globePowerInFlight = false }
            if !active && autoSelect, let kind = adaptive.networkKind, let best = store.recommended(mode: .init(rawValue: adaptiveMode) ?? .stability, network: kind) {
                store.selected = best.id
            }
            let plan = !active && failover && adaptive.networkKind != nil ? store.failoverPlan(mode: .init(rawValue: adaptiveMode) ?? .stability, network: adaptive.networkKind) : nil
            await vpn.toggle(link: store.link, plan: plan, profileID: store.selected, networkKind: adaptive.networkKind)
        }
    }
    private var connectionGlassCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Circle().fill(connected ? red : Color.gray.opacity(0.55)).frame(width: 7, height: 7)
                    .shadow(color: connected ? red.opacity(0.5) : .clear, radius: 5)
                Text(globeStatus.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.8)
                Spacer(minLength: 3)
                if active, let started = dashboardSample?.startedAt {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(sessionClock(started, now: context.date)).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                    }
                } else { Text("00:00:00").font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary) }
            }
            if connected { exitIPRow }
            else {
                VStack(alignment: .leading, spacing: 3) {
                    Text("ВНЕШНИЙ IP").font(.system(size: 9, weight: .medium)).tracking(1.1).foregroundStyle(.secondary)
                    Text("—").font(.system(size: 18, design: .monospaced)).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider().opacity(0.16)
            HStack(alignment: .top, spacing: 12) {
                telemetryMetric("TCP-ПИНГ", homeTCPValue, "мс", homeTCPNote, pingHistory, red)
                Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.5)
                telemetryMetric("ПАМЯТЬ ТУННЕЛЯ", homeTunnelMemory, "МБ", active ? "Обновление · 3 сек" : "Нет соединения", memoryHistory, Color.white.opacity(0.55))
            }
        }.padding(15).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).orbitGravityGlass(23)
    }
    private func sessionClock(_ start: Date, now: Date) -> String {
        let s = max(0, Int(now.timeIntervalSince(start)))
        return String(format: "%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60)
    }
    private func telemetryMetric(_ title: String, _ value: String, _ unit: String, _ note: String, _ samples: [Double], _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 9, weight: .medium)).tracking(0.8).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.system(size: 25, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                Text(unit).font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Text(note).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            OrbitTelemetryGraph(samples: active ? samples : [], color: color).frame(height: 15)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
    private var exitIPPreview: String {
        if metrics.ipChecking && metrics.ip == "—" { return "Проверка…" }
        let address = metrics.ip
        guard metrics.ipVersion == "IPv6", address.count > 16 else { return address }
        let groups = address.split(separator: ":", omittingEmptySubsequences: true)
        if groups.count >= 4 {
            return groups.prefix(2).joined(separator: ":") + "…" + groups.suffix(2).joined(separator: ":")
        }
        return String(address.prefix(7)) + "…" + String(address.suffix(6))
    }
    private var exitIPRow: some View {
        Button {
            guard metrics.ip != "—" else { return }
            fullExitAddress = metrics.ip
            showFullExitAddress = true
        } label: {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("ВНЕШНИЙ " + metrics.ipVersion.uppercased()).font(.system(size: 9, weight: .medium)).tracking(1.1).foregroundStyle(.secondary)
                    Text(exitIPPreview).font(.system(size: 18, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.65)
                }
                Spacer(minLength: 5)
                if let flag = metrics.ipFlag { Text(flag).font(.system(size: 22)) }
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(OrbitTapStyle())
        .disabled(metrics.ip == "—")
        .accessibilityLabel(metrics.ipVersion + " " + metrics.ip)
        .accessibilityHint("Показать полный адрес и скопировать")
        .alert("Внешний IP", isPresented: $showFullExitAddress) {
            Button("Скопировать") { UIPasteboard.general.string = fullExitAddress }
            Button("Закрыть", role: .cancel) {}
        } message: { Text(fullExitAddress) }
    }
    private func toggleLocations(_ value: Bool) {
        withAnimation(appearance.motion ? .easeInOut(duration: 0.24) : nil) { expandedLocations = value }
    }
    private func openNetwork(_ scope: OrbitNetworkSettingsView.Scope) {
        networkScope = scope; showNetworkSettings = true
    }
    private func openAdaptive(_ scope: OrbitAdaptiveView.Scope) {
        adaptiveScope = scope; showAdaptive = true
    }
    private func choose(_ server: OrbitServer) {
        store.selected = server.id; globeFocus = server.mapLocation == nil ? nil : server.id
        toggleLocations(false)
    }
    private func flag(_ server: OrbitServer?) -> String? {
        guard let code = server?.mapLocation?.id, code.count == 2 else { return nil }
        return code.unicodeScalars.compactMap { UnicodeScalar($0.value + 127397) }.map(String.init).joined()
    }
    private func serverRow(_ server: OrbitServer?, arrow: Bool) -> some View {
        HStack(spacing: 13) {
            Group {
                if let flag = flag(server) { Text(flag).font(.system(size: 29)) }
                else { Image(systemName: "server.rack").font(.system(size: 25, weight: .light)).foregroundStyle(.secondary) }
            }.frame(width: 36)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    if let s = server, vpn.status == .connected, vpn.tunnelStatus?.activeProfileID == s.id {
                        Circle().fill(red).frame(width: 8, height: 8)
                    }
                    Text(server?.name ?? "Выбрать сервер").font(.system(size: 17)).lineLimit(1)
                }
                if let s = server {
                    let source = s.stealthSurfConfigID != nil ? "StealthSurf" : s.subscription?.title ?? s.mapLocation?.name ?? "Профиль"
                    let delay = s.latestTCPProbe?.delay.map { "\($0) мс TCP" }
                    Text(delay.map { source + " · " + $0 } ?? (source + " · без измерения")).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2)
                } else { Text("Добавьте профиль или подписку").font(.system(size: 12)).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            if arrow { Image(systemName: expandedLocations ? "chevron.up" : "chevron.down").font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary) }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.vertical, 14)
            .frame(minHeight: 66).contentShape(Rectangle())
    }
    private func locationCards(maxListHeight: CGFloat) -> some View {
        VStack(spacing: 10) {
            if expandedLocations {
                VStack(spacing: 0) {
                    HStack {
                        Text("Локации").font(.system(size: 15, weight: .medium)).foregroundStyle(.secondary)
                        Spacer()
                        Button { openAdaptive(.network) } label: {
                            Image(systemName: "arrow.clockwise").foregroundStyle(red).frame(width: 42, height: 42)
                        }.accessibilityLabel("Проверить серверы")
                        Button { openAdaptive(.auto) } label: {
                            Image(systemName: "wifi").foregroundStyle(red).frame(width: 42, height: 42)
                        }.accessibilityLabel("Автоподбор")
                    }.padding(.horizontal, 18)
                    Divider().opacity(0.20)
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(store.servers.filter { $0.id != store.selected }) { server in
                                Button { choose(server) } label: { serverRow(server, arrow: false) }
                                    .contextMenu {
                                        Button("Локация на планете") { mapCountry = server.mapCountry ?? "auto"; mapEditing = server }
                                        Button("Показать QR профиля") { qrShare = server }
                                        Button(server.favorite == true ? "Убрать из избранного" : "В избранное") { try? store.updateProfile(server.id, favorite: server.favorite != true) }
                                    }
                            }
                            if store.servers.isEmpty { Text("Нет добавленных серверов").font(.subheadline).foregroundStyle(.secondary).padding(14) }
                        }
                    }.frame(maxHeight: min(maxListHeight, CGFloat(max(1, store.servers.count - (selectedServer == nil ? 0 : 1))) * 80))
                    if active { Text("Выбор профиля — для следующего подключения").font(.caption2).foregroundStyle(.secondary).padding(6) }
                    Divider().opacity(0.18)
                    Button { toggleLocations(false); tab = 1 } label: { Label("Все серверы и импорт", systemImage: "list.bullet").frame(maxWidth: .infinity).padding(12) }.font(.subheadline)
                }.orbitGravityGlass(23, expanded: true).transition(.move(edge: .bottom).combined(with: .opacity))
            }
            VStack(spacing: 0) {
                Button { withAnimation(appearance.motion ? .easeInOut(duration: 0.2) : nil) { expandedLocations = false; tab = 1 } } label: { serverRow(selectedServer, arrow: true) }
                Divider().opacity(0.25).padding(.horizontal, 18)
                HStack(spacing: 0) {
                    Button { openSelectedConfig() } label: { Label("Конфигурация", systemImage: "slider.horizontal.3").font(.system(size: 12)).frame(maxWidth: .infinity, minHeight: 44) }
                    Rectangle().fill(Color.white.opacity(0.12)).frame(width: 0.5, height: 27)
                    Button { showStudio = true } label: { Label("ORBIT Studio", systemImage: "sparkles").font(.system(size: 12)).frame(maxWidth: .infinity, minHeight: 44) }
                }.foregroundStyle(.secondary)
            }.orbitGravityGlass(23)
        }
    }
    private func openSelectedConfig() {
        toggleLocations(false)
        #if canImport(StealthSurfConnect)
        if let id = selectedServer?.stealthSurfConfigID { directConfigID = id; showStealthSurf = true; return }
        #endif
        if selectedServer == nil { showImport = true } else { showTransport = true }
    }
    private func settingsRow(_ title: String, _ symbol: String, detail: String = "", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 15) {
                Image(systemName: symbol).font(.system(size: 21, weight: .light)).foregroundStyle(red).frame(width: 27)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 16, weight: .medium)).multilineTextAlignment(.leading)
                    if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
            }.padding(.horizontal, 19).padding(.vertical, 10).frame(minHeight: 51).contentShape(Rectangle())
        }
    }
    @ViewBuilder private var settingsContent: some View {
        switch settingsRoute {
        case "Подписка":
            VStack(spacing: 0) {
                settingsRow("Управление подписками", "square.stack") { showSubscriptions = true }
                settingsRow("Импорт профиля / QR", "plus.circle") { showImport = true }
                #if canImport(StealthSurfConnect)
                settingsRow("StealthSurf", "globe") { directConfigID = nil; showStealthSurf = true }
                #endif
                settingsRow("Все серверы", "server.rack") { tab = 1; settingsRoute = nil }
            }.orbitPanel(25)
        case "Подключение":
            VStack(spacing: 0) {
                settingsRow("Восстановление и MTU", "power") { openNetwork(.connection) }
                settingsRow("Транспорт и TLS", "point.3.connected.trianglepath.dotted") { showTransport = true }
                settingsRow("История соединений", "clock.arrow.circlepath") { showHistory = true }
            }.orbitPanel(25)
        case "Laboratory":
            laboratoryContent
        case "Другое":
            VStack(spacing: 0) {
                HStack { Text("Версия приложения"); Spacer(); Text("Build " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—")).foregroundStyle(.secondary) }.padding(17)
                Divider().opacity(0.15)
                HStack { Text("Версия Ferrum"); Spacer(); Text("Ferrum " + (Bundle.main.object(forInfoDictionaryKey: "OrbitFerrumVersion") as? String ?? "—")).foregroundStyle(.secondary) }.padding(17)
                Divider().opacity(0.15)
                Link(destination: URL(string: "https://t.me/sharleeey")!) { HStack { Text("Telegram"); Spacer(); Text("@sharleeey").foregroundStyle(.secondary); Image(systemName: "chevron.right").font(.caption) }.padding(17) }
                settingsRow("История соединений", "clock.arrow.circlepath") { showHistory = true }
            }.orbitPanel(25)
        case "Предложить идею":
            VStack(alignment: .leading, spacing: 15) {
                Text("Отправьте предложение разработчику ORBIT.").foregroundStyle(.secondary)
                Link(destination: URL(string: "https://t.me/sharleeey")!) { Label("@sharleeey", systemImage: "paperplane").frame(maxWidth: .infinity).padding(12).orbitControl(22) }
            }.padding(18).orbitPanel(25)
        default:
            if settingsSearch.isEmpty { sectionTitle("ПОДКЛЮЧЕНИЕ") }
            VStack(spacing: 0) {
                if matchesSettings("Профили подписки серверы StealthSurf импорт") { settingsRow("Профили и подписки", "square.stack", detail: "Импорт, обновление и личный кабинет") { settingsRoute = "Подписка" } }
                if matchesSettings("Движок ядро Xray Ferrum sing-box Mihomo") { settingsRow("Движок соединения", "cpu", detail: "Выбор ядра и проверка совместимости") { showEngine = true } }
                if matchesSettings("Диагностика пинг память лаборатория") { settingsRow("Диагностика", "waveform.path.ecg", detail: "Туннель, задержка, память и трафик") { settingsRoute = "Laboratory" } }
                if matchesSettings("Подключение MTU транспорт TLS восстановление") { settingsRow("Подключение", "power", detail: "Восстановление, MTU и транспорт") { settingsRoute = "Подключение" } }
                if matchesSettings("Авторежим подбор серверов") { settingsRow("Автоподбор", "wand.and.stars", detail: "Выбор подходящего сервера") { openAdaptive(.auto) } }
                if matchesSettings("Автовыбор сеть Wi-Fi LTE") { settingsRow("Автовыбор по сети", "wifi", detail: "Подбор с учётом типа сети") { openAdaptive(.network) } }
            }.orbitPanel(22)
            if settingsSearch.isEmpty { sectionTitle("СЕТЬ И ЗАЩИТА") }
            VStack(spacing: 0) {
                if matchesSettings("ORBIT SHIELD безопасность защита") { settingsRow("ORBIT SHIELD", "lock.shield", detail: "Защита соединения и проверка утечек") { showSecurity = true } }
                if matchesSettings("Маршрутизация правила GeoIP GeoSite") { settingsRow("Маршрутизация", "arrow.triangle.branch", detail: "Правила направления трафика") { openNetwork(.routing) } }
                if matchesSettings("Сеть DNS системные службы") { settingsRow("Сеть и DNS", "globe", detail: "Разрешение адресов и сетевые службы") { openNetwork(.network) } }
            }.orbitPanel(22)
            if settingsSearch.isEmpty { sectionTitle("ПРИЛОЖЕНИЕ") }
            VStack(spacing: 0) {
                if matchesSettings("ORBIT Studio интерфейс оформление анимации") { settingsRow("ORBIT Studio", "paintpalette", detail: "Оформление, эффекты и энергосбережение") { showStudio = true } }
                if matchesSettings("ORBIT Intelligence помощник") { settingsRow("ORBIT Intelligence", "sparkles", detail: "Инструменты анализа профилей") { showIntelligence = true } }
                if matchesSettings("Другое версия о приложении история") { settingsRow("О приложении", "info.circle", detail: "Версия, история и поддержка") { settingsRoute = "Другое" } }
                if matchesSettings("Предложить идею обратная связь") { settingsRow("Предложить идею", "lightbulb", detail: "Связаться с разработчиком") { settingsRoute = "Предложить идею" } }
            }.orbitPanel(22)
        }
    }
    private func matchesSettings(_ text: String) -> Bool { settingsSearch.isEmpty || text.localizedCaseInsensitiveContains(settingsSearch) }
    private var laboratoryContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Состояние туннеля").font(.title2.weight(.semibold))
            Text("Фактические данные расширения · обновление каждые \(pollSeconds) сек").font(.caption).foregroundStyle(.secondary)
            diagnosticRow("Статус iOS", vpn.label, "checkmark.shield")
            diagnosticRow("Пакетный мост", vpn.tunnelStatus.map { $0.bridgeConnected ? "Работает" : "Не активен" } ?? "Не подтверждён", "network")
            diagnosticRow("Движок", vpn.tunnelStatus.map { $0.engineRunning ? ($0.activeEngine ?? "Работает") : "Не запущен" } ?? "Не подтверждён", "cpu")
            if !vpn.telemetryError.isEmpty { Text(vpn.telemetryError).font(.caption).foregroundStyle(.orange) }
            if !vpn.statusTelemetryError.isEmpty && vpn.statusTelemetryError != vpn.telemetryError { Text(vpn.statusTelemetryError).font(.caption).foregroundStyle(.orange) }
            diagnosticRow("IPC", vpn.ipcDetail, "arrow.left.arrow.right")
            Text(vpn.echoDetail).font(.caption).foregroundStyle(.secondary)
            DisclosureGroup("Подпись и конфигурация VPN") {
                Text(vpn.signingReport).font(.caption).textSelection(.enabled)
                Text(vpn.managerReport).font(.caption).textSelection(.enabled)
                Button("Проверить установленную подпись") { Task { await vpn.inspectInstallation() } }.disabled(vpn.inspecting)
                Button("Пересоздать конфигурацию ORBIT", role:.destructive) { confirmVPNReset = true }.disabled(active || vpn.status == .disconnecting || vpn.resetting)
                if !vpn.resetMessage.isEmpty { Text(vpn.resetMessage).font(.caption) }
            }.alert("Удалить только конфигурации ORBIT?",isPresented:$confirmVPNReset) {
                Button("Отмена",role:.cancel) {}
                Button("Удалить",role:.destructive) { Task { await vpn.resetOwnConfiguration() } }
            } message: { Text("Профили серверов, сертификат, другие VPN и приложения сохраняются. После этого подключитесь заново.") }
            if let error = dashboardSample?.memoryError { Text(error).font(.caption).foregroundStyle(.orange) }
            if let sample = dashboardSample { Text("Телеметрия: " + sample.sampledAt.formatted(date: .omitted, time: .standard)).font(.caption2).foregroundStyle(.secondary) }
            if let bytes = OrbitAppMemory.footprint() { diagnosticRow("Память приложения", String(format: "%.1f МБ", Double(bytes) / 1_000_000), "memorychip") }
            Button { vpn.refreshTelemetry() } label: { Label("Обновить диагностику", systemImage: "arrow.clockwise").frame(maxWidth: .infinity).padding(12).orbitControl(18) }
            diagnosticRow("Энергорежим", performanceConstrained ? "Экономия" : "Обычный", "battery.75")
            diagnosticRow("Memory Guardian", memoryGuardianLabel, "memorychip")
            if let interval = dashboardSample?.probeIntervalSeconds { diagnosticRow("Интервал TCP", "\(interval) сек", "timer") }
            diagnosticRow("Доступность интернета", reachabilityLabel, "globe")
            if let checked = metrics.exitCheckedAt { Text("Последняя внешняя проверка: " + checked.formatted(date: .omitted, time: .standard)).font(.caption2).foregroundStyle(.secondary) }
            Text("Проверка внешнего IP не доказывает отсутствие утечек или исправность всех маршрутов. При ошибке автоматического отключения нет.").font(.caption2).foregroundStyle(.secondary)
            Button { metrics.refreshExit(whileConnected: { vpn.status == .connected }) } label: { Label("Проверить интернет", systemImage: "network").frame(maxWidth: .infinity).padding(12).orbitControl(18) }.disabled(!connected || metrics.ipChecking)
            if let reason = dashboardSample?.recoveryReason { Text("Восстановление: " + reason).font(.caption).foregroundStyle(.secondary) }
            telemetryMetric("ПАМЯТЬ", homeTunnelMemory, "МБ", "Физическая память процесса", memoryHistory, red)
            OrbitTelemetryGraph(samples: memoryHistory, color: red).frame(height: 85)
            if let peak = dashboardSample?.peakBytes { Text("Пик замеров: " + String(format: "%.1f МБ", Double(peak) / 1_000_000)).font(.caption).foregroundStyle(.secondary) }
            Divider().opacity(0.2)
            telemetryMetric("TCP-ПИНГ", homeTCPValue, "мс", homeTCPNote, pingHistory, red)
            diagnosticRow("HTTPS-задержка (не TCP)", metrics.latency, "timer")
            Button { Task { await metrics.measure(whileConnected: { vpn.status == .connected }) } } label: { Label("Измерить HTTPS и скорость", systemImage: "gauge.with.dots.needle.67percent").frame(maxWidth: .infinity).padding(12).orbitControl(18) }.disabled(!connected || metrics.busy)
            Divider().opacity(0.2)
            if let sample = dashboardSample {
                diagnosticRow("Отправлено", ByteCountFormatter.string(fromByteCount: Int64(clamping: sample.sentBytes), countStyle: .decimal), "arrow.up")
                diagnosticRow("Получено", ByteCountFormatter.string(fromByteCount: Int64(clamping: sample.receivedBytes), countStyle: .decimal), "arrow.down")
                diagnosticRow("Исходящая скорость", formatRate(uploadRate), "arrow.up")
                diagnosticRow("Входящая скорость", formatRate(downloadRate), "arrow.down")
            } else { Text(active ? "Нет подтверждённых счётчиков туннеля" : "Подключите VPN для получения показателей").font(.caption).foregroundStyle(.secondary) }
            ShareLink(item: performanceReport) { Label("Поделиться диагностикой", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).padding(12).orbitControl(18) }
            Text("Отчёт не включает IP, адреса серверов, ссылки, ключи API или UUID профилей.").font(.caption2).foregroundStyle(.secondary)
        }.padding(18).orbitPanel(23)
    }
    private func formatRate(_ rate: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: UInt64(min(max(0, rate.isFinite ? rate : 0), 1_000_000_000_000))), countStyle: .decimal) + "/с"
    }
    private var memoryGuardianLabel: String {
        switch dashboardSample?.memoryState {
        case .normal?: return "Стабильно"
        case .elevated?: return "Рост ≥ 16 МиБ"
        case .high?: return "Рост ≥ 32 МиБ"
        default: return "Нет данных"
        }
    }
    private var reachabilityLabel: String {
        guard connected else { return "Нет соединения" }
        if dashboardSample?.pathAvailable == false { return "Сетевой путь недоступен" }
        if metrics.ipChecking { return "Проверка…" }
        guard let date = metrics.exitCheckedAt, Date().timeIntervalSince(date) < 120, let reachable = metrics.exitReachable else { return "Не проверено / устарело" }
        return reachable ? "Ответ внешнего сервиса" : "Нет ответа внешнего сервиса"
    }
    private var performanceReport: String {
        let sample = dashboardSample
        let status = vpn.tunnelStatus
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        let bridge: String
        if let status { bridge = status.bridgeConnected ? "Работает" : "Не активен" }
        else { bridge = "Не подтверждён" }
        let recoveries = status.map { String($0.recoveryCount) } ?? "—"
        let startup: String
        if let value = status?.startupMilliseconds { startup = String(value) }
        else { startup = "—" }
        var lines: [String] = []
        lines.append("ORBIT · диагностика Build " + build)
        lines.append("iOS VPN: " + vpn.label)
        lines.append("Движок: " + (status?.activeEngine ?? "Не подтверждён"))
        lines.append("Мост: " + bridge)
        lines.append("Память туннеля, МБ: " + homeTunnelMemory)
        lines.append("Memory Guardian: " + memoryGuardianLabel)
        lines.append("TCP, мс: " + homeTCPValue)
        lines.append("Внешний ответ: " + reachabilityLabel)
        lines.append("Энергорежим: " + (performanceConstrained ? "Экономия" : "Обычный"))
        lines.append("Исходящая скорость: " + (sample == nil ? "—" : formatRate(uploadRate)))
        lines.append("Входящая скорость: " + (sample == nil ? "—" : formatRate(downloadRate)))
        lines.append("Восстановления: " + recoveries)
        lines.append("Причина: " + (sample?.recoveryReason ?? "—"))
        lines.append("Запуск туннеля, мс: " + startup)
        lines.append("IPC: " + vpn.ipcDetail)
        lines.append(vpn.echoDetail)
        lines.append(vpn.signingReport)
        lines.append(vpn.managerReport)
        lines.append("Ошибки: " + vpn.telemetryError + " " + vpn.statusTelemetryError)
        lines.append("Память: " + (sample?.memoryError ?? "—"))
        return lines.joined(separator: "\n")
    }
    private func finishIntro() {
        guard !introFinished, !introSettling else { return }
        withAnimation(.easeInOut(duration: 0.65)) { introSettling = true; introRevealed = true } completion: { introFinished = true }
    }
    private func handleShortcut() {
        guard let target = OrbitShortcutDestination(rawValue: shortcutDestination) else { return }
        introFinished = true
        shortcutDestination = ""
        switch target {
        case .dashboard: tab = 0; expandedLocations = false; settingsRoute = nil
        case .servers: tab = 0; toggleLocations(true)
        case .security: showSecurity = true
        case .intelligence: showIntelligence = true
        case .subscriptions: showSubscriptions = true
        }
    }
    private var visibleServers: [OrbitServer] {
        let list = store.servers.filter { server in
            let matches = serverSearch.isEmpty || server.name.localizedCaseInsensitiveContains(serverSearch)
            return matches && (serverFilter == "Все" || (serverFilter == "Быстрые" && (server.latestTCPProbe?.delay ?? Int.max) <= 100) || (serverFilter == "Избранное" && server.favorite == true) || (serverFilter == "Подписки" && server.subscription != nil) || (serverFilter == "StealthSurf" && server.stealthSurfConfigID != nil))
        }
        return list.sorted { a, b in
            if sortByDelay {
                let x = a.latestTCPProbe?.delay ?? Int.max, y = b.latestTCPProbe?.delay ?? Int.max
                if x != y { return x < y }
            }
            if (a.favorite == true) != (b.favorite == true) { return a.favorite == true }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }
    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(.system(size: 10, weight: .medium)).tracking(1.7).foregroundStyle(tab == 2 ? Color.white.opacity(0.58) : appearance.theme.edge).padding(.leading, 3)
    }
    private var mapMarkers: [OrbitMapMarker] {
        var seen = Set<String>()
        // One representative per country, selected server has priority.
        let ordered = store.servers.sorted { ($0.id == store.selected ? 0 : 1) < ($1.id == store.selected ? 0 : 1) }
        return ordered.compactMap { server in
            guard let location = server.mapLocation, seen.insert(location.id).inserted else { return nil }
            return OrbitMapMarker(id: server.id, location: location)
        }
    }
    private func quick(_ title: String, _ symbol: String, _ value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: tab == 2 ? 17 : 14, weight: .light)).frame(width: tab == 2 ? 30 : 22).foregroundStyle(tab == 2 ? Color.white : appearance.theme.edge)
                Text(title).font(.system(size: tab == 2 ? 15 : 12, weight: .medium))
                Spacer()
                Text(value).font(.system(size: tab == 2 ? 13 : 11)).foregroundStyle(.secondary).lineLimit(1)
                Image(systemName: "chevron.right").font(.system(size: 9))
            }.frame(minHeight: tab == 2 ? 52 : 44).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
    }
    func iconTile(_ icon: String) -> some View {
        Image(systemName: icon).font(.system(size: 17, weight: .light)).frame(width: 40, height: 40).orbitGlass()
    }
    func nav(_ index: Int, _ icon: String, _ label: String) -> some View {
        Button { tab = index } label: {
            VStack(spacing: 5) { Image(systemName: icon).font(.system(size: 19, weight: .light)); Text(label).font(.system(size: 10)).lineLimit(1).minimumScaleFactor(0.8) }
                .frame(maxWidth: .infinity).padding(.vertical, 7).background(tab == index ? Color.white.opacity(0.025) : .clear, in: Capsule())
        }
    }
    func diagnosticRow(_ name: String, _ value: String, _ icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(tab == 2 ? Color.white : appearance.theme.edge).frame(width: 22)
            Text(name).font(.system(size: tab == 2 ? 14 : 12, weight: .medium))
            Spacer(minLength: 8)
            Text(value).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                .lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.trailing)
        }.frame(minHeight: 44)
    }
}

 
/// Real samples only; no fabricated sparklines when no data is available.
private struct OrbitTelemetryGraph: View {
    let samples: [Double]
    let color: Color
    var body: some View {
        GeometryReader { geo in
            let values = samples.filter { $0.isFinite }
            let low = values.min() ?? 0
            let high = max(low + 1, values.max() ?? 1)
            let width = max(1, geo.size.width)
            let height = max(1, geo.size.height)
            Path { path in
                guard !values.isEmpty else { path.move(to: CGPoint(x: 0, y: height * 0.8)); path.addLine(to: CGPoint(x: width, y: height * 0.8)); return }
                if values.count == 1 { path.addEllipse(in: CGRect(x: width - 5, y: height / 2 - 2, width: 4, height: 4)); return }
                for (i, value) in values.enumerated() {
                    let x = width * CGFloat(i) / CGFloat(values.count - 1)
                    let y = height - 2 - CGFloat((value - low) / (high - low)) * max(1, height - 4)
                    if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
            }.stroke(values.isEmpty ? Color.white.opacity(0.12) : color, style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
        }.accessibilityHidden(true)
    }
}
