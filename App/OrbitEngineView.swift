import SwiftUI
import NetworkExtension

struct OrbitEngineView: View {
    @ObservedObject var vpn: VPNController
    @Environment(\.dismiss) private var dismiss
    @State private var choice = OrbitNetworkSettings.load().effectiveBridge
    @State private var confirmation = false
    @State private var message = ""
    var body: some View {
        NavigationStack {
            List {
                Section("Активный движок") {
                    LabeledContent("Ядро сборки", value: "Xray v26.11.9")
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
                }
                Section("Сетевой мост") {
                    Picker("Предпочтение", selection: $choice) {
                        ForEach(OrbitNetworkSettings.Bridge.allCases) { Text($0.title).tag($0) }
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
                }
                Section("Совместимость") {
                    Text("Сетевой мост переносит пакеты между iOS Network Extension и Xray. Он не меняет серверы StealthSurf, протокол или правила маршрутизации.").font(.footnote)
                }
            }.navigationTitle("Сетевой движок")
                .alert("Экспериментальный HEV", isPresented: $confirmation) {
                    Button("Отмена", role: .cancel) {}
                    Button("Сохранить") { save() }
                } message: { Text("При проблемах отключите VPN, выберите Outline и подключитесь снова. Автоматический выбор моста ещё не включён.") }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Готово") { dismiss() } } }
                .onAppear { vpn.refreshTunnelStatus() }
        }.preferredColorScheme(.dark)
    }
    private func save() {
        do {
            var settings = OrbitNetworkSettings.load()
            settings.bridgeChoice = choice
            UserDefaults.standard.set(try settings.encoded(), forKey: OrbitNetworkSettings.storageKey)
            message = "Сохранено. Применится при следующем подключении."
        } catch { message = "Не удалось сохранить выбор." }
    }
}
