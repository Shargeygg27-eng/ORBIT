import SwiftUI
import NetworkExtension

struct OrbitEngineView: View {
    @ObservedObject var vpn: VPNController
    var profile: String? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var choice = OrbitNetworkSettings.load().effectiveBridge
    @State private var engine = OrbitNetworkSettings.load().effectiveEngine
    @State private var probe = OrbitNetworkSettings.load().ferrumStartupProbe ?? false
    @State private var confirmation = false
    @State private var message = ""
    var body: some View {
        NavigationStack {
            List {
                Section("Активный движок") {
                    HStack { Image(systemName: "cpu").font(.system(size: 29, weight: .light)); VStack(alignment: .leading, spacing: 5) { Text([.connected, .reasserting].contains(vpn.status) ? (vpn.tunnelStatus?.activeEngine ?? "Не подтверждён") : "Не запущен").font(.title.weight(.light)); Text("Xray · Ferrum · sing-box · Mihomo").font(.caption).foregroundStyle(.secondary) }; Spacer() }.padding(.vertical, 12)
                    if [.connected, .reasserting].contains(vpn.status), let status = vpn.tunnelStatus {
                        LabeledContent("Версия активного ядра", value: status.version ?? "Не определена")
                        LabeledContent("Контроллер", value: status.controllerVersion ?? "Не подтверждён")
                        if let reason = status.lastEngineRecovery {
                            Text(reason + " · автоматическое восстановление").font(.caption).foregroundStyle(.secondary)
                        }
                        LabeledContent("Активный мост", value: status.bridge)
                        if let reason = status.bridgeFallbackReason {
                            LabeledContent("Выбранный мост", value: status.requestedBridge ?? "HEV")
                            Text(reason + " · используется стандартный мост").font(.caption).foregroundStyle(.secondary)
                        }
                        LabeledContent("Память туннеля", value: memoryText(status.memoryFootprintBytes))
                        LabeledContent("Пик измерений за сеанс", value: memoryText(status.memorySampledPeakBytes))
                        if let value = status.startupMilliseconds { LabeledContent("Запуск туннеля", value: "\(value) мс") }
                        if let value = status.engineStartupMilliseconds { LabeledContent("Запуск ядра", value: "\(value) мс") }
                        if let value = status.bridgeStartupMilliseconds { LabeledContent("Запуск моста", value: "\(value) мс") }
                        Text("Физическая память процесса VPN-расширения, включая активное ядро, мост и буферы. Пик — максимум полученных замеров.").font(.caption).foregroundStyle(.secondary)
                        LabeledContent("Состояние", value: status.bridgeConnected ? "Подключён" : "Недоступен")
                        LabeledContent("Обновлено", value: status.sampledAt.formatted(date: .omitted, time: .standard))
                    } else {
                        Text(vpn.checkingStatus ? "Запрашиваем состояние…" : "Нет подтверждённого состояния активного туннеля.").font(.caption)
                        Text(vpn.ipcDetail).font(.caption).foregroundStyle(.secondary)
                        LabeledContent("Память туннеля", value: [.connected, .reasserting].contains(vpn.status) ? "Нет данных" : "Не запущен")
                    }
                    Button("Обновить состояние") { vpn.refreshTunnelStatus() }
                        .disabled(vpn.checkingStatus || ![.connected, .reasserting].contains(vpn.status))
                }.orbitListRows()
                Section("VPN-ядро") {
                    ForEach(OrbitNetworkSettings.Engine.allCases) { item in
                        Button { engine = item } label: {
                            HStack {
                                Image(systemName: engine == item ? "largecircle.fill.circle" : "circle").foregroundStyle(engine == item ? Color(red: 0.81, green: 0.12, blue: 0.16) : Color.white.opacity(0.45))
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(item.title)
                                    Text(engineDetail(item)).font(.caption).foregroundStyle(.secondary)
                                    if let reason = OrbitEngineCompatibility.reason(item, profile: profile, settings: OrbitNetworkSettings.load()) {
                                        Text(reason).font(.caption2).foregroundStyle(.orange)
                                    }
                                }
                                Spacer()
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(OrbitTapStyle())
                    }
                    if engine == .ferrum || engine == .automatic {
                        Toggle("Проверка сервера Ferrum перед запуском", isOn: $probe)
                        Text("Запрос через прокси к gstatic.com. При DoH/FakeDNS используйте Xray или автоматический режим.").font(.caption)
                    }
                    Button("Сохранить ядро") { save() }
                    Text("sing-box / Mihomo: экспериментальные адаптеры для VLESS TCP TLS/REALITY, Trojan, SOCKS и Shadowsocks. Только обычный DNS, глобальный режим без Smart Routing и пользовательских правил. Несовместимые настройки не отключаются автоматически.").font(.caption).foregroundStyle(.secondary)
                }.orbitListRows()
                Section("Сетевой мост") {
                    ForEach(OrbitNetworkSettings.Bridge.allCases) { item in
                        Button { choice = item } label: { HStack { Image(systemName: "network"); VStack(alignment: .leading) { Text(item.title); Text(item == .hev ? "Экспериментальный" : "Стандартный").font(.caption).foregroundStyle(.secondary) }; Spacer(); Image(systemName: choice == item ? "checkmark.circle.fill" : "circle").foregroundStyle(choice == item ? Color(red: 0.81, green: 0.12, blue: 0.16) : Color.white.opacity(0.45)) }.frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(OrbitTapStyle())
                    }
                    Text("HEV экспериментальный. При обнаруженном отказе запуска или моста ORBIT пытается безопасно перейти на Outline. Текущий мост показан выше. Проверка на iPhone ещё необходима.").font(.caption)
                    Button("Сохранить для следующего подключения") {
                        if choice == .hev { confirmation = true } else { save() }
                    }
                    if !message.isEmpty { Text(message).font(.caption) }
                    VStack(alignment: .leading, spacing: 5) {
                        Text("ORBIT Adaptive — выбор моста")
                        Text("Резервный Outline при обнаруженном отказе HEV. Это не проверка доступности удалённого сервера.").font(.caption).foregroundStyle(.secondary)
                    }
                }.orbitListRows()
                Section("Совместимость") {
                    Text("Сетевой мост переносит пакеты между iOS Network Extension и активным ядром. ORBIT Controller проверяет совместимость до запуска, не меняет исходный профиль и не ослабляет правила маршрутизации.").font(.footnote)
                    Text("Статическая совместимость не подтверждает доступность сервера. Для Ferrum требуется обычный DNS.").font(.caption).foregroundStyle(.secondary)
                }.orbitListRows()
            }.orbitList().orbitPage("Сетевой движок")
                .alert("Экспериментальный HEV", isPresented: $confirmation) {
                    Button("Отмена", role: .cancel) {}
                    Button("Сохранить") { save() }
                } message: { Text("При обнаруженном отказе HEV ORBIT попробует Outline без изменения сетевой политики. Если трафик не проходит, отключите VPN и вручную выберите Outline.") }

                .task(id: vpn.status) {
                    while !Task.isCancelled && [.connected, .reasserting].contains(vpn.status) {
                        vpn.refreshTunnelStatus()
                        do { try await Task.sleep(nanoseconds: 3_000_000_000) } catch { break }
                    }
                }
        }.preferredColorScheme(.dark)
    }
    private func memoryText(_ bytes: UInt64?) -> String {
        guard let bytes else { return "Нет данных" }
        return String(format: "%.1f МБ", Double(bytes) / 1_000_000)
    }
    private func engineDetail(_ item: OrbitNetworkSettings.Engine) -> String {
        switch item {
        case .automatic: return "Совместимые движки; при ошибке запуска — Xray"
        case .ferrum: return "Rust · обычный DNS"
        case .singBox: return "1.14.6 · экспериментально"
        case .mihomo: return "1.19.34 · экспериментально"
        case .xray: return "Проверенная основа · все режимы DNS"
        }
    }
    private func save() {
        do {
            var settings = try OrbitNetworkSettings.loadValidated()
            settings.bridgeChoice = choice
            settings.engineChoice = engine
            settings.ferrumStartupProbe = probe
            if let reason = OrbitEngineCompatibility.reason(engine, profile: profile, settings: settings) { message = reason; return }
            UserDefaults.standard.set(try settings.encoded(), forKey: OrbitNetworkSettings.storageKey)
            message = "Сохранено. Применится при следующем подключении."
        } catch { message = "Несовместимые сетевые настройки. Для sing-box / Mihomo нужен обычный DNS и глобальный режим без пользовательских правил." }
    }
}
