import SwiftUI
import NetworkExtension

struct OrbitTransportView: View {
    @ObservedObject var store: ServerStore
    @ObservedObject var vpn: VPNController
    @State private var draft = OrbitNetworkSettings.load().effectiveTransport
    @State private var message = ""
    @State private var busy = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("Параметры профиля") {
                    Text("Протокол, транспорт, адрес, SNI и ключи REALITY сохраняются из профиля StealthSurf или подписки.")
                    Picker("TLS Fingerprint", selection: $draft.fingerprint) {
                        ForEach(OrbitTransportOptions.Fingerprint.allCases) { Text($0 == .profile ? "Из профиля" : $0 == .random ? "Случайный" : $0.rawValue).tag($0) }
                    }
                    Picker("Mux", selection: $draft.mux) {
                        ForEach(OrbitTransportOptions.Mux.allCases) { Text($0 == .profile ? "Из профиля" : $0 == .enabled ? "Включить" : "Выключить").tag($0) }
                    }
                    Toggle("TLS Fragmentation", isOn: $draft.fragmentation)
                    Toggle("XHTTP Padding", isOn: $draft.xhttpPadding)
                    Toggle("XHTTP XMUX", isOn: $draft.xhttpXmux)
                    Picker("gRPC Multi Mode", selection: Binding(get: { draft.grpcMultiMode.map { $0 ? "on" : "off" } ?? "profile" }, set: { draft.grpcMultiMode = $0 == "profile" ? nil : $0 == "on" })) {
                        Text("Из профиля").tag("profile"); Text("Включить").tag("on"); Text("Выключить").tag("off")
                    }
                    Text("Переопределения применяются только к совместимым профилям. Fragmentation ограничена TLS поверх TCP. Mux не включается для Vision. XHTTP extra сохраняется без изменения.").font(.caption)
                }.orbitListRows()
                Section("Проверка и сохранение") {
                    Text(store.servers.first { $0.id == store.selected }?.name ?? "Выберите сервер")
                    Button("Проверить и сохранить") { validateAndSave() }
                        .disabled(busy || store.link.isEmpty || ![.invalid, .disconnected].contains(vpn.status))
                    Button("Сбросить переопределения") { draft = .init(); message = "Проверьте и сохраните настройки." }
                    if busy { ProgressView() }
                    Text(message).font(.caption)
                    Text("Проверка Xray не устанавливает соединение и не гарантирует обход блокировок. Настройки применятся при следующем подключении.").font(.caption)
                }.orbitListRows()
            }.orbitList().orbitPage("Дополнительные параметры")

        }.preferredColorScheme(.dark)
    }
    private func validateAndSave() {
        let link = store.link
        let requested = draft
        let previous = OrbitNetworkSettings.load()
        var settings = previous
        settings.transportOptions = requested
        let snapshot = settings
        busy = true; message = ""
        Task {
            let valid: Bool = await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    do {
                        let api = XrayV3API()
                        let input = try OrbitProfile.coreInput(link)
                        let json = input.hasPrefix("{") ? input : try api.convertShareLinks(input)
                        guard let root = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else { continuation.resume(returning: false); return }
                        let config = try snapshot.config(root, port: api.freePort())
                        let bytes = try JSONSerialization.data(withJSONObject: config)
                        try api.validate(json: String(decoding: bytes, as: UTF8.self))
                        continuation.resume(returning: true)
                    } catch { continuation.resume(returning: false) }
                }
            }
            busy = false
            guard valid, draft == requested, store.link == link else {
                message = "Проверка не пройдена или профиль изменился. Старые настройки сохранены."; return
            }
            do {
                var current = OrbitNetworkSettings.load()
                guard current == previous else { message = "Сетевые настройки изменились. Повторите проверку."; return }
                current.transportOptions = requested
                UserDefaults.standard.set(try current.encoded(), forKey: OrbitNetworkSettings.storageKey)
                message = "Конфигурация проверена и сохранена. Переподключите VPN."
            } catch { message = "Не удалось сохранить настройки." }
        }
    }
}
