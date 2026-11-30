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
    @State private var pendingDNS = false
    @State private var showSubscriptions = false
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
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if messages.isEmpty {
                            OrbitAssistantOrb().frame(maxWidth: .infinity)
                            VStack(spacing: 6) { Text("Под контролем.").font(.system(size: 27, weight: .light)); Text("Локальный помощник · без облака").font(.caption).foregroundStyle(.secondary) }.frame(maxWidth: .infinity).padding(.bottom, 8)
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                                OrbitActionTile(title: "Подбор сервера", subtitle: "Найти оптимальный", symbol: "server.rack") { send("Подбери сервер") }
                                OrbitActionTile(title: "Безопасность", subtitle: "Проверить защиту", symbol: "shield") { send("Проверь безопасность") }
                                OrbitActionTile(title: "Диагностика", subtitle: "Скорость и задержка", symbol: "waveform.path.ecg") { send("Почему VPN медленный?") }
                                OrbitActionTile(title: "Настройка DNS", subtitle: "Режим разрешения имён", symbol: "globe") { send("Настрой DNS") }
                            }
                            Button { send("Обновить подписки") } label: { Label("Обновить подписки", systemImage: "arrow.clockwise").frame(maxWidth: .infinity, alignment: .leading).padding(14).orbitPanel() }.buttonStyle(OrbitTapStyle())
                        }
                        ForEach(messages) { m in
                            Text(m.text).font(.subheadline).padding(12)
                                .frame(maxWidth: .infinity, alignment: m.user ? .trailing : .leading)
                                .orbitPanel(16)
                                .accessibilityLabel((m.user ? "Вы: " : "ORBIT: ") + m.text)
                        }
                        actions
                        if !messages.isEmpty { Button("Новый диалог") { messages = []; lastIntent = nil; prompt = "" }.font(.caption).foregroundStyle(.secondary).padding(.vertical, 8) }
                    }.padding(16)
                }
                HStack {
                    TextField("Спросить ORBIT", text: $prompt).textFieldStyle(.plain).padding(.leading, 14)
                    Button { send(prompt); prompt = "" } label: { Image(systemName: "arrow.up").font(.system(size: 17, weight: .medium)).frame(width: 38, height: 38).orbitPanel(19) }
                        .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }.padding(5).orbitPanel(28).padding(.horizontal, 16).padding(.bottom, 12)
            }
            .background { OrbitSpaceBackground() }
            .orbitPage("Intelligence")
            .alert("Включить DNS over HTTPS?", isPresented: $pendingDNS) {
                Button("Отмена", role: .cancel) {}
                Button("Применить") { setDNS() }
            } message: { Text("Cloudflare DoH через прокси, A/AAAA. Настройка вступит в силу после переподключения. Остальные параметры сохранятся.") }
            .fullScreenCover(isPresented: $showSubscriptions) { OrbitSubscriptionsView(store: store, vpn: vpn) }
        }.preferredColorScheme(.dark)
    }
    @ViewBuilder private var actions: some View {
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
            if let info = vpn.tunnelStatus, vpn.status == .connected || vpn.status == .reasserting {
                Text("Ядро: \(info.engineRunning ? "работает" : "не работает"); мост: \(info.bridgeConnected ? "активен" : "недоступен"); DNS: \(info.dnsMode). Обновлено \(info.sampledAt.formatted(date: .omitted, time: .shortened)).").font(.caption)
            }
        case .speed:
            Button("Измерить соединение") { Task { await metrics.measure(whileConnected: { vpn.status == .connected }) } }.disabled(vpn.status != .connected || metrics.busy)
            if metrics.busy { ProgressView() }
            if let date = metrics.measuredAt { Text("HTTP: \(metrics.latency) • Загрузка: \(metrics.speed) • \(date.formatted(date: .omitted, time: .shortened))").font(.caption) }
        case .dns: Button("Предложение: Cloudflare DoH") { pendingDNS = true }
        case .subscriptions: Button("Открыть менеджер подписок") { showSubscriptions = true }
        default: EmptyView()
        }
    }
    private func append(_ text: String) { messages.append(.init(user: false, text: text)); messages = Array(messages.suffix(40)) }
    private func send(_ input: String) {
        let text = String(input.trimmingCharacters(in: .whitespacesAndNewlines).prefix(400))
        guard !text.isEmpty else { return }
        // Never put raw secrets or untrusted arbitrary text in stored chat history.
        let intent = OrbitAssistantIntent.classify(text, previous: lastIntent)
        let safeLabel: String
        switch intent {
        case .recommend: safeLabel = "Подбор сервера"
        case .security: safeLabel = "Проверка безопасности"
        case .speed: safeLabel = "Диагностика скорости"
        case .dns: safeLabel = "Настройки DNS"
        case .subscriptions: safeLabel = "Управление подписками"
        case .status: safeLabel = "Статус VPN"
        case .unknown: safeLabel = "Нераспознанный запрос"
        }
        messages.append(.init(user: true, text: safeLabel)); lastIntent = intent
        let settings = try? OrbitNetworkSettings.loadValidated()
        switch intent {
        case .recommend:
            if let n = adaptive.networkKind, store.recommended(mode: .stability, network: n) != nil { append("Есть свежая успешная HTTPS-проверка для текущего типа сети. Можно выбрать рекомендацию. Это не гарантия скорости.") }
            else { append("Нет свежих успешных измерений. Отключите VPN и запустите проверку серверов.") }
        case .security:
            guard let settings else { append("Сетевые настройки не читаются. Проверьте Security Center."); return }
            append("Сохранённая политика: строгая защита \(settings.effectiveStrictProtection ? "включена" : "выключена"), DIRECT \(settings.rules.contains(where: { $0.enabled && $0.target == .direct }) ? "разрешён правилами" : "не настроен"), логи ядра \(settings.effectiveQuietLogs ? "отключены" : "предупреждения"). Для активного состояния запросите туннель. Отсутствие утечек не подтверждено.")
        case .speed:
            append(vpn.status == .connected ? "Измерим HTTP-задержку и скорость загрузки. Причина замедления без измерений неизвестна." : "VPN не подключён. Для диагностики скорости подключитесь, для проверки серверов используйте Adaptive.")
        case .dns:
            append("Текущий сохранённый режим: \(settings?.effectiveDNSMode.title ?? "не определён"). DoH шифрует запросы A/AAAA через прокси; не гарантирует отсутствие DNS-утечек. Можно применить Cloudflare DoH после подтверждения.")
        case .subscriptions: append("Сохранено подписок: \(store.subscriptions.count). Обновление показывает добавленные и удаляемые профили до применения.")
        case .status: append("Статус iOS: \(vpn.label). Для актуальных данных ядра запросите состояние расширения.")
        case .unknown: append("Я локальный помощник с ограниченными сетевыми командами. Могу подобрать сервер, проверить статус и безопасность, измерить скорость, предложить DNS или открыть подписки. Не отправляйте ключи и пароли.")
        }
    }
    private func setDNS() {
        do {
            var settings = try OrbitNetworkSettings.loadValidated()
            settings.dnsMode = .doh; settings.dns = .cloudflare
            UserDefaults.standard.set(try settings.encoded(), forKey: OrbitNetworkSettings.storageKey)
            append("DoH сохранён. Применится после переподключения.")
        } catch { append("Настройки не изменены: проверка не прошла.") }
    }
}
