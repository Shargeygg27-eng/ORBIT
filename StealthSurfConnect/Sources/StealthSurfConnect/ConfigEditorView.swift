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
    @State private var fingerprint: Bool? = nil
    @State private var loopbacks: Bool? = nil
    @State private var xrayJSON = ""
    @State private var xrayAvailable = false
    @State private var xrayConfirmation = false
    @Environment(\.dismiss) private var dismiss
    @State private var reviewed: Data?
    @State private var confirm = false
    @State private var busy = false
    @State private var message = ""
    @State private var connection: String?
    @AppStorage("orbit.studio.accent") private var accentName = "red"
    @AppStorage("orbit.studio.panelOpacity") private var panelOpacity = 0.018
    @AppStorage("orbit.studio.outlineWidth") private var outlineWidth = 0.5
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var accent: Color { OrbitConnectPalette.accent(accentName) }
    private var xrayProtocol: Bool { ["vless","trojan","trojan-2901","vless-2410"].contains(proto) }
    private var displayedProtocol: String {
        if proto == "vless-2410" { return "vless" }
        if proto == "trojan-2901" { return "trojan" }
        return proto
    }
    private var protocols: [(id: String, title: String, detail: String)] {
        [
            ("vless", "VLESS", "Лёгкий протокол для стабильности и скорости"),
            ("openflux", "OpenFlux", "Туннель через поддерживаемые сервисы и прямое подключение"),
            ("trojan", "Trojan", "Использует HTTPS-подобный транспорт"),
            ("hysteria2", "Hysteria 2", "Рассчитан на сети с потерями пакетов"),
            ("amnezia-wg-2", "AmneziaWG", "WireGuard с дополнительной обфускацией"),
            ("shadowsocks-2022", "Shadowsocks 2022", "Лёгкий зашифрованный прокси"),
            ("wg", "WireGuard", "Быстрый и лёгкий VPN-протокол")
        ]
    }
    var body: some View {
        ZStack {
            OrbitBackdrop()
            VStack(spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: "globe.europe.africa").font(.system(size: 25, weight: .light)).foregroundStyle(accent)
                    Text("ORBIT").font(.system(size: 24, weight: .bold))
                    Text("VPN").font(.system(size: 24, weight: .light)).foregroundStyle(.white.opacity(0.65))
                }.padding(.top, 8)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        ZStack {
                            Text("Настройки конфига").font(.system(size: 21, weight: .semibold)).multilineTextAlignment(.center).padding(.horizontal, 35)
                            HStack {
                                Spacer()
                                Button { dismiss() } label: {
                                    Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).frame(width: 38, height: 38)
                                        .background(Circle().fill(.white.opacity(0.10)))
                                        .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 0.7))
                                }.buttonStyle(OrbitConnectTap()).accessibilityLabel("Закрыть")
                            }
                        }.padding(.top, 5)
                        tabs
                        if tab == "Основные" {
                            if draft != nil { basicPanel }
                            else { Text("Настройки не получены. Откройте JSON или обновите конфигурацию.").font(.footnote).foregroundStyle(.secondary) }
                        } else if tab == "Дополнительно" {
                            if draft != nil { advancedPanel }
                            else { Text("Дополнительные параметры недоступны без полного снимка настроек.").font(.footnote).foregroundStyle(.secondary) }
                        } else { jsonPanel }
                        if draft != nil && tab != "JSON" {
                            Button { prepareVisual() } label: {
                                Label("Проверить изменения", systemImage: "checkmark.circle").font(.system(size: 15, weight: .semibold))
                                    .frame(maxWidth: .infinity, minHeight: 48).orbitGlass()
                            }.buttonStyle(OrbitConnectTap()).disabled(busy)
                        }
                        if busy { ProgressView().frame(maxWidth: .infinity) }
                        if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
                        if onConnection != nil { Button("Синхронизировать с ORBIT") { Task { await syncConnection() } }.disabled(busy) }
                        if let connection { ShareLink(item: connection) { Text("Экспорт новой ссылки подключения") } }
                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                }.scrollIndicators(.hidden)
                    .background { glassSurface(32) }
                    .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
            }.padding(.horizontal, 8).padding(.bottom, 8)
        }.foregroundStyle(.white).tint(.white).preferredColorScheme(.dark)
            .toolbar(.hidden, for: .navigationBar)
            .task { await loadLocations(); await loadAutomatic() }
            .alert("Изменить конфигурацию на сервере?", isPresented: $confirm) {
                Button("Отмена", role: .cancel) { reviewed = nil }
                Button("Применить", role: .destructive) { if let reviewed { Task { await apply(reviewed) } } }
            } message: { Text("Подключение может быть прервано, а дополнительные устройства удалены. Сервер может пересоздать конфигурацию и сбросить нестандартные правила Xray.") }
            .alert("Изменить Xray-конфиг?", isPresented: $xrayConfirmation) {
                Button("Отмена", role: .cancel) {}
                Button("Применить", role: .destructive) { Task { await applyXray() } }
            } message: { Text("Это изменит серверный Xray JSON. Проверьте конфигурацию перед подтверждением.") }
    }
    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(["Основные", "Дополнительно", "JSON"], id: \.self) { item in
                Button { withAnimation(.easeInOut(duration: 0.18)) { tab = item } } label: {
                    Text(item).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 41)
                        .background(tab == item ? Color.white.opacity(0.14) : Color.clear, in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(tab == item ? 0.48 : 0.08), lineWidth: 0.8))
                }.buttonStyle(OrbitConnectTap()).accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }.padding(4).background { glassSurface(24) }
    }
    private var basicPanel: some View {
        VStack(alignment: .leading, spacing: 13) {
            section("Протокол", icon: "square.3.layers.3d")
            VStack(spacing: 0) {
                ForEach(protocols.indices, id: \.self) { index in
                    let item = protocols[index]
                    if index > 0 { ruleDivider }
                    Button {
                        if displayedProtocol != item.id { proto = item.id; if !xrayProtocol { transport = "default"; multiMode = false }; if proto != "hysteria2" { salamander = false } }
                    } label: {
                        HStack(alignment: .center, spacing: 13) {
                            radio(displayedProtocol == item.id)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(item.title).font(.system(size: 17, weight: .semibold))
                                    if item.id == "vless" { tag("рекомендуем", color: Color(red: 0.10, green: 0.42, blue: 0.16)) }
                                    if item.id == "openflux" { tag("эксперимент", color: .white.opacity(0.17)) }
                                }
                                Text(item.detail).font(.system(size: 13)).foregroundStyle(.white.opacity(0.68)).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }.padding(.horizontal, 12).padding(.vertical, 11).frame(minHeight: 60).contentShape(Rectangle())
                    }.buttonStyle(OrbitConnectTap()).accessibilityAddTraits(displayedProtocol == item.id ? .isSelected : [])
                }
            }.background { glassSurface(19) }
            if proto == "vless-2410" || proto == "trojan-2901" {
                Text("Текущий вариант протокола сохранён: " + proto).font(.caption).foregroundStyle(.secondary)
            }
            section("Локация", icon: "location")
            VStack(alignment: .leading, spacing: 12) {
                Picker("Локация", selection: $location) {
                    if !catalog.contains(where: { String($0.id) == location && $0.is_active }) { Text("Текущая: \(location)").tag(location) }
                    ForEach(catalog.filter { $0.is_active }) { item in Text(item.displayName).tag(String(item.id)) }
                }
                if catalogError { Text("Каталог недоступен.").font(.caption) }
                Button { Task { await loadLocations() } } label: { Label("Обновить локации", systemImage: "arrow.clockwise") }.disabled(busy)
                NavigationLink("Маршрутизация и балансировщики") { RoutingView(client: client, config: config) }
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background { glassSurface(19) }
        }
    }
    private var advancedPanel: some View {
        VStack(alignment: .leading, spacing: 13) {
            section("Дополнительные параметры", icon: "slider.horizontal.3")
            if xrayProtocol {
                VStack(spacing: 0) {
                    if xrayAvailable {
                        Button { tab = "JSON" } label: {
                            HStack(spacing: 13) {
                                Image(systemName: "chevron.left.forwardslash.chevron.right").font(.system(size: 19, weight: .medium)).foregroundStyle(.white.opacity(0.8)).frame(width: 26)
                                rowText("Доступ к Xray-конфигу", "Открывает низкоуровневые настройки")
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.caption)
                            }.padding(12).frame(minHeight: 62).contentShape(Rectangle())
                        }.buttonStyle(OrbitConnectTap())
                        ruleDivider
                    }
                    check("Использовать XHTTP", "Передаёт трафик через HTTP-запросы. Может снизить скорость", value: transport == "xhttp") {
                        transport = transport == "xhttp" ? "default" : "xhttp"; multiMode = false
                    }
                    ruleDivider
                    check("Использовать gRPC", "Альтернативный транспорт для совместимых серверов", value: transport == "grpc") {
                        transport = transport == "grpc" ? "default" : "grpc"; multiMode = false
                    }
                    if transport == "grpc" {
                        ruleDivider
                        check("gRPC multi mode", "Экспериментальный режим. При проблемах отключите", value: multiMode) { multiMode.toggle() }
                    }
                    if let fp = fingerprint {
                        ruleDivider
                        check("Случайный TLS-отпечаток", "Меняет TLS-отпечаток вместо фиксированного Chrome", value: fp) { fingerprint = !fp }
                    }
                    if let loop = loopbacks {
                        ruleDivider
                        check("Автопереключение туннелей", "При полном отказе группы балансировщика используется следующая", value: loop) { loopbacks = !loop }
                    }
                }.background { glassSurface(19) }
            }
            if proto == "hysteria2" {
                check("Salamander", "Дополнительная обфускация Hysteria 2", value: salamander) { salamander.toggle() }.background { glassSurface(19) }
            }
            if xrayProtocol {
                section("DNS", icon: "globe")
                VStack(spacing: 0) {
                    check("Собственный DoH", "Использовать свой HTTPS DNS-сервер", value: customDNS) { customDNS.toggle() }
                    if customDNS { TextField("https://…/dns-query", text: $dnsURL).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().padding(12) }
                }.background { glassSurface(19) }
            }
            Text("Доступны только совместимые параметры. Остальные поля сохранены в JSON.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private var jsonPanel: some View {
        VStack(alignment: .leading, spacing: 13) {
            section("Настройки JSON", icon: "curlybraces")
            Text("Полный набор настроек API. Неотправленные поля могут быть сброшены сервером.").font(.footnote).foregroundStyle(.secondary)
            if let draft, json.isEmpty {
                Button("Загрузить текущие настройки") {
                    do { json = String(decoding: try draft.reviewedPayload(), as: UTF8.self) }
                    catch { message = "Не удалось получить JSON" }
                }
            }
            TextEditor(text: $json).font(.system(.body, design: .monospaced)).frame(minHeight: 180).scrollContentBackground(.hidden).padding(8).background { glassSurface(16) }.autocorrectionDisabled().textInputAutocapitalization(.never)
            Button("Загрузить настройки в визуальный редактор") {
                do { let next = try SettingsDraft(configID: config.id, completeJSON: Data(json.utf8)); populate(next); tab = "Основные"; message = "" }
                catch { message = "Нужен полный корректный JSON настроек" }
            }.disabled(busy || json.isEmpty)
            Button("Проверить и применить JSON") {
                do { reviewed = try SettingsDraft(configID: config.id, completeJSON: Data(json.utf8)).reviewedPayload(); confirm = true }
                catch { message = "Некорректные настройки" }
            }.disabled(busy || json.isEmpty)
            if xrayAvailable {
                section("Xray-конфиг", icon: "terminal")
                Text("Изменения применяются на сервере только после подтверждения.").font(.caption).foregroundStyle(.secondary)
                TextEditor(text: $xrayJSON).font(.system(.body, design: .monospaced)).frame(minHeight: 180).scrollContentBackground(.hidden).padding(8).background { glassSurface(16) }.autocorrectionDisabled().textInputAutocapitalization(.never)
                Button("Проверить и применить Xray-конфиг") {
                    do { _ = try ConfigurationEditor.xrayBody(json: xrayJSON); xrayConfirmation = true }
                    catch { message = "Некорректный Xray JSON" }
                }.disabled(busy || xrayJSON.isEmpty)
            }
        }
    }
    private func section(_ title: String, icon: String) -> some View {
        HStack(spacing: 9) { Image(systemName: icon).foregroundStyle(accent); Text(title).foregroundStyle(.white) }.font(.system(size: 18, weight: .semibold))
    }
    private var ruleDivider: some View { Rectangle().fill(.white.opacity(0.13)).frame(height: 1).padding(.horizontal, 12) }
    private func glassSurface(_ radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return shape.fill(Color.white.opacity(reduceTransparency ? max(0.10, OrbitConnectPalette.fill(panelOpacity)) : OrbitConnectPalette.fill(panelOpacity)))
            .overlay(shape.strokeBorder(.white.opacity(0.20), lineWidth: OrbitConnectPalette.width(outlineWidth)))
            .allowsHitTesting(false)
    }
    private func tag(_ title: String, color: Color) -> some View {
        Text(title).font(.system(size: 10, weight: .medium)).padding(.horizontal, 7).padding(.vertical, 4).background(color, in: Capsule()).lineLimit(1)
    }
    private func radio(_ selected: Bool) -> some View {
        ZStack {
            Circle().strokeBorder(selected ? accent : .white.opacity(0.43), lineWidth: 2).frame(width: 26, height: 26)
            if selected { Circle().fill(accent).frame(width: 20, height: 20); Circle().fill(.white).frame(width: 10, height: 10) }
        }.frame(width: 27)
    }
    private func rowText(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 16, weight: .semibold))
            Text(detail).font(.system(size: 13)).foregroundStyle(.white.opacity(0.68)).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func check(_ title: String, _ detail: String, value: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 13) {
                RoundedRectangle(cornerRadius: 6).fill(value ? accent : .clear)
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(value ? accent : .white.opacity(0.43), lineWidth: 1.6))
                    .overlay { if value { Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white) } }
                    .frame(width: 26, height: 26)
                rowText(title, detail)
            }.padding(12).frame(minHeight: 62).contentShape(Rectangle())
        }.buttonStyle(OrbitConnectTap()).accessibilityValue(value ? "Включено" : "Выключено")
    }
    private func populate(_ d: SettingsDraft) {
        draft = d; location = String(d.location); proto = d.protocolName; transport = d.transport
        customDNS = false; dnsURL = d.customDNSURL; multiMode = d.grpcMultiMode; salamander = d.salamander
        fingerprint = d.advancedValue(.randomFingerprint); loopbacks = d.loopbacks
    }
    @MainActor private func applyXray() async {
        busy = true; defer { busy = false }
        do {
            _ = try await client.updateXray(id: config.id, json: xrayJSON, confirmed: true)
            await loadAutomatic()
            if let onConnection {
                do { let snapshot = try await client.refreshConnection(id: config.id); try await onConnection(snapshot); message = "Xray-конфиг обновлён. Переподключите VPN." }
                catch { message = "Xray-конфиг сохранён на сервере; синхронизация не подтверждена." }
            } else { message = "Xray-конфиг обновлён на сервере." }
        } catch { message = "Изменение не подтверждено сервером." }
    }
    @MainActor private func loadLocations() async {
        do { catalog = try await client.locationCatalog(); catalogError = catalog.isEmpty }
        catch { catalogError = true }
    }
    @MainActor private func loadAutomatic() async {
        do {
            guard let fresh = try await client.configs().first(where: { $0.id == config.id }) else { throw APIError.invalidSettings }
            let d = try SettingsDraft.automatic(fresh)
            populate(d)
            if let raw = fresh.xray_config, let wrapper = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any],
               let config = wrapper["xray_config"] as? [String: Any], let data = try? JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys]) {
                xrayJSON = String(decoding: data, as: UTF8.self); xrayAvailable = true
            } else { xrayJSON = ""; xrayAvailable = false }
        } catch { message = "API не вернул достаточных настроек для автоматического редактирования." }
    }
    private func prepareVisual() {
        guard var d = draft, let id = Int(location) else { message = "Некорректная локация"; return }
        do {
            if id != d.location { try d.setLocation(id) }
            if proto != d.protocolName { try d.setProtocol(proto) }
            if transport != d.transport { try d.setTransport(xhttp: transport == "xhttp", grpc: transport == "grpc") }
            if xrayProtocol && customDNS { try d.setCustomDNS(dnsURL) }
            if xrayProtocol && transport == "grpc" { try d.setGRPCMultiMode(multiMode) }
            if proto == "hysteria2" { try d.setSalamander(salamander) }
            if xrayProtocol {
                if let fingerprint, d.advancedValue(.randomFingerprint) != fingerprint { try d.setAdvanced(.randomFingerprint, enabled: fingerprint) }
                if let loopbacks, d.loopbacks != loopbacks { try d.setLoopbacks(loopbacks) }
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
