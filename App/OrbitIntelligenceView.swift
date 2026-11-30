import SwiftUI
import NetworkExtension

struct OrbitIntelligenceView: View {
    @ObservedObject var store: ServerStore
    @ObservedObject var vpn: VPNController
    @ObservedObject var metrics: NetworkMetrics
    @ObservedObject var adaptive: OrbitAdaptive
    @State private var prompt = ""
    @State private var messages: [Message] = []
    @State private var lastIntent: OrbitAssistantIntent?
    @State private var lastTopic: OrbitAssistantTopic?
    @State private var topicEnglish = false
    @State private var showStudio = false
    @State private var showHealth = false
    @State private var showNetwork = false
    @Environment(\.orbitAppearance) private var appearance
    @State private var pendingDNS = false
    @State private var showSubscriptions = false
    @State private var showEngine = false
    @State private var showRouting = false
    @Environment(\.dismiss) private var dismiss
    private struct Message: Identifiable {
        let id = UUID()
        let user: Bool
        let text: String
    }
    private var offline: Bool { [.invalid, .disconnected].contains(vpn.status) }
    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if messages.isEmpty {
                            OrbitAssistantOrb().frame(maxWidth: .infinity)
                            VStack(spacing: 6) { Text("ORBIT Intelligence 3.0").font(.system(size: 27, weight: .semibold)); Text("Локальный помощник · данные остаются на устройстве").font(.caption).foregroundStyle(.secondary) }.frame(maxWidth: .infinity).padding(.bottom, 8)
                            OrbitActionTile(title: "Живой анализ VPN", subtitle: "Состояние, причины отказа и рекомендации", symbol: "waveform.path.ecg") { showHealth = true }
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                                OrbitActionTile(title: "Подбор сервера", subtitle: "Найти оптимальный", symbol: "server.rack") { send("Подбери сервер") }
                                OrbitActionTile(title: "Безопасность", subtitle: "Проверить защиту", symbol: "shield") { send("Проверь безопасность") }
                                OrbitActionTile(title: "Скорость", subtitle: "Проверка соединения", symbol: "waveform.path.ecg") { send("Почему VPN медленный?") }
                                OrbitActionTile(title: "Настройка DNS", subtitle: "Режим разрешения имён", symbol: "globe") { send("Настрой DNS") }
                            }
                            HStack(spacing: 9) {
                                OrbitActionTile(title: "Движок", subtitle: "Совместимость", symbol: "cpu") { send("Какое ядро?") }
                                OrbitActionTile(title: "Маршрутизация", subtitle: "Проверить политику", symbol: "arrow.triangle.branch") { send("Маршрутизация") }
                            }
                            HStack(spacing: 9) {
                                OrbitActionTile(title: "Память", subtitle: "Реальный расход", symbol: "memorychip") { send("Память туннеля") }
                                OrbitActionTile(title: "Привет!", subtitle: "Поговорить", symbol: "bubble.left") { send("Привет") }
                            }
                            Button { send("Обновить подписки") } label: { Label("Обновить подписки", systemImage: "arrow.clockwise").frame(maxWidth: .infinity, alignment: .leading).padding(14).orbitPanel() }.buttonStyle(OrbitTapStyle())
                        }
                        ForEach(messages) { m in
                            HStack(alignment: .top, spacing: 8) {
                                if m.user { Spacer(minLength: 32) }
                                else { Image(systemName: "sparkles").foregroundStyle(appearance.accent.color).frame(width: 28, height: 28).orbitControl(14) }
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(m.user ? "Вы" : "ORBIT").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                                    Text(m.text).font(.subheadline).textSelection(.enabled)
                                }.padding(13).orbitPanel(18)
                                if !m.user { Spacer(minLength: 20) }
                            }.accessibilityLabel((m.user ? "Вы: " : "ORBIT: ") + m.text)
                        }
                        actions
                        Color.clear.frame(height: 1).id("conversation-end")
                        if !messages.isEmpty { Button("Новый диалог") { messages = []; lastIntent = nil; lastTopic = nil; prompt = "" }.font(.caption).foregroundStyle(.secondary).padding(.vertical, 8) }
                    }.padding(16)
                }.onChange(of: messages.count) { _, _ in withAnimation(.easeOut(duration: 0.2)) { reader.scrollTo("conversation-end", anchor: .bottom) } }
                }
                HStack {
                    TextField("Спросить ORBIT", text: $prompt, axis: .vertical).lineLimit(1...4).textFieldStyle(.plain).padding(.leading, 14)
                    Button { send(prompt); prompt = "" } label: { Image(systemName: "arrow.up").font(.system(size: 17, weight: .medium)).frame(width: 38, height: 38).foregroundStyle(appearance.accent.color).orbitControl(19) }
                        .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }.padding(5).orbitPanel(28).padding(.horizontal, 16).padding(.bottom, 12)
            }
            .background { OrbitSpaceBackground() }
            .orbitPage("ORBIT Intelligence 3.0")
            .fullScreenCover(isPresented: $showHealth) { OrbitIntelligenceHealthView(store: store, vpn: vpn, metrics: metrics, adaptive: adaptive) }
            .alert("Включить DNS over HTTPS?", isPresented: $pendingDNS) {
                Button("Отмена", role: .cancel) {}
                Button("Применить") { setDNS() }
            } message: { Text("Cloudflare DoH через прокси, A/AAAA. Настройка вступит в силу после переподключения. Остальные параметры сохранятся.") }
            .fullScreenCover(isPresented: $showEngine) { OrbitEngineView(vpn: vpn, profile: store.servers.first(where: { $0.id == store.selected })?.link) }
            .fullScreenCover(isPresented: $showRouting) { OrbitNetworkSettingsView(vpn: vpn, scope: .routing) }
            .fullScreenCover(isPresented: $showSubscriptions) { OrbitSubscriptionsView(store: store, vpn: vpn) }
            .fullScreenCover(isPresented: $showStudio) { OrbitStudioView() }
            .fullScreenCover(isPresented: $showNetwork) { OrbitNetworkSettingsView(vpn: vpn, scope: .all) }
        }.preferredColorScheme(.dark)
    }
    @ViewBuilder private var actions: some View {
        if let topic = lastTopic {
            switch topic {
            case .memory, .bridge, .recovery, .controller:
                Button(topicEnglish ? "Refresh tunnel status" : "Обновить состояние туннеля") { vpn.refreshTunnelStatus() }.disabled(![.connected, .reasserting].contains(vpn.status) || vpn.checkingStatus)
                Button(topicEnglish ? "Open engines" : "Открыть движок") { showEngine = true }
                if let info = currentStatus, topic == .memory, let bytes = info.memoryFootprintBytes {
                    Text(memoryLabel(bytes)).font(.caption).monospacedDigit()
                }
            case .studio: Button(topicEnglish ? "Open Studio" : "Открыть Studio") { showStudio = true }
            case .mtu, .encryptedDNS: Button(topicEnglish ? "Open network settings" : "Открыть настройки сети") { showNetwork = true }
            case .network, .address, .tcp: EmptyView()
            }
        } else {
        switch lastIntent {
        case .recommend:
            if let network = adaptive.networkKind, let best = store.recommended(mode: .stability, network: network) {
                Button("Выбрать рекомендованный сервер") {
                    guard offline, !adaptive.busy,
                          let currentNetwork = adaptive.networkKind,
                          let current = store.recommended(mode: .stability, network: currentNetwork), current.id == best.id else { append("Данные изменились. Повторите подбор."); return }
                    store.selected = current.id; append("Сервер выбран. VPN не запущен.")
                }.disabled(!offline || adaptive.busy)
            }
            Button("Проверить серверы") { adaptive.scan(store: store, vpn: vpn) }.disabled(!offline || adaptive.busy || store.servers.isEmpty || !store.vaultAvailable)
            if adaptive.busy { ProgressView(value: Double(adaptive.completed), total: Double(max(1, adaptive.total))) }
            if !adaptive.message.isEmpty { Text(adaptive.message).font(.caption) }
        case .security, .status:
            Button("Запросить состояние туннеля") { vpn.refreshTunnelStatus() }.disabled(vpn.status != .connected && vpn.status != .reasserting)
            if let info = currentStatus {
                Text("Ядро: \(info.engineRunning ? "работает" : "не работает"); мост: \(info.bridgeConnected ? "активен" : "недоступен"); DNS: \(info.dnsMode). Обновлено \(info.sampledAt.formatted(date: .omitted, time: .shortened)).").font(.caption)
            }
        case .speed:
            Button("Измерить соединение") { Task { await metrics.measure(whileConnected: { vpn.status == .connected }) } }.disabled(vpn.status != .connected || metrics.busy)
            if metrics.busy { ProgressView() }
            if let date = metrics.measuredAt { Text("HTTP: \(metrics.latency) • Загрузка: \(metrics.speed) • \(date.formatted(date: .omitted, time: .shortened))").font(.caption) }
        case .dns: Button("Предложение: Cloudflare DoH") { pendingDNS = true }
        case .subscriptions: Button("Открыть менеджер подписок") { showSubscriptions = true }
        case .engine: Button("Открыть выбор ядра") { showEngine = true }
        case .routing: Button("Открыть маршрутизацию") { showRouting = true }
        default: EmptyView()
        }
        }
    }
    private var currentStatus: OrbitTunnelStatus? {
        guard [.connected, .reasserting].contains(vpn.status), let info = vpn.tunnelStatus,
              (0...15).contains(Date().timeIntervalSince(info.sampledAt)) else { return nil }
        return info
    }
    private func memoryLabel(_ bytes: UInt64) -> String { String(format: "%.1f MB", Double(bytes) / 1_000_000) }
    private func append(_ text: String) { messages.append(.init(user: false, text: text)); messages = Array(messages.suffix(40)) }
    private func send(_ input: String) {
        let text = String(input.trimmingCharacters(in: .whitespacesAndNewlines).prefix(400))
        guard !text.isEmpty else { return }
        let followup = text.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.whitespacesAndNewlines))
        if ["диагностика", "живой анализ", "анализ vpn", "почему не работает интернет", "diagnostics", "analyze vpn"].contains(followup) {
            lastIntent = nil; lastTopic = nil
            messages.append(.init(user: true, text: "Живой анализ VPN"))
            append("Открываю локальную диагностику. Настройки не изменяются.")
            showHealth = true
            return
        }
        if let match = OrbitAssistantTopic.match(text) {
            lastIntent = nil; lastTopic = match.topic; topicEnglish = match.english
            messages.append(.init(user: true, text: match.label))
            answer(match.topic, english: match.english)
            return
        }
        if let topic = lastTopic, ["а сейчас", "а сейчас?", "подробнее", "что делать", "почему", "как", "and now", "why", "how", "more"].contains(followup) {
            messages.append(.init(user: true, text: topicEnglish ? "Follow-up" : "Уточнение"))
            answer(topic, english: topicEnglish)
            return
        }
        if !(lastIntent != nil && ["что делать", "давай"].contains(followup)), let smallTalk = OrbitSmallTalk.reply(text) {
            messages.append(.init(user: true, text: smallTalk.label))
            append(smallTalk.text)
            // Conversational messages never trigger or leave stale network actions.
            if ["Приветствие", "Greeting", "Прощание", "Goodbye"].contains(smallTalk.label) { lastIntent = nil; lastTopic = nil }
            return
        }
        // Never put raw secrets or untrusted arbitrary text in stored chat history.
        lastTopic = nil
        let intent = OrbitAssistantIntent.classify(text, previous: lastIntent)
        let safeLabel: String
        switch intent {
        case .recommend: safeLabel = "Подбор сервера"
        case .security: safeLabel = "Проверка безопасности"
        case .speed: safeLabel = "Диагностика скорости"
        case .dns: safeLabel = "Настройки DNS"
        case .subscriptions: safeLabel = "Управление подписками"
        case .status: safeLabel = "Статус VPN"
        case .engine: safeLabel = "Совместимость движков"
        case .routing: safeLabel = "Маршрутизация"
        case .unknown: safeLabel = "Нераспознанный запрос"
        }
        messages.append(.init(user: true, text: safeLabel)); lastIntent = intent
        let settings = try? OrbitNetworkSettings.loadValidated()
        switch intent {
        case .recommend:
            if let n = adaptive.networkKind, store.recommended(mode: .stability, network: n) != nil { append("Есть свежая успешная TCP-проверка для текущего типа сети. Можно выбрать рекомендацию. Это не гарантия скорости или работоспособности прокси.") }
            else { append("Нет свежих успешных измерений. Отключите VPN и запустите проверку серверов.") }
        case .security:
            guard let settings else { append("Сетевые настройки не читаются. Проверьте ORBIT SHIELD."); return }
            append("Сохранённая политика: строгая защита \(settings.effectiveStrictProtection ? "включена" : "выключена"), DIRECT \(settings.rules.contains(where: { $0.enabled && $0.target == .direct }) ? "разрешён правилами" : "не настроен"), логи ядра \(settings.effectiveQuietLogs ? "отключены" : "предупреждения"). Для активного состояния запросите туннель. Отсутствие утечек не подтверждено.")
        case .speed:
            append(vpn.status == .connected ? "Измерим HTTP-задержку и скорость загрузки. Причина замедления без измерений неизвестна." : "VPN не подключён. Для диагностики скорости подключитесь, для проверки серверов используйте Adaptive.")
        case .dns:
            append("Текущий сохранённый режим: \(settings?.effectiveDNSMode.title ?? "не определён"). DoH шифрует запросы A/AAAA через прокси; не гарантирует отсутствие DNS-утечек. Можно применить Cloudflare DoH после подтверждения.")
        case .subscriptions: append("Сохранено подписок: \(store.subscriptions.count). Обновление показывает добавленные и удаляемые профили до применения.")
        case .status: append("Статус iOS: \(vpn.label). Для актуальных данных ядра запросите состояние расширения.")
        case .engine:
            let choice = settings?.effectiveEngine.title ?? "не определено"
            append("Выбранное ядро: " + choice + ". Активное ядро: " + (currentStatus?.activeEngine ?? "не подтверждено") + ". Xray поддерживает все имеющиеся режимы DNS; Ferrum — обычный DNS. sing-box и Mihomo пока требуют глобальный режим без собственных правил. Несовместимые настройки не отключаются автоматически.")
        case .routing:
            append(settings?.effectiveStrictProtection == true ? "Включена строгая защита; DIRECT запрещён." : settings?.effectiveSmartRouting == true ? "Умная маршрутизация включена: российские ресурсы по правилам DIRECT, остальные через VPN." : "Умная маршрутизация выключена. Проверьте собственные правила и DNS перед подключением.")
        case .unknown: append("Я пока не понял этот вопрос. Можно просто поздороваться или спросить про серверы, DNS, безопасность, ядра, подписки или скорость. Не отправляй ключи и пароли.")
        }
    }
    private func answer(_ topic: OrbitAssistantTopic, english: Bool) {
        let info = currentStatus
        let settings = try? OrbitNetworkSettings.loadValidated()
        let response: String
        switch topic {
        case .memory:
            if let bytes = info?.memoryFootprintBytes {
                let peak = (info?.memorySampledPeakBytes).map { memoryLabel($0) } ?? "—"
                response = english ? "Tunnel process: " + memoryLabel(bytes) + ". Sampled peak: " + peak + ". Includes the engine and bridge." : "Сейчас туннель занимает " + memoryLabel(bytes) + ". Пик замеров: " + peak + ". Это память всего VPN-расширения, включая ядро и мост."
            } else { response = english ? "No recent tunnel memory reading. Connect and refresh status." : "Свежего замера памяти нет. Подключись и запроси состояние туннеля." }
        case .bridge:
            let active = info?.bridge ?? "—"
            response = english ? "Active bridge: " + active + ". HEV is experimental; ORBIT can fall back to Outline after a detected failure." : "Активный мост: " + active + ". HEV экспериментальный. При обнаруженном отказе ORBIT может перейти на Outline. Если пакеты не проходят, попробуй Outline вручную."
        case .mtu:
            let value = info?.mtu ?? settings?.mtu
            response = english ? "MTU controls packet size. Current or saved base MTU: " + (value.map { String($0) } ?? "—") + ". Per-network settings take effect on the next session." : "MTU задаёт размер пакетов. Активный или базовый сохранённый MTU: " + (value.map { String($0) } ?? "—") + ". Отдельные настройки Wi-Fi и мобильной сети применяются при следующем подключении."
        case .recovery:
            if let info {
                response = english ? "Recovery attempts: \(info.recoveryCount). Local engine and bridge checks do not prove internet access." : "Попыток восстановления: \(info.recoveryCount). " + (info.recovering ? "Восстановление идёт." : "Сейчас восстановление не выполняется.") + " Проверка ядра и моста не подтверждает доступность интернета."
            } else { response = english ? "No current tunnel status. Check engine compatibility and try Outline. The cause is not confirmed." : "Нет свежего состояния туннеля. Проверь совместимость ядра и попробуй стандартный Outline. Причина отказа пока не подтверждена." }
        case .network:
            response = english ? "Network Memory stores bounded local tunnel observations per network type, not proof of internet access." : "Network Memory запоминает локальные наблюдения ядра, моста и MTU по типу сети. Свежий TCP-пинг остаётся необходимым для рекомендации."
        case .studio:
            response = english ? "Studio changes appearance only. Earth always remains the VPN button; preview does not toggle VPN." : "В Studio можно менять тему, размер, вращение Земли, свечение и контуры. Земля остаётся кнопкой VPN. Предпросмотр не переключает настоящий туннель."
        case .address:
            response = english ? "The dashboard shows the externally observed IP address. Routing rules may affect the result; it is not proof of no leaks." : "Под Землёй показывается внешний IP, который наблюдает сервис проверки. Маршрутизация может влиять на результат; это не доказательство отсутствия утечек."
        case .tcp:
            response = english ? "TCP latency is the time to connect to the server's TCP endpoint. It does not measure proxy authentication or internet speed." : "TCP-пинг измеряет время установки TCP-соединения с адресом и портом сервера. Это не скорость интернета и не проверка авторизации прокси."
        case .controller:
            response = english ? "The Rust controller orders compatible engine candidates. Manual selection stays strict." : "Rust-контроллер выбирает порядок совместимых ядер. При ручном выборе не подменяет ядро автоматически. Активное ядро: " + (info?.activeEngine ?? "не подтверждено") + "."
        case .encryptedDNS:
            response = english ? "DoH uses HTTPS. Optional fallback also uses HTTPS through the proxy. DoT and DoQ are not implemented." : "DoH шифрует DNS-запросы через HTTPS. Резервный DoH тоже идёт через прокси, без автоматического отката на обычный DNS. DoT и DoQ пока не реализованы."
        }
        append(response)
    }
    private func setDNS() {
        do {
            var settings = try OrbitNetworkSettings.loadValidated()
            settings.dnsMode = .doh; settings.dns = .cloudflare
            if settings.dohFallback == .cloudflare { settings.dohFallback = nil }
            UserDefaults.standard.set(try settings.encoded(), forKey: OrbitNetworkSettings.storageKey)
            append("DoH сохранён. Применится после переподключения.")
        } catch { append("Настройки не изменены: проверка не прошла.") }
    }
}
