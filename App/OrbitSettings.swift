import SwiftUI
import NetworkExtension

struct OrbitSettings: View {
    @ObservedObject var store: ServerStore
    @ObservedObject var metrics: NetworkMetrics
    @ObservedObject var vpn: VPNController
    @AppStorage("orbit.engine") private var engine = "auto"
    @AppStorage("orbit.routing") private var routing = "smart"
    @AppStorage("orbit.fallback") private var fallback = true
    @AppStorage("orbit.autoReconnect") private var autoReconnect = false
    @AppStorage("orbit.localNetwork") private var localNetwork = true
    @AppStorage("orbit.directDomains") private var directDomains = ""
    @AppStorage("orbit.proxyDomains") private var proxyDomains = ""
    @AppStorage("orbit.fingerprint") private var fingerprint = "profile"
    @AppStorage("orbit.grpcMulti") private var grpcMulti = false
    @AppStorage("orbit.startupProbe") private var startupProbe = false
    @AppStorage("orbit.customEnabled") private var customEnabled = false
    @State private var jsonDraft = ""
    @State private var configMessage = ""
    @State private var showEditor = false
    @State private var section = "Основные"
    private var transport: String {
        URLComponents(string: store.link)?.queryItems?.first(where: { $0.name == "type" })?.value ?? ""
    }
    private var tls: String {
        URLComponents(string: store.link)?.queryItems?.first(where: { $0.name == "security" })?.value ?? ""
    }
    private let sections = ["Основные", "Дополнительно", "Конфигурация", "Диагностика"]
    nonisolated static func supportedLink(_ link: String) -> Bool {
        ["vless://", "vmess://", "trojan://", "ss://", "hysteria2://", "hy2://"].contains { link.lowercased().hasPrefix($0) }
    }
    private var protocolName: String {
        switch store.link.components(separatedBy: "://").first?.lowercased() {
        case "vless": return "VLESS"
        case "vmess": return "VMess"
        case "trojan": return "Trojan"
        case "ss": return "Shadowsocks"
        case "hy2", "hysteria2": return "Hysteria 2"
        default: return "Не выбран"
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Настройки").font(.title2.weight(.medium))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(sections, id: \.self) { item in
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) { section = item }
                        } label: {
                            Text(item).font(.subheadline)
                                .padding(.horizontal, 12).padding(.vertical, 10)
                                .background(.white.opacity(section == item ? 0.15 : 0.025), in: Capsule())
                                .overlay(Capsule().strokeBorder(.white.opacity(section == item ? 0.5 : 0.12)))
                        }
                    }
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch section {
                    case "Дополнительно": advanced
                    case "Конфигурация": configuration
                    case "Диагностика": diagnostics
                    default: basic
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    private var basic: some View {
        VStack(alignment: .leading, spacing: 18) {
            group("VPN-ядро") {
                choice("Автоматически", "Ferrum; при несовместимости или ошибке запуска — Xray", value: "auto", selected: $engine)
                Divider()
                choice("Ferrum", "Rust · мобильное ядро", value: "ferrum", selected: $engine)
                Divider()
                choice("Xray", "Оригинальное ядро · VLESS и VMess", value: "xray", selected: $engine)
                Divider()
                Text("sing-box и Mihomo пока не интегрированы.").font(.caption).foregroundStyle(.secondary)
            }
            group("Протокол") {
                info("Текущий", protocolName)
                Text("Протокол определяется параметрами сервера. Выберите совместимый сервер из подписки.").font(.caption).foregroundStyle(.secondary)
                ForEach(store.servers) { server in
                    Button { store.selected = server.id; Task { await vpn.switchServer(to: server.link) } } label: {
                        HStack { Image(systemName: store.selected == server.id ? "largecircle.fill.circle" : "circle"); Text(server.name).lineLimit(1); Spacer() }
                            .frame(minHeight: 44)
                    }
                }
            }
            group("Информация") {
                info("Версия Xray", "Ferrum " + (Bundle.main.object(forInfoDictionaryKey: "OrbitFerrumVersion") as? String ?? "—"))
                Divider()
                info("Версия приложения", "ORBIT " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"))
                Divider()
                Link(destination: URL(string: "https://t.me/sharleeey")!) {
                    HStack { Text("Telegram"); Spacer(); Text("@sharleeey").foregroundStyle(.secondary); Image(systemName: "chevron.right").font(.caption) }
                }
            }
        }
    }
    private var advanced: some View {
        VStack(alignment: .leading, spacing: 18) {
            group("Дополнительные параметры") {
                Toggle("Резервное ядро при несовместимости", isOn: $fallback).tint(.gray)
                    .disabled(engine != "auto")
                Text("В автоматическом режиме Xray может использоваться при ошибке импорта или запуска Ferrum.").font(.caption).foregroundStyle(.secondary)
                Divider()
                Toggle("Восстановление соединения", isOn: $autoReconnect).tint(.gray)
                Text("До трёх повторных попыток, пока приложение работает. Не заменяет системную защиту от утечек.").font(.caption).foregroundStyle(.secondary)
                Divider()
                if engine != "xray" {
                    Toggle("Проверка сервера перед запуском", isOn: $startupProbe).tint(.gray)
                    Text("Ferrum проверяет доступность через HTTPS. Сервис проверки увидит IP подключения.").font(.caption).foregroundStyle(.secondary)
                }
                if transport == "grpc" {
                    Divider()
                    Toggle("gRPC multi mode", isOn: $grpcMulti).tint(.gray)
                    Text("Требуется совместимость сервера с TunMulti.").font(.caption).foregroundStyle(.secondary)
                }
                if ["tls", "reality"].contains(tls) {
                    Divider()
                    Picker("TLS-отпечаток", selection: $fingerprint) {
                        Text("Как в профиле").tag("profile")
                        Text("Chrome").tag("chrome")
                        Text("Firefox").tag("firefox")
                        Text("Safari").tag("safari")
                        Text("Случайный").tag("random")
                    }.tint(.white)
                    Text("Не все отпечатки совместимы с каждым сервером.").font(.caption).foregroundStyle(.secondary)
                }
                Divider()
                info("Транспорт", transport.isEmpty ? "Из профиля" : transport)
                Text("XHTTP и gRPC выбираются по ссылке сервера или через JSON.").font(.caption).foregroundStyle(.secondary)
            }
            Button("Сбросить до рекомендуемых настроек") { engine = "auto"; routing = "smart"; fallback = true; autoReconnect = false; localNetwork = true; directDomains = ""; proxyDomains = ""; fingerprint = "profile"; grpcMulti = false; startupProbe = false; customEnabled = false }
                .frame(maxWidth: .infinity).padding().background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
        }
    }
    private var configuration: some View {
        VStack(alignment: .leading, spacing: 18) {
        group("Маршрутизация") {
            choice("Умная маршрутизация", "Российские домены и локальная сеть напрямую; остальной трафик через VPN.", value: "smart", selected: $routing)
            Divider()
            choice("Глобальный режим", "Весь поддерживаемый интернет-трафик через VPN.", value: "global", selected: $routing)
            Divider()
            if routing == "smart" {
                Toggle("Локальная сеть напрямую", isOn: $localNetwork).tint(.gray)
                Divider()
                Text("Всегда через VPN").font(.subheadline)
                TextField("example.com", text: $proxyDomains, axis: .vertical).textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(.roundedBorder)
                Text("Дополнительно напрямую").font(.subheadline)
                TextField("example.ru", text: $directDomains, axis: .vertical).textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(.roundedBorder)
                Text("Домены через пробел или запятую. Правила VPN имеют приоритет.").font(.caption).foregroundStyle(.secondary)
            }
            Text("Настройки применяются при следующем подключении. Маршрутизация по доменам и IP не гарантирует классификацию каждого ресурса.").font(.caption).foregroundStyle(.secondary)
        }
        group("JSON-конфигурация") {
            Toggle("Использовать собственный outbound", isOn: $customEnabled).tint(.gray)
            Button("Редактировать JSON") {
                do { jsonDraft = try OrbitConfigVault.read(); configMessage = ""; showEditor = true }
                catch { configMessage = "Не удалось прочитать Keychain" }
            }
            Text("Хранится в Keychain. Поддерживается один прокси-outbound; ORBIT сохраняет собственные TUN, DNS и маршруты.").font(.caption).foregroundStyle(.secondary)
            if !configMessage.isEmpty { Text(configMessage).font(.caption).foregroundStyle(.secondary) }
        }
        }.sheet(isPresented: $showEditor) {
            NavigationStack {
                VStack(alignment: .leading, spacing: 12) {
                    Text("JSON с массивом outbounds").font(.caption).foregroundStyle(.secondary)
                    TextEditor(text: $jsonDraft).font(.system(.body, design: .monospaced)).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Text(configMessage).font(.caption)
                    Button("Сохранить") {
                        do { try OrbitConfigVault.save(jsonDraft); customEnabled = true; jsonDraft = ""; showEditor = false; configMessage = "Сохранено в Keychain" }
                        catch { configMessage = "Неверный JSON или ошибка Keychain" }
                    }.frame(maxWidth: .infinity).padding()
                    Button("Удалить конфигурацию", role: .destructive) {
                        do { try OrbitConfigVault.clear(); customEnabled = false; jsonDraft = ""; showEditor = false }
                        catch { configMessage = "Не удалось удалить конфигурацию" }
                    }
                }.padding().navigationTitle("JSON").navigationBarTitleDisplayMode(.inline).toolbar { Button("Закрыть") { jsonDraft = ""; showEditor = false } }
            }.preferredColorScheme(.dark)
        }
    }
    private var diagnostics: some View {
        group("Диагностика") {
            info("Ядро", vpn.engineInfo["engine"] ?? "—")
            info("Версия активного ядра", vpn.engineInfo["version"] ?? "—")
            info("Маршрутизация", vpn.engineInfo["routing"] ?? "—")
            if let memory = vpn.runtimeStats["physicalFootprintBytes"] as? NSNumber {
                info("Память туннеля", String(format: "%.1f МиБ", memory.doubleValue / 1048576))
            }
            if let tcp = vpn.runtimeStats["activeTCPFlows"] as? NSNumber { info("TCP-соединения", tcp.stringValue) }
            if let udp = vpn.runtimeStats["activeUDPFlows"] as? NSNumber { info("UDP-сессии", udp.stringValue) }
            if let dropped = vpn.runtimeStats["droppedPackets"] as? NSNumber { info("Потерянные пакеты", dropped.stringValue) }
            Divider()
            info("IP", metrics.ip)
            Divider()
            info("HTTP-задержка", metrics.latency)
            Divider()
            info("Скорость", metrics.speed)
            Divider()
            Button { Task { await vpn.refreshRuntime(); await metrics.measure() } } label: {
                Label("Проверить соединение", systemImage: "waveform.path.ecg").frame(maxWidth: .infinity).padding(10)
            }.disabled(metrics.busy || vpn.status != .connected)
            Text(metrics.message).font(.caption).foregroundStyle(.secondary)
        }
    }
    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 12, content: content)
                .padding(15)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.08), .white.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing)))
        }
    }
    private func choice(_ name: String, _ detail: String, value: String, selected: Binding<String>) -> some View {
        Button { selected.wrappedValue = value } label: {
            HStack(alignment: .center, spacing: 13) {
                Image(systemName: selected.wrappedValue == value ? "largecircle.fill.circle" : "circle").font(.title2.weight(.light)).foregroundStyle(selected.wrappedValue == value ? Color.white : Color.gray)
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).font(.body.weight(.medium))
                    Text(detail).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }
    }
    private func info(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label); Spacer(minLength: 8); Text(value).foregroundStyle(.secondary).font(.footnote).multilineTextAlignment(.trailing)
        }.frame(minHeight: 28)
    }
}
