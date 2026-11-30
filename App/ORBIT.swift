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
    @State private var globeFocus: UUID?
    @State private var mapEditing: OrbitServer?
    @State private var mapCountry = "auto"
    @AppStorage("orbit.studio.haptics") private var haptics = true
    @AppStorage("orbit.studio.oled") private var oled = false
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(OrbitAppearance.themeKey) private var themeName = OrbitTheme.darkViolet.rawValue
    @AppStorage(OrbitAppearance.glowKey) private var glow = 0.65
    @AppStorage(OrbitAppearance.starsKey) private var stars = true
    @AppStorage(OrbitAppearance.motionKey) private var motion = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var appearance: OrbitAppearance {
        .init(theme: OrbitTheme(rawValue: themeName) ?? .darkViolet, glow: glow, stars: stars, motion: motion && !reduceMotion, oled: oled)
    }
    @State private var tab = 0
    @State private var showImport = false
    @State private var showStealthSurf = false
    @State private var showNetworkSettings = false
    @State private var showSecurity = false
    private var connected: Bool { vpn.status == .connected }
    private var active: Bool { connected || vpn.status == .connecting || vpn.status == .reasserting }
    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 680
            let inset: CGFloat = geo.size.width < 375 ? 12 : 18
            let globeHeight = max(110, min(geo.size.width * 0.85, geo.size.height - (compact ? 340 : 350)))
            ZStack {
                OrbitSpaceBackground()
                VStack(spacing: compact ? 7 : 12) {
                    Text("ORBIT").font(.system(size: 17, weight: .light)).tracking(8).frame(maxWidth: .infinity)
                    if tab == 0 {
                        VStack(spacing: compact ? 7 : 10) {
                                OrbitGlobe(connected: connected, motion: appearance.motion && scenePhase == .active, celestial: appearance.theme == .celestial, glow: appearance.intensity, markers: mapMarkers, selected: globeFocus, onSelect: { id in store.selected = id; globeFocus = id }).frame(height: globeHeight)
                                    .background {
                                        Circle().strokeBorder(appearance.theme.edge.opacity(0.34 * appearance.intensity), lineWidth: 12)
                                            .blur(radius: 24).padding(10)
                                    }
                                HStack(spacing: 9) {
                                    Circle().fill(vpn.status == .reasserting ? Color.orange : connected ? appearance.theme.edge : Color.gray).frame(width: 8, height: 8)
                                    Text(vpn.status == .reasserting ? "ВОССТАНОВЛЕНИЕ" : connected ? "VPN ПОДКЛЮЧЁН" : active ? "ПОДКЛЮЧЕНИЕ" : "НЕ ПОДКЛЮЧЁН").font(.system(size: 10, weight: .medium)).tracking(2).fixedSize(horizontal: false, vertical: true)
                                }
                                HStack(spacing: 14) {
                                    Button {
                                        if haptics { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
                                        Task {
                                            if !active && autoSelect, let kind = adaptive.networkKind, let best = store.recommended(mode: .init(rawValue: adaptiveMode) ?? .stability, network: kind) {
                                                store.selected = best.id
                                            }
                                            let plan = !active && failover && adaptive.networkKind != nil ? store.failoverPlan(mode: .init(rawValue: adaptiveMode) ?? .stability, network: adaptive.networkKind) : nil
                                            await vpn.toggle(link: store.link, plan: plan, profileID: store.selected)
                                        }
                                    } label: {
                                        Image(systemName: "power")
                                            .font(.system(size: 23, weight: .light))
                                            .frame(width: 54, height: 54)
                                            .orbitGlass()
                                            .shadow(color: appearance.theme.edge.opacity(connected ? 0.45 * appearance.intensity : 0.06), radius: 15)
                                    }.accessibilityLabel(active ? "Отключить" : "Подключить").disabled(adaptive.busy && !active)
                                    Button { tab = 1 } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: "server.rack").font(.system(size: 23, weight: .light))
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text("Сервер").font(.caption).foregroundStyle(.secondary)
                                                Text(store.servers.first { $0.id == store.selected }?.name ?? "Выбрать").font(.system(size: 16, weight: .medium)).lineLimit(1)
                                            }
                                            Spacer(minLength: 0)
                                            Image(systemName: "chevron.right").font(.caption)
                                        }.padding(.horizontal, 18).frame(height: 54).orbitGlass()
                                    }
                                }
                                VStack(spacing: 0) {
                                    quick("Маршрутизация", "arrow.triangle.branch", "Правила") { showNetworkSettings = true }
                                    Divider().opacity(0.3)
                                    quick("DNS", "globe", OrbitNetworkSettings.load().dns.title) { showNetworkSettings = true }
                                    Divider().opacity(0.3)
                                    quick("Автоподбор", "waveform.path.ecg", autoSelect ? "Включён" : "Выключен") { showAdaptive = true }
                                    Divider().opacity(0.3)
                                    quick("Intelligence", "sparkles", "Открыть") { showIntelligence = true }
                                }.padding(.horizontal, 12).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
                                if globeFocus != nil { Button("Продолжить вращение") { globeFocus = nil }.font(.caption2).foregroundStyle(.secondary) }
                                if !vpn.errorMessage.isEmpty { Text(vpn.errorMessage == "Import a VLESS or VMess link first" ? "Добавьте подписку в разделе «Серверы»" : vpn.errorMessage).font(.caption2).lineLimit(1).foregroundStyle(.secondary) }

                            }.frame(maxHeight: .infinity, alignment: .top)
                    } else if tab == 1 {
                        ScrollView {
                            VStack(spacing: 12) {
                                Text("Серверы").font(.title2.bold()).frame(maxWidth: .infinity, alignment: .leading)
                                TextField("Поиск сервера", text: $serverSearch).padding(12).orbitGlass()
                                Button { showSubscriptions = true } label: { Label("Управление подписками", systemImage: "list.bullet.rectangle").frame(maxWidth: .infinity).padding().orbitGlass() }
                                Button { showAdaptive = true } label: { Label("ORBIT Adaptive", systemImage: "waveform.path.ecg").frame(maxWidth: .infinity).padding().orbitGlass() }
                                Button { showImport = true } label: { Label("Добавить подписку", systemImage: "plus.circle").frame(maxWidth: .infinity).padding().orbitGlass() }
                                #if canImport(StealthSurfConnect)
                                Button { showStealthSurf = true } label: { Label("StealthSurf", systemImage: "network").frame(maxWidth: .infinity).padding().orbitGlass() }
                                #endif
                                ForEach(store.servers.filter { serverSearch.isEmpty || $0.name.localizedCaseInsensitiveContains(serverSearch) }.sorted { ($0.favorite == true ? 0 : 1) < ($1.favorite == true ? 0 : 1) }) { server in
                                    Button { store.selected = server.id; globeFocus = server.mapLocation == nil ? nil : server.id; tab = 0 } label: {
                                        HStack { Image(systemName: "server.rack"); Text(server.name); Spacer(); if store.selected == server.id { Image(systemName: "checkmark.circle.fill") } }.padding().orbitGlass()
                                    }.contextMenu {
                                        Button(server.favorite == true ? "Убрать из избранного" : "В избранное") { try? store.updateProfile(server.id, favorite: server.favorite != true) }
                                        Button("Локация на планете") { mapCountry = server.mapCountry ?? "auto"; mapEditing = server }
                                        Button("Показать QR профиля") { qrShare = server }
                                    }
                                }
                            }
                        }
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 16) {
                                Text("Настройки").font(.title2.bold())
                                Button { showStudio = true } label: { Label("ORBIT Studio · Темы", systemImage: "sparkles").frame(maxWidth: .infinity).padding(14).orbitGlass() }
                                Button { showAdaptive = true } label: { Label("ORBIT Adaptive", systemImage: "waveform.path.ecg").frame(maxWidth: .infinity).padding(14).orbitGlass() }
                                Button { showEngine = true } label: { Label("Сетевой движок", systemImage: "cpu").frame(maxWidth: .infinity).padding(14).orbitGlass() }
                                Button { showTransport = true } label: { Label("ORBIT Transport", systemImage: "point.3.connected.trianglepath.dotted").frame(maxWidth: .infinity).padding(14).orbitGlass() }
                                Button { showNetworkSettings = true } label: { Label("Сеть и маршрутизация", systemImage: "slider.horizontal.3").frame(maxWidth: .infinity).padding(14).orbitGlass() }
                                Button { showSecurity = true } label: { Label("Security Center", systemImage: "shield.lefthalf.filled").frame(maxWidth: .infinity).padding(14).orbitGlass() }
                                Button { showHistory = true } label: { Label("История соединений", systemImage: "clock.arrow.circlepath").frame(maxWidth: .infinity).padding(14).orbitGlass() }
                                Text("Диагностика").font(.headline)
                                HStack { metric("IP", metrics.ip, "location"); metric("HTTP", metrics.latency, "arrow.left.arrow.right"); metric("Скорость", metrics.speed, "speedometer") }
                                Button { Task { await metrics.measure(whileConnected: { vpn.status == .connected }) } } label: { Text("Проверить соединение").padding(12).orbitGlass() }.disabled(metrics.busy || !connected)
                                HStack { metric("HTTP-разброс", metrics.httpVariation, "waveform"); metric("HTTP-успех", metrics.httpSuccess, "checkmark.circle") }
                                if let date = metrics.measuredAt { Text("Измерено: " + date.formatted(date: .omitted, time: .standard)).font(.caption2) }
                                Text("HTTP-проверки не являются ICMP-пингом или измерением потери пакетов.").font(.caption2).foregroundStyle(.secondary)
                                Text(metrics.message).font(.caption)
                                Text("ORBIT • Xray").foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    HStack(spacing: 2) {
                        nav(0, "house", "Главная")
                        nav(1, "server.rack", "Серверы")
                        nav(2, "gearshape", "Настройки")
                    }.padding(5).orbitGlass()
                }.frame(maxWidth: 600).padding(.horizontal, inset).padding(.vertical, compact ? 3 : 6)
            }
        }.foregroundStyle(.white).buttonStyle(.plain).preferredColorScheme(.dark)
        .environment(\.orbitAppearance, appearance)
        .task { try? await vpn.load(); handleShortcut() }
        .onChange(of: shortcutDestination) { _, _ in handleShortcut() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { handleShortcut() } }
        .onChange(of: vpn.status) { _, value in
            switch value {
            case .connected: history.record("VPN подключён")
            case .connecting: history.record("Подключение")
            case .reasserting: history.record("Восстановление")
            case .disconnected: history.record("VPN отключён")
            default: break
            }
        }
        .sheet(isPresented: $showHistory) { OrbitHistoryView(history: history) }
        .sheet(item: $qrShare) { OrbitQRShareView(server: $0) }
        #if canImport(StealthSurfConnect)
        .sheet(isPresented: $showStealthSurf) {
            NavigationStack {
                StealthSurfConsoleView(onConnection: { snapshot in
                    try await MainActor.run {
                        try store.importStealthSurf(configID: snapshot.configID, link: snapshot.connectionURL)
                    }
                })
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Готово") { showStealthSurf = false } } }
            }
        }
        #endif
        .sheet(item: $mapEditing) { server in
            NavigationStack {
                Form {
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
                }.navigationTitle("Локация сервера")
            }
        }
        .sheet(isPresented: $showIntelligence) { OrbitIntelligenceView(store: store, vpn: vpn, metrics: metrics, adaptive: adaptive) }
        .sheet(isPresented: $showSubscriptions, onDismiss: { subscriptionPrefill = "" }) { OrbitSubscriptionsView(store: store, vpn: vpn, initialURL: subscriptionPrefill) }
        .sheet(isPresented: $showStudio) { OrbitStudioView() }
        .sheet(isPresented: $showEngine) { OrbitEngineView(vpn: vpn) }
        .sheet(isPresented: $showTransport) { OrbitTransportView(store: store, vpn: vpn) }
        .sheet(isPresented: $showAdaptive) { OrbitAdaptiveView(store: store, vpn: vpn, adaptive: adaptive) }
        .sheet(isPresented: $showSecurity) { OrbitSecurityView(store: store, vpn: vpn) }
        .sheet(isPresented: $showNetworkSettings) { OrbitNetworkSettingsView() }
        .sheet(isPresented: $showImport, onDismiss: { if !subscriptionPrefill.isEmpty { showSubscriptions = true } }) {
            NavigationStack {
                Form {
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
                }.scrollContentBackground(.hidden).background(Color.black).navigationTitle("Подписки").toolbar { Button("Готово") { showImport = false } }
            }
        }
    }
    private func handleShortcut() {
        guard let target = OrbitShortcutDestination(rawValue: shortcutDestination) else { return }
        shortcutDestination = ""
        switch target {
        case .dashboard: tab = 0
        case .servers: tab = 1
        case .security: showSecurity = true
        case .intelligence: showIntelligence = true
        case .subscriptions: showSubscriptions = true
        }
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
                Image(systemName: symbol).frame(width: 22).foregroundStyle(appearance.theme.edge)
                Text(title).font(.system(size: 12, weight: .medium))
                Spacer()
                Text(value).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                Image(systemName: "chevron.right").font(.system(size: 9))
            }.frame(height: 36)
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
    func metric(_ name: String, _ value: String, _ icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 20, weight: .light))
            Text(name).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.caption2.monospaced()).lineLimit(2).minimumScaleFactor(0.55)
        }.frame(maxWidth: .infinity).padding(.vertical, 8).orbitGlass()
    }
}
