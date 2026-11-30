import SwiftUI
import NetworkExtension

struct OrbitEngineView: View {
    @ObservedObject var vpn: VPNController
    @Environment(\.dismiss) private var dismiss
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
                    HStack {
                        VStack(alignment: .leading) {
                            Text("Outline")
                            Text("Встроенный мост текущей сборки").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "checkmark.circle.fill")
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text("HEV Socks5 Tunnel")
                        Text("Недоступен: требуется проверка пакетного интерфейса и стабильности на iOS.").font(.caption).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text("ORBIT Adaptive — выбор моста")
                        Text("Недоступен до проверки второго моста. Автоподбор серверов — отдельная функция и работает независимо.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("Совместимость") {
                    Text("Сетевой мост переносит пакеты между iOS Network Extension и Xray. Он не меняет серверы StealthSurf, протокол или правила маршрутизации.").font(.footnote)
                }
            }.navigationTitle("Сетевой движок")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Готово") { dismiss() } } }
                .onAppear { vpn.refreshTunnelStatus() }
        }.preferredColorScheme(.dark)
    }
}
