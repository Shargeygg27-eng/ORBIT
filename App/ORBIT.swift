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
    @State private var showSecurity = false
    private var connected: Bool { vpn.status == .connected }
    private var active: Bool { connected || vpn.status == .connecting || vpn.status == .reasserting }
    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 680
            let inset: CGFloat = geo.size.width < 375 ? 12 : 18
            let globeHeight = max(110, min(geo.size.width * 0.85, geo.size.height - (compact ? 340 : 350)))
            let introCenter = geo.size.height * 0.39
            let globeHomeCenter = (compact ? CGFloat(3 + 7) : CGFloat(6 + 12)) + 21 + globeHeight / 2
            let introShift = introCenter - globeHomeCenter
            ZStack {
                if tab == 2 { OrbitSettingsBackdrop() } else { OrbitSpaceBackground() }
                if introPresented {
                    OrbitBinaryRain(centerY: introCenter, planetRadius: globeHeight * 0.40)
                        .opacity(introHolding ? 1 : 0).allowsHitTesting(false)
                }
                VStack(spacing: compact ? 7 : 12) {
                    Text("ORBIT").font(.system(size: 17, weight: .light)).tracking(8).frame(maxWidth: .infinity).opacity(introHolding ? 0 : 1)
                    if tab == 0 {
                        VStack(spacing: compact ? 7 : 10) {
                                OrbitGlobe(connected: connected, motion: appearance.motion && scenePhase == .active, celestial: appearance.theme == .celestial, glow: appearance.intensity, markers: introHolding ? [] : mapMarkers, selected: globeFocus, interactive: !introPresented, onInteract: { globeFocus = nil }, onSelect: { id in store.selected = id; globeFocus = id }).frame(height: globeHeight)
                                    .background {
                                        Circle().strokeBorder(appearance.theme.edge.opacity(0.34 * appearance.intensity), lineWidth: 12)
                                            .blur(radius: 24).padding(10)
                                    }
                                    .scaleEffect(introHolding ? 1.04 : 1)
                                    .offset(y: introHolding ? introShift : 0)
                                    .opacity(introHolding && !introRevealed ? 0 : 1)
                                    .zIndex(introPresented ? 2 : 0)
                                Group {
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
                                Spacer(minLength: 16)
                                VStack(spacing: 0) {
                                    quick("Маршрутизация", "arrow.triangle.branch", "Правила") { showNetworkSettings = true }
                                    Divider().opacity(0.3)
                                    quick("DNS", "globe", OrbitNetworkSettings.load().dns.title) { showNetworkSettings = true }
                                    Divider().opacity(0.3)
                                    quick("Автоподбор", "waveform.path.ecg", autoSelect ? "Включён" : "Выключен") { showAdaptive = true }
                                    Divider().opacity(0.3)
                                    quick("Intelligence", "sparkles", "Открыть") { showIntelligence = true }
                                }.padding(.horizontal, 12).orbitPanel(18)
                                if globeFocus != nil { Button("Продолжить вращение") { globeFocus = nil }.font(.caption2).foregroundStyle(.secondary) }
                                if !vpn.errorMessage.isEmpty { Text(vpn.errorMessage == "Import a VLESS or VMess link first" ? "Добавьте подписку в разделе «Серверы»" : vpn.errorMessage).font(.caption2).lineLimit(1).foregroundStyle(.secondary) }
                                }.opacity(introHolding ? 0 : 1).allowsHitTesting(!introPresented)
                            }.frame(maxHeight: .infinity, alignment: .top)
                    } else if tab == 1 {
                        ScrollView {
                            VStack(spacing: 12) {
                                Text("Серверы").font(.system(size: 27, weight: .light)).frame(maxWidth: .infinity, alignment: .leading)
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
                                    OrbitActionTile(title: "ORBIT Adaptive", subtitle: "Подбор сервера", symbol: "waveform.path.ecg") { showAdaptive = true }
                                    OrbitActionTile(title: "Добавить", subtitle: "Профиль или QR", symbol: "plus.circle") { showImport = true }
                                    #if canImport(StealthSurfConnect)
                                    OrbitActionTile(title: "StealthSurf", subtitle: "Личный кабинет", symbol: "network") { showStealthSurf = true }
                                    #endif
                                }
                                HStack { Text("Список серверов").font(.caption.weight(.medium)); Spacer(); Button { sortByDelay.toggle() } label: { Label(sortByDelay ? "Задержка" : "Избранное", systemImage: "arrow.up.arrow.down").font(.caption2).padding(8).orbitPanel(12) } }
                                if visibleServers.isEmpty { Text("Нет серверов в этой категории").font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(20).orbitPanel() }
                                VStack(spacing: 0) {
                                    ForEach(visibleServers) { server in
                                        HStack(spacing: 0) {
                                            Button { try? store.updateProfile(server.id, favorite: server.favorite != true) } label: { Image(systemName: server.favorite == true ? "star.fill" : "star").foregroundStyle(appearance.theme.edge).frame(width: 44, height: 48).contentShape(Rectangle()) }.accessibilityLabel("Избранное")
                                            Button { store.selected = server.id; globeFocus = server.mapLocation == nil ? nil : server.id; tab = 0 } label: {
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
