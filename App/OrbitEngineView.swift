import SwiftUI
import NetworkExtension

struct OrbitEngineView: View {
    @ObservedObject var vpn: VPNController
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
                    HStack { Image(systemName: "cpu").font(.system(size: 29, weight: .light)); VStack(alignment: .leading, spacing: 5) { Text(vpn.tunnelStatus?.activeEngine ?? engine.title).font(.title.weight(.light)); Text("Xray v26.11.9 · Ferrum 0.10.1").font(.caption).foregroundStyle(.secondary) }; Spacer() }.padding(.vertical, 12)
                    if [.connected, .reasserting].contains(vpn.status), let status = vpn.tunnelStatus {
                        LabeledContent("Версия активного ядра", value: status.version ?? "Не определена")
                        LabeledContent("Активный мост", value: status.bridge)
                        LabeledContent("Состояние", value: status.bridgeConnected ? "Подключён" : "Недоступен")
                        LabeledContent("Обновлено", value: status.sampledAt.formatted(date: .omitted, time: .standard))
                    } else {
                        Text(vpn.checkingStatus ? "Запрашиваем состояние…" : "Нет подтверждённого состояния активного туннеля.").font(.caption)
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
                                    Text(item == .automatic ? "Ferrum, при ошибке запуска — Xray" : item == .ferrum ? "Rust · экспериментально · обычный DNS" : "Проверенная основа · все прежние режимы DNS").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(OrbitTapStyle())
                    }
                    if engine != .xray {
                        Toggle("Проверка сервера Ferrum перед запуском", isOn: $probe)
                        Text("Запрос через прокси к gstatic.com. При DoH/FakeDNS используйте Xray или автоматический режим.").font(.caption)
                    }
                    Button("Сохранить ядро") { save() }
                    Text("sing-box и Mihomo пока не встроены.").font(.caption).foregroundStyle(.secondary)
                }.orbitListRows()
                Section("Сетевой мост") {
                    ForEach(OrbitNetworkSettings.Bridge.allCases) { item in
                        Button { choice = item } label: { HStack { Image(systemName: "network"); VStack(alignment: .leading) { Text(item.title); Text(item == .hev ? "Экспериментальный" : "Стандартный").font(.caption).foregroundStyle(.secondary) }; Spacer(); Image(systemName: choice == item ? "checkmark.circle.fill" : "circle").foregroundStyle(choice == item ? Color(red: 0.81, green: 0.12, blue: 0.16) : Color.white.opacity(0.45)) }.frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(OrbitTapStyle())
                    }
                    Text("Outline остаётся стандартным мостом. HEV встроен экспериментально; проверка на физическом iPhone ещё не выполнена.").font(.caption)
                    Button("Сохранить для следующего подключения") {
                        if choice == .hev { confirmation = true } else { save() }
                    }
                    if !message.isEmpty { Text(message).font(.caption) }
                    VStack(alignment: .leading, spacing: 5) {
                        Text("ORBIT Adaptive — выбор моста")
                        Text("Недоступен до проверки второго моста. Автоподбор серверов — отдельная функция и работает независимо.").font(.caption).foregroundStyle(.secondary)
                    }
                }.orbitListRows()
                Section("Совместимость") {
                    Text("Сетевой мост переносит пакеты между iOS Network Extension и Xray. Он не меняет серверы StealthSurf, протокол или правила маршрутизации.").font(.footnote)
                }.orbitListRows()
            }.orbitList().orbitPage("Сетевой движок")
                .alert("Экспериментальный HEV", isPresented: $confirmation) {
                    Button("Отмена", role: .cancel) {}
                    Button("Сохранить") { save() }
                } message: { Text("При проблемах отключите VPN, выберите Outline и подключитесь снова. Автоматический выбор моста ещё не включён.") }

                .onAppear { vpn.refreshTunnelStatus() }
        }.preferredColorScheme(.dark)
    }
    private func save() {
        do {
            var settings = OrbitNetworkSettings.load()
            settings.bridgeChoice = choice
            settings.engineChoice = engine
            settings.ferrumStartupProbe = probe
            UserDefaults.standard.set(try settings.encoded(), forKey: OrbitNetworkSettings.storageKey)
            message = "Сохранено. Применится при следующем подключении."
        } catch { message = "Не удалось сохранить выбор." }
    }
}
