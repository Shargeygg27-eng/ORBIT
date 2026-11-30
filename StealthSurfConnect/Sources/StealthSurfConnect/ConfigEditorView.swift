#if os(iOS) && canImport(SwiftUI)
import SwiftUI
struct ConfigEditorView: View {
    let client: Client
    let config: VPNConfig
    let onConnection: ((ConnectionSnapshot) async throws -> Void)?
    @State private var json = ""
    @State private var tab = "Основные"
    @State private var draft: SettingsDraft?
    @State private var location = ""
    @State private var catalog: [VPNLocation] = []
    @State private var catalogError = false
    @State private var proto = "vless"
    @State private var transport = "default"
    @State private var customDNS = false
    @State private var dnsURL = ""
    @State private var multiMode = false
    @State private var salamander = false
    @State private var advanced: [AdvancedFlag: Bool] = [:]
    @State private var reviewed: Data?
    @State private var confirm = false
    @State private var busy = false
    @State private var message = ""
    @State private var connection: String?
    var body: some View {
        ZStack { OrbitBackdrop(); ScrollView { VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Текущая конфигурация").font(.headline)
                LabeledContent("Протокол", value: config.protocolName)
                LabeledContent("Локация", value: String(config.location_id))
                NavigationLink("Маршрутизация и балансировщики") { RoutingView(client: client, config: config) }
            }.padding(18).orbitGlass()
            HStack(spacing: 5) {
                ForEach(["Основные", "Дополнительно", "JSON"], id: \.self) { item in
                    Button { withAnimation(.easeInOut(duration: 0.18)) { tab = item } } label: {
                        Text(item).font(.system(size: 12, weight: .medium))
                            .frame(maxWidth: .infinity).frame(minHeight: 43)
                            .background(tab == item ? Color.white.opacity(0.13) : Color.clear, in: Capsule())
                            .overlay(Capsule().strokeBorder(.white.opacity(tab == item ? 0.48 : 0.09), lineWidth: 0.8))
                    }.buttonStyle(OrbitConnectTap()).accessibilityAddTraits(tab == item ? .isSelected : [])
                }
            }.padding(4).orbitGlass()
            if draft != nil && tab != "JSON" {
                if tab == "Основные" { VStack(alignment: .leading, spacing: 16) {
                    Label("Подключение", systemImage: "network").font(.system(size: 16, weight: .semibold))
                    Picker("Протокол", selection: $proto) {
                        ForEach(SettingsDraft.protocols, id: \.self) { Text($0).tag($0) }
                    }
                    Divider()
                    Picker("Локация", selection: $location) {
                        if !catalog.contains(where: { String($0.id) == location && $0.is_active }) { Text("Текущая: \(location)").tag(location) }
                        ForEach(catalog.filter { $0.is_active }) { item in Text(item.displayName).tag(String(item.id)) }
                    }
                    if catalogError { Text("Каталог недоступен. Попробуйте обновить.").font(.caption) }
                    Button { Task { await loadLocations() } } label: { Label("Обновить локации", systemImage: "arrow.clockwise").frame(maxWidth: .infinity, alignment: .leading).padding(10).orbitGlass() }.buttonStyle(OrbitConnectTap()).disabled(busy)
                    Divider()
                    Picker("Транспорт", selection: $transport) {
                        Text("Исходный").tag("default"); Text("XHTTP").tag("xhttp"); Text("gRPC").tag("grpc")
                    }.pickerStyle(.menu)
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading).orbitGlass() }
                if tab == "Дополнительно" { VStack(alignment: .leading, spacing: 10) {
                    Label("Дополнительные параметры", systemImage: "slider.horizontal.3").font(.system(size: 16, weight: .semibold))
                    Toggle("Изменить DNS на собственный DoH", isOn: $customDNS)
                    if customDNS {
                        TextField("https://…/dns-query", text: $dnsURL).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    if transport == "grpc" { Toggle("gRPC Multi Mode", isOn: $multiMode) }
                    if proto == "hysteria2" { Toggle("Salamander", isOn: $salamander) }
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading).orbitGlass() }
                VStack(alignment: .leading, spacing: 10) {
                    if tab == "Дополнительно" && ["vless","trojan","trojan-2901","vless-2410"].contains(proto) {
                        Divider()
                        Label("Защита и маршрутизация", systemImage: "shield").font(.headline)
                        ForEach(AdvancedFlag.allCases.filter { advanced[$0] != nil }) { flag in
                            Toggle(flag.title, isOn: Binding(get: { advanced[flag] ?? false }, set: { advanced[flag] = $0 }))
                        }
                    }
                    Button { prepareVisual() } label: { Label("Проверить изменения", systemImage: "checkmark.circle").frame(maxWidth: .infinity).padding(12).orbitGlass() }.buttonStyle(OrbitConnectTap()).disabled(busy)
                }.padding(18).orbitGlass()
            }
            if tab == "JSON" || draft == nil { VStack(alignment: .leading, spacing: 14) {
                Label("Расширенные настройки", systemImage: "slider.horizontal.3").font(.headline)
                Text("Вставьте полный набор настроек API. Неотправленные поля могут быть сброшены сервером.").font(.footnote)
                TextEditor(text: $json).font(.system(.body, design: .monospaced)).frame(minHeight: 180).scrollContentBackground(.hidden).padding(8).orbitGlass().autocorrectionDisabled().textInputAutocapitalization(.never)
                Button("Загрузить настройки в визуальный редактор") {
                    do {
                        let d = try SettingsDraft(configID: config.id, completeJSON: Data(json.utf8))
                        advanced = Dictionary(uniqueKeysWithValues: AdvancedFlag.allCases.compactMap { flag in d.advancedValue(flag).map { (flag, $0) } }); draft = d; tab = "Основные"; location = String(d.location); proto = d.protocolName; transport = d.transport; customDNS = false; dnsURL = d.customDNSURL; multiMode = d.grpcMultiMode; salamander = d.salamander; message = ""
                    } catch { message = "Нужен полный корректный JSON настроек" }
                }.buttonStyle(OrbitConnectTap()).disabled(busy || json.isEmpty)
                Button("Проверить и применить JSON") {
                    do {
                        reviewed = try SettingsDraft(configID: config.id, completeJSON: Data(json.utf8)).reviewedPayload()
                        confirm = true
                    } catch { message = "Некорректные настройки" }
                }.buttonStyle(OrbitConnectTap()).disabled(busy || json.isEmpty)
            }.padding(18).orbitGlass() }
            if busy { ProgressView() }
            if !message.isEmpty { Text(message) }
            if onConnection != nil { Button("Синхронизировать с ORBIT") { Task { await syncConnection() } }.disabled(busy) }
            if let connection { ShareLink(item: connection) { Text("Экспорт новой ссылки подключения") } }
        }.padding(20) } }.preferredColorScheme(.dark).orbitConnectPage(config.title ?? "Конфигурация")
        .task { await loadLocations(); await loadAutomatic() }
        .alert("Изменить конфигурацию на сервере?", isPresented: $confirm) {
            Button("Отмена", role: .cancel) { reviewed = nil }
            Button("Применить", role: .destructive) { if let reviewed { Task { await apply(reviewed) } } }
        } message: { Text("Подключение может быть прервано, а дополнительные устройства удалены. Сервер может пересоздать конфигурацию и сбросить нестандартные правила Xray.") }
    }
    @MainActor private func loadLocations() async {
        do { catalog = try await client.locationCatalog(); catalogError = catalog.isEmpty }
        catch { catalogError = true }
    }
    @MainActor private func loadAutomatic() async {
        do {
            guard let fresh = try await client.configs().first(where: { $0.id == config.id }) else { throw APIError.invalidSettings }
            let d = try SettingsDraft.automatic(fresh)
            advanced = Dictionary(uniqueKeysWithValues: AdvancedFlag.allCases.compactMap { flag in d.advancedValue(flag).map { (flag, $0) } }); draft = d; location = String(d.location); proto = d.protocolName; transport = d.transport; dnsURL = d.customDNSURL; multiMode = d.grpcMultiMode; salamander = d.salamander
        } catch { message = "API не вернул достаточных настроек для автоматического редактирования." }
    }
    private func prepareVisual() {
        guard var d = draft, let id = Int(location) else { message = "Некорректная локация"; return }
        do {
            if id != d.location { try d.setLocation(id) }
            if proto != d.protocolName { try d.setProtocol(proto) }
            if transport != d.transport { try d.setTransport(xhttp: transport == "xhttp", grpc: transport == "grpc") }
            if customDNS { try d.setCustomDNS(dnsURL) }
            if transport == "grpc" { try d.setGRPCMultiMode(multiMode) }
            if proto == "hysteria2" { try d.setSalamander(salamander) }
            for (flag, value) in advanced where d.advancedValue(flag) != value {
                try d.setAdvanced(flag, enabled: value)
            }
            let data = try d.reviewedPayload()
            json = String(decoding: data, as: UTF8.self)
            reviewed = data; confirm = true; message = "Проверьте последствия изменения."
        } catch { message = "Несовместимые настройки" }
    }
    @MainActor private func syncConnection() async {
        guard let onConnection else { return }
        busy = true; defer { busy = false }
        do { let snapshot = try await client.refreshConnection(id: config.id); try await onConnection(snapshot); message = "Конфигурация передана в ORBIT" }
        catch { message = "Синхронизация не подтверждена. Повторите обновление." }
    }
    @MainActor private func apply(_ data: Data) async {
        busy = true; defer { busy = false; reviewed = nil }
        connection = nil
        do {
            let result = try await client.updateAndReadConnection(id: config.id, reviewedJSON: data, confirmed: true)
            draft = nil; json = ""; await loadAutomatic()
            connection = result.connection_url
            if let onConnection {
                do {
                    let snapshot = try await client.refreshConnection(id: config.id)
                    try await onConnection(snapshot)
                    message = "Изменения приняты и профиль ORBIT обновлён. Переподключите VPN для применения."
                } catch {
                    message = "Изменения на сервере приняты, но импорт в ORBIT не подтверждён. Повторите синхронизацию."
                }
            } else {
                message = "Изменения приняты. Импортируйте новую ссылку."
            }
        } catch { message = "Не удалось подтвердить результат. Обновите список перед повторной попыткой." }
    }
}
#endif
