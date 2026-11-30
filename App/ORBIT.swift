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
    @AppStorage("orbit.studio.intro") private var introEnabled = true
    @State private var introFinished = false
    @State private var introSettling = false
    @State private var introRevealed = false
    private var introPresented: Bool {
        introEnabled && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled && !introFinished && tab == 0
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
    @State private var directConfigID: Int? = nil
    @State private var showVPNError = false
    private var selectedServer: OrbitServer? { store.servers.first { $0.id == store.selected } }
    private var offline: Bool { [.invalid, .disconnected].contains(vpn.status) }
    private var red: Color { Color(red: 0.93, green: 0.23, blue: 0.28) }
    @State private var showSecurity = false
    private var connected: Bool { vpn.status == .connected }
    private var active: Bool { connected || vpn.status == .connecting || vpn.status == .reasserting }
    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 680
            let inset: CGFloat = geo.size.width < 375 ? 12 : 18
            let globeHeight = max(120, min(geo.size.width * 0.85, geo.size.height - 284))
            let introCenter = geo.size.height * 0.39
            let globeHomeCenter = CGFloat(60) + globeHeight / 2
            let introShift = introCenter - globeHomeCenter
            ZStack {
                if tab == 2 { OrbitSettingsBackdrop() } else { OrbitSpaceBackground() }
                if introPresented {
                    OrbitBinaryRain(centerY: introCenter, planetRadius: globeHeight * 0.40)
                        .opacity(introHolding ? 1 : 0).allowsHitTesting(false)
                }
                if tab == 0 {
                    ZStack(alignment: .bottom) {
                        VStack(spacing: 0) {
                            homeHeader.opacity(introHolding ? 0 : 1)
                            OrbitGlobe(connected: connected, motion: appearance.motion && scenePhase == .active && !expandedLocations && !showIntelligence && !showStealthSurf && !showImport && !showSubscriptions && !showEngine && !showNetworkSettings && !showTransport && !showAdaptive && !showSecurity && !showStudio && !showHistory, celestial: appearance.theme == .celestial, glow: appearance.intensity, markers: introHolding ? [] : mapMarkers, selected: globeFocus, interactive: !introPresented && !expandedLocations, onInteract: { globeFocus = nil }, onSelect: { id in store.selected = id; globeFocus = id })
                                .frame(height: globeHeight)
                                .background { Circle().strokeBorder(appearance.theme.edge.opacity(0.34 * appearance.intensity), lineWidth: 12).blur(radius: 24).padding(10) }
                                .scaleEffect(introHolding ? 1.04 : 1)
                                .offset(y: introHolding ? introShift : 0)
                                .opacity(introHolding && !introRevealed ? 0 : 1)
                                .zIndex(introPresented ? 2 : 0)
                            powerButton(size: compact ? 76 : 86)
                                .padding(.top, 12).opacity(introHolding ? 0 : 1)
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: 600, maxHeight: .infinity)
                        .padding(.horizontal, inset).padding(.top, compact ? 3 : 6)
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
                                        ForEach(["Все", "Избранное", "Подписки", "StealthSurf"], id: \.self) { filter in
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
                                                    Text(server.probeSamples?.last.flatMap(\.delay).map { "\($0) мс" } ?? "—").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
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
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 16) {
                                Text("Настройки").font(.system(size: 30, weight: .semibold))
                                HStack(spacing: 13) {
                                    Image(systemName: "gearshape.2").font(.system(size: 23, weight: .light))
                                        .frame(width: 48, height: 48).orbitPanel(24)
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text("ORBIT Singularity").font(.system(size: 16, weight: .medium))
                                        Text("Настройте подключение под себя").font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                }.padding(13).orbitPanel(24)
                                sectionTitle("ПЕРСОНАЛИЗАЦИЯ")
                                VStack(spacing: 0) { quick("ORBIT Studio", "sparkles", appearance.theme.title) { showStudio = true } }.padding(.horizontal, 12).orbitPanel()
                                sectionTitle("СЕТЕВОЙ КОНТРОЛЬ")
                                VStack(spacing: 0) {
                                    quick("ORBIT Adaptive", "waveform.path.ecg", autoSelect ? "Вкл." : "Выкл.") { showAdaptive = true }
                                    Divider().opacity(0.23)
                                    quick("VPN-ядро", "cpu", OrbitNetworkSettings.load().effectiveEngine.title) { showEngine = true }
                                    Divider().opacity(0.23)
                                    quick("Дополнительные параметры", "point.3.connected.trianglepath.dotted", "") { showTransport = true }
                                    Divider().opacity(0.23)
                                    quick("Сеть и маршрутизация", "slider.horizontal.3", "") { showNetworkSettings = true }
                                }.padding(.horizontal, 12).orbitPanel()
                                sectionTitle("БЕЗОПАСНОСТЬ")
                                VStack(spacing: 0) {
                                    quick("Security Center", "shield.lefthalf.filled", "") { showSecurity = true }
                                    Divider().opacity(0.23)
                                    quick("История соединений", "clock.arrow.circlepath", "") { showHistory = true }
                                }.padding(.horizontal, 12).orbitPanel()
                                sectionTitle("ДИАГНОСТИКА")
                                VStack(spacing: 0) {
                                    diagnosticRow("IP", metrics.ip, "location")
                                    Divider().opacity(0.18)
                                    diagnosticRow("HTTP-задержка", metrics.latency, "waveform")
                                    Divider().opacity(0.18)
                                    diagnosticRow("Скорость", metrics.speed, "speedometer")
                                    Divider().opacity(0.18)
                                    diagnosticRow("HTTP-разброс", metrics.httpVariation, "arrow.left.arrow.right")
                                    Divider().opacity(0.18)
                                    diagnosticRow("HTTP-успех", metrics.httpSuccess, "checkmark.circle")
                                    Divider().opacity(0.18)
                                    Button {
                                        Task { await metrics.measure(whileConnected: { vpn.status == .connected }) }
                                    } label: {
                                        HStack { Image(systemName: "arrow.clockwise").frame(width: 22); Text(metrics.busy ? "Проверка…" : "Проверить соединение"); Spacer(); if metrics.busy { ProgressView() } else { Image(systemName: "chevron.right").font(.caption2) } }
                                            .font(.system(size: 12, weight: .medium)).foregroundStyle(appearance.theme.edge)
                                            .frame(minHeight: 44).contentShape(Rectangle())
                                    }.disabled(metrics.busy || !connected)
                                }.padding(.horizontal, 12).orbitPanel(18)
                                if let date = metrics.measuredAt { Text("Измерено: " + date.formatted(date: .omitted, time: .standard)).font(.caption2) }
                                Text("HTTP-проверки не являются ICMP-пингом или измерением потери пакетов.").font(.caption2).foregroundStyle(.secondary)
                                Text(metrics.message).font(.caption)
                                sectionTitle("ИНФОРМАЦИЯ")
                                VStack(spacing: 0) {
                                    HStack { Text("Версия Xray"); Spacer(); Text("Ferrum " + (Bundle.main.object(forInfoDictionaryKey: "OrbitFerrumVersion") as? String ?? "—")).foregroundStyle(.secondary) }.frame(minHeight: 44)
                                    Divider().opacity(0.23)
                                    HStack { Text("Версия приложения"); Spacer(); Text("ORBIT " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")).foregroundStyle(.secondary) }.frame(minHeight: 44)
                                    Divider().opacity(0.23)
                                    Link(destination: URL(string: "https://t.me/sharleeey")!) {
                                        HStack { Text("Telegram"); Spacer(); Text("@sharleeey").foregroundStyle(.secondary); Image(systemName: "chevron.right").font(.caption2) }.frame(minHeight: 44)
                                    }
                                }.font(.system(size: 13)).padding(.horizontal, 12).orbitPanel()
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.environment(\.orbitSettingsGlass, true).tint(.white)
                    }
                    HStack(spacing: 2) {
                        nav(0, "house", "Главная")
                        nav(1, "server.rack", "Серверы")
                        nav(2, "gearshape", "Настройки")
                    }.padding(5).orbitGlass().opacity(introHolding ? 0 : 1).allowsHitTesting(!introPresented)
                }.frame(maxWidth: 600).padding(.horizontal, inset).padding(.vertical, compact ? 3 : 6)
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
        .task { try? await vpn.load(); handleShortcut() }
        .task {
            guard introPresented else { introFinished = true; return }
            withAnimation(.easeInOut(duration: 0.85)) { introRevealed = true }
            try? await Task.sleep(nanoseconds: 3_650_000_000)
            guard !Task.isCancelled else { return }
            finishIntro()
        }
        .onChange(of: shortcutDestination) { _, _ in handleShortcut() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { handleShortcut() } }
        .onChange(of: vpn.status) { _, value in
            switch value {
            case .connected: history.record("VPN подключён"); vpn.refreshTunnelStatus()
            case .connecting: history.record("Подключение")
            case .reasserting: history.record("Восстановление"); vpn.refreshTunnelStatus()
            case .disconnected: history.record("VPN отключён")
            default: break
            }
        }
        .fullScreenCover(isPresented: $showHistory) { OrbitHistoryView(history: history) }
        .fullScreenCover(item: $qrShare) { OrbitQRShareView(server: $0) }
        #if canImport(StealthSurfConnect)
        .fullScreenCover(isPresented: $showStealthSurf) {
            NavigationStack {
                StealthSurfConsoleView(onConnection: { snapshot in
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
        .fullScreenCover(isPresented: $showEngine) { OrbitEngineView(vpn: vpn) }
        .fullScreenCover(isPresented: $showTransport) { OrbitTransportView(store: store, vpn: vpn) }
        .fullScreenCover(isPresented: $showAdaptive) { OrbitAdaptiveView(store: store, vpn: vpn, adaptive: adaptive) }
        .fullScreenCover(isPresented: $showSecurity) { OrbitSecurityView(store: store, vpn: vpn) }
        .fullScreenCover(isPresented: $showNetworkSettings) { OrbitNetworkSettingsView(vpn: vpn) }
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
    private func finishIntro() {
        guard !introFinished, !introSettling else { return }
        withAnimation(.easeInOut(duration: 0.65)) { introSettling = true; introRevealed = true } completion: { introFinished = true }
    }
    private func handleShortcut() {
        guard let target = OrbitShortcutDestination(rawValue: shortcutDestination) else { return }
        introFinished = true
        shortcutDestination = ""
        switch target {
        case .dashboard: tab = 0
        case .servers: tab = 1
        case .security: showSecurity = true
        case .intelligence: showIntelligence = true
        case .subscriptions: showSubscriptions = true
        }
    }
    private var visibleServers: [OrbitServer] {
        let list = store.servers.filter { server in
            let matches = serverSearch.isEmpty || server.name.localizedCaseInsensitiveContains(serverSearch)
            return matches && (serverFilter == "Все" || (serverFilter == "Избранное" && server.favorite == true) || (serverFilter == "Подписки" && server.subscription != nil) || (serverFilter == "StealthSurf" && server.stealthSurfConfigID != nil))
        }
        return list.sorted { a, b in
            if sortByDelay {
                let x = a.probeSamples?.last?.delay ?? Int.max, y = b.probeSamples?.last?.delay ?? Int.max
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
                        .frame(maxWidth: 600).padding(.horizontal, inset)
                } else {
                    VStack(spacing: 0) {
                        header(settingsRoute ?? "Настройки")
                        ScrollView {
                            VStack(spacing: 14) { settingsContent }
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
        .task { try? await vpn.load(); handleShortcut() }
        .task {
            guard introPresented else { introFinished = true; return }
            withAnimation(.easeInOut(duration: 0.85)) { introRevealed = true }
            try? await Task.sleep(nanoseconds: 3_650_000_000)
            guard !Task.isCancelled else { return }
            finishIntro()
        }
        .onChange(of: shortcutDestination) { _, _ in handleShortcut() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { handleShortcut() } }
        .onChange(of: vpn.errorMessage) { _, value in if !value.isEmpty { showVPNError = true } }
        .alert("Подключение", isPresented: $showVPNError) { Button("ОК", role: .cancel) {} } message: { Text(vpn.errorMessage) }
        .onChange(of: vpn.status) { _, value in
            switch value {
            case .connected: history.record("VPN подключён")
            case .connecting: history.record("Подключение")
            case .reasserting: history.record("Восстановление")
            case .disconnected: history.record("VPN отключён")
            default: break
            }
        }
        .fullScreenCover(isPresented: $showHistory) { OrbitHistoryView(history: history) }
        .fullScreenCover(item: $qrShare) { OrbitQRShareView(server: $0) }
        #if canImport(StealthSurfConnect)
        .fullScreenCover(isPresented: $showStealthSurf) {
            NavigationStack {
                StealthSurfConsoleView(initialConfigID: directConfigID, onConnection: { snapshot in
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
        .fullScreenCover(isPresented: $showEngine) { OrbitEngineView(vpn: vpn) }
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
            Button { settingsRoute = nil; tab = 2 } label: {
                Image(systemName: "gearshape").font(.system(size: 22, weight: .regular))
                    .frame(width: 44, height: 44).orbitControl(22)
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
    private func powerButton(size: CGFloat) -> some View {
        Button {
            if haptics { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
            if !active && store.link.isEmpty { toggleLocations(true); return }
            Task {
                if !active && autoSelect, let kind = adaptive.networkKind, let best = store.recommended(mode: .init(rawValue: adaptiveMode) ?? .stability, network: kind) {
                    store.selected = best.id
                }
                let plan = !active && failover && adaptive.networkKind != nil ? store.failoverPlan(mode: .init(rawValue: adaptiveMode) ?? .stability, network: adaptive.networkKind) : nil
                await vpn.toggle(link: store.link, plan: plan, profileID: store.selected)
            }
        } label: {
            ZStack {
                Image(systemName: "power").font(.system(size: 36, weight: .light))
                    .foregroundStyle(connected ? red : Color.white.opacity(0.88))
                if [.connecting, .reasserting, .disconnecting].contains(vpn.status) {
                    ProgressView().tint(red).offset(y: size * 0.35)
                }
            }.frame(width: size, height: size).orbitControl(size / 2)
        }.accessibilityLabel(active ? "Отключить VPN" : "Подключить VPN")
            .accessibilityValue(vpn.label).disabled(adaptive.busy && !active || vpn.status == .disconnecting)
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
                    let delay = s.probeSamples?.last.flatMap(\.delay).map { "\($0) мс · последняя проверка" }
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
                }.orbitPanel(23).transition(.move(edge: .bottom).combined(with: .opacity))
            }
            VStack(spacing: 0) {
                Button { toggleLocations(!expandedLocations) } label: { serverRow(selectedServer, arrow: true) }
                Divider().opacity(0.25).padding(.horizontal, 18)
                Button { openSelectedConfig() } label: {
                    Text("Настройки конфига").font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity).frame(minHeight: 44)
                }
            }.orbitPanel(23)
        }
    }
    private func openSelectedConfig() {
        toggleLocations(false)
        #if canImport(StealthSurfConnect)
        if let id = selectedServer?.stealthSurfConfigID { directConfigID = id; showStealthSurf = true; return }
        #endif
        if selectedServer == nil { showImport = true } else { showTransport = true }
    }
    private func settingsRow(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 15) {
                Image(systemName: symbol).font(.system(size: 21, weight: .regular)).foregroundStyle(red).frame(width: 27)
                Text(title).font(.system(size: 16)).multilineTextAlignment(.leading)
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
        case "Другое":
            VStack(spacing: 0) {
                HStack { Text("Версия приложения"); Spacer(); Text("ORBIT " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")).foregroundStyle(.secondary) }.padding(17)
                Divider().opacity(0.15)
                HStack { Text("Версия Xray"); Spacer(); Text("Ferrum " + (Bundle.main.object(forInfoDictionaryKey: "OrbitFerrumVersion") as? String ?? "—")).foregroundStyle(.secondary) }.padding(17)
                Divider().opacity(0.15)
                Link(destination: URL(string: "https://t.me/sharleeey")!) { HStack { Text("Telegram"); Spacer(); Text("@sharleeey").foregroundStyle(.secondary); Image(systemName: "chevron.right").font(.caption) }.padding(17) }
                settingsRow("История соединений", "clock.arrow.circlepath") { showHistory = true }
            }.orbitPanel(25)
        case "Предложить идею":
            VStack(alignment: .leading, spacing: 15) {
                Text("Отправьте предложение разработчику ORBIT.").foregroundStyle(.secondary)
                Link(destination: URL(string: "https://t.me/sharleeey")!) { Label("@sharleeey", systemImage: "paperplane").frame(maxWidth: .infinity).padding(12).orbitControl(22) }
            }.padding(18).orbitPanel(25)
        case "Диагностика":
            VStack(spacing: 0) {
                diagnosticRow("IP", metrics.ip, "location")
                diagnosticRow("HTTP-задержка", metrics.latency, "waveform")
                diagnosticRow("Скорость", metrics.speed, "speedometer")
                diagnosticRow("HTTP-разброс", metrics.httpVariation, "arrow.left.arrow.right")
                diagnosticRow("HTTP-успех", metrics.httpSuccess, "checkmark.circle")
                Divider().opacity(0.18)
                Button { Task { await metrics.measure(whileConnected: { vpn.status == .connected }) } } label: {
                    HStack { Text(metrics.busy ? "Проверка…" : "Проверить соединение"); Spacer(); if metrics.busy { ProgressView() } else { Image(systemName: "arrow.clockwise") } }.frame(minHeight: 44)
                }.disabled(metrics.busy || !connected)
                if let date = metrics.measuredAt { Text("Измерено: " + date.formatted(date: .omitted, time: .standard)).font(.caption2).foregroundStyle(.secondary) }
                Text("HTTP-проверка не является ICMP-пингом.").font(.caption2).foregroundStyle(.secondary).padding(.vertical, 8)
                if !metrics.message.isEmpty { Text(metrics.message).font(.caption) }
                Button("Состояние туннеля") { vpn.refreshTunnelStatus() }.disabled(!connected)
                if let info = vpn.tunnelStatus, connected {
                    Text("Ядро: " + (info.activeEngine ?? "—") + " · " + info.bridge).font(.caption).foregroundStyle(.secondary).padding(.vertical, 6)
                }
            }.padding(17).orbitPanel(25)
        default:
            VStack(spacing: 0) {
                settingsRow("Подписка", "square.stack") { settingsRoute = "Подписка" }
                settingsRow("Маршрутизация", "arrow.triangle.branch") { openNetwork(.routing) }
                settingsRow("Сеть и системные службы", "globe") { openNetwork(.network) }
                settingsRow("Подключение", "power") { settingsRoute = "Подключение" }
                settingsRow("Авторежим", "wand.and.stars") { openAdaptive(.auto) }
                settingsRow("Автовыбор по сети", "wifi") { openAdaptive(.network) }
            }.orbitPanel(25)
            VStack(spacing: 0) { settingsRow("Движок", "cpu") { showEngine = true } }.orbitPanel(25)
            VStack(spacing: 0) {
                settingsRow("Защита", "lock") { showSecurity = true }
                settingsRow("Оформление", "paintpalette") { showStudio = true }
                settingsRow("Другое", "ellipsis.circle") { settingsRoute = "Другое" }
            }.orbitPanel(25)
            VStack(spacing: 0) {
                settingsRow("ORBIT Intelligence", "sparkles") { showIntelligence = true }
                settingsRow("Предложить идею", "lightbulb") { settingsRoute = "Предложить идею" }
                settingsRow("Диагностика", "waveform.path.ecg") { settingsRoute = "Диагностика" }
            }.orbitPanel(25)
        }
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
            return matches && (serverFilter == "Все" || (serverFilter == "Избранное" && server.favorite == true) || (serverFilter == "Подписки" && server.subscription != nil) || (serverFilter == "StealthSurf" && server.stealthSurfConfigID != nil))
        }
        return list.sorted { a, b in
            if sortByDelay {
                let x = a.probeSamples?.last?.delay ?? Int.max, y = b.probeSamples?.last?.delay ?? Int.max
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
