import SwiftUI
import AppIntents
import PhotosUI
import Vision
import LocalAuthentication
import CoreImage.CIFilterBuiltins
import UIKit
import Combine

enum OrbitShortcutDestination: String, AppEnum {
    case dashboard, servers, security, intelligence, subscriptions
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Раздел ORBIT"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .dashboard: "Главная", .servers: "Серверы", .security: "Безопасность",
        .intelligence: "Intelligence", .subscriptions: "Подписки"
    ]
}
struct OrbitOpenIntent: AppIntent {
    static var title: LocalizedStringResource = "Открыть раздел ORBIT"
    static var description = IntentDescription("Открывает нужный раздел приложения, не меняя состояние VPN.")
    static var openAppWhenRun = true
    @Parameter(title: "Раздел") var destination: OrbitShortcutDestination
    init() {}
    init(destination: OrbitShortcutDestination) { self.destination = destination }
    @MainActor func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(destination.rawValue, forKey: "orbit.shortcut.destination")
        return .result()
    }
}
struct OrbitShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OrbitOpenIntent(destination: .dashboard), phrases: ["Открой \(.applicationName)"], shortTitle: "Открыть ORBIT", systemImageName: "globe")
        AppShortcut(intent: OrbitOpenIntent(destination: .intelligence), phrases: ["Помощник \(.applicationName)"], shortTitle: "Intelligence", systemImageName: "sparkles")
        AppShortcut(intent: OrbitOpenIntent(destination: .security), phrases: ["Безопасность \(.applicationName)"], shortTitle: "Безопасность", systemImageName: "shield")
    }
}

struct OrbitQRImportButton: View {
    @Binding var text: String
    @State private var item: PhotosPickerItem?
    @State private var message = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PhotosPicker(selection: $item, matching: .images) {
                Label("Импорт QR из фотографии", systemImage: "qrcode.viewfinder")
            }
            if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.secondary) }
        }.task(id: item) {
            guard let item else { return }
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      data.count <= 20_000_000 else { throw OrbitProfile.Failure.tooLarge }
                let request = VNDetectBarcodesRequest()
                request.symbologies = [.qr]
                try VNImageRequestHandler(data: data).perform([request])
                let payloads = (request.results ?? []).compactMap(\.payloadStringValue)
                guard payloads.count == 1, let value = payloads.first,
                      value.utf8.count <= OrbitProfile.maxBytes else { throw OrbitProfile.Failure.invalid }
                if value.hasPrefix("https://") { _ = try OrbitSubscriptionRules.url(value) }
                else { _ = try OrbitProfile.entries(value) }
                guard !Task.isCancelled else { return }
                text = value; message = "QR распознан. Проверьте и подтвердите импорт."
            } catch { message = "QR не распознан или формат не поддерживается." }
            self.item = nil
        }
    }
}

struct OrbitQRShareView: View {
    let server: OrbitServer
    @State private var authorized = false
    @State private var message = ""
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "qrcode").font(.largeTitle)
                Text(server.name).font(.headline)
                Text("QR содержит адрес и секреты доступа. Любой, кто получит его, сможет использовать профиль.").font(.subheadline).multilineTextAlignment(.center)
                if authorized, let image = qr {
                    Image(uiImage: image).interpolation(.none).resizable().scaledToFit().frame(maxWidth: 250).padding(10).background(.white)
                    Text("Можно отсканировать с другого устройства.").font(.caption)
                } else {
                    Button("Показать после подтверждения личности") {
                        Task {
                            let context = LAContext()
                            do { authorized = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Разрешить показ секретов VPN-профиля") }
                            catch { message = "Не удалось подтвердить личность." }
                        }
                    }.buttonStyle(OrbitTapStyle())
                }
                if !message.isEmpty { Text(message).font(.caption) }
                if authorized && qr == nil { Text("Профиль слишком большой для QR.").font(.caption) }
            }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).orbitPage("Поделиться профилем")
                .onChange(of: scenePhase) { _, phase in if phase == .background { authorized = false } }
                .onDisappear { authorized = false }

        }.preferredColorScheme(.dark)
    }
    private var qr: UIImage? {
        guard server.link.utf8.count <= 1800 else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(server.link.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: image)
    }
}
struct OrbitHistoryEvent: Codable, Identifiable {
    var id = UUID()
    let date: Date
    let label: String
}
@MainActor final class OrbitSessionHistory: ObservableObject {
    @Published private(set) var events: [OrbitHistoryEvent] = []
    private let key = "orbit.history.events.v1"
    init() {
        if let data = UserDefaults.standard.data(forKey: key), let value = try? JSONDecoder().decode([OrbitHistoryEvent].self, from: data) {
            events = Array(value.suffix(100))
        }
    }
    func record(_ label: String) {
        guard UserDefaults.standard.bool(forKey: "orbit.history.enabled"), events.last?.label != label else { return }
        events.append(.init(date: Date(), label: label))
        events = Array(events.suffix(100))
        if let data = try? JSONEncoder().encode(events) { UserDefaults.standard.set(data, forKey: key) }
    }
    func clear() { events = []; UserDefaults.standard.removeObject(forKey: key) }
}
struct OrbitHistoryView: View {
    @ObservedObject var history: OrbitSessionHistory
    @AppStorage("orbit.history.enabled") private var enabled = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
              VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 6) { Image(systemName: "clock.arrow.circlepath").font(.system(size: 32, weight: .light)); Text(String(history.events.count)).font(.system(size: 38, weight: .light)); Text("События · локальная история").font(.caption).foregroundStyle(.secondary) }.frame(maxWidth: .infinity).padding(18).orbitPanel()
                Toggle("Вести локальную историю", isOn: $enabled).padding(12).orbitPanel()
                Text("Только изменения статуса VPN, замеченные приложением, и время. Без адресов, запросов, серверов и трафика. Выключено по умолчанию.").font(.caption)
                ForEach(history.events.reversed()) { event in
                    HStack(alignment: .top, spacing: 13) { Circle().fill(Color.purple.opacity(0.65)).frame(width: 7, height: 7).padding(.top, 6); VStack(alignment: .leading, spacing: 4) { Text(event.label); Text(event.date.formatted()).font(.caption).foregroundStyle(.secondary) }; Spacer() }.padding(.vertical, 6)
                }
                if history.events.isEmpty { Text("Пока нет событий").font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(24).orbitPanel() }
                Button(role: .destructive) { history.clear() } label: { Label("Очистить историю", systemImage: "trash").frame(maxWidth: .infinity).padding(12).orbitPanel() }.buttonStyle(OrbitTapStyle()).disabled(history.events.isEmpty)
              }.padding(18)
            }.orbitPage("История соединений")

        }.preferredColorScheme(.dark)
    }
}
