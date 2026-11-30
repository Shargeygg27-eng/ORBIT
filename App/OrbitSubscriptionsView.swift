import SwiftUI
import NetworkExtension

struct OrbitSubscriptionsView: View {
    @ObservedObject var store: ServerStore
    @ObservedObject var vpn: VPNController
    var initialURL = ""
    @State private var input = ""
    @State private var preview: OrbitSubscriptionPreview?
    @State private var message = ""
    @State private var remove: OrbitSubscriptionSource?
    @Environment(\.dismiss) private var dismiss
    private var offline: Bool { [.invalid, .disconnected].contains(vpn.status) }
    var body: some View {
        NavigationStack {
            List {
                Section("Новая подписка") {
                    SecureField("HTTPS-ссылка", text: $input).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Загрузить и проверить") { fetch(input, source: nil) }
                        .disabled(input.isEmpty || store.busy || !store.vaultAvailable)
                    Text("Ссылка и профили сохраняются в зашифрованном хранилище только после подтверждения. Перенаправления и частично неподдерживаемые списки отклоняются.").font(.caption)
                }
                if let p = preview {
                    Section("Предварительный просмотр") {
                        Text(p.source.title)
                        LabeledContent("Новых", value: String(p.diff.added))
                        LabeledContent("Удаляемых", value: String(p.diff.removed))
                        LabeledContent("Без изменений", value: String(p.diff.unchanged))
                        Button("Применить изменения") {
                            guard offline else { return }
                            do { try store.applySubscription(p); preview = nil; message = "Подписка сохранена." }
                            catch { message = "Не удалось применить изменения. Старые данные сохранены." }
                        }.disabled(!offline || store.busy)
                        Button("Отмена") { preview = nil }
                        if !offline { Text("Для изменения списка отключите VPN.").font(.caption) }
                    }
                }
                Section("Мои подписки") {
                    ForEach(store.subscriptions) { source in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(source.title).font(.headline)
                            Text("\(store.servers.filter { $0.subscription?.id == source.id }.count) серверов").font(.caption)
                            Text(source.updatedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption2)
                            HStack {
                                Button("Обновить") { fetch(source.url, source: source) }.buttonStyle(.borderless)
                                Spacer()
                                Button("Удалить", role: .destructive) { remove = source }.buttonStyle(.borderless).disabled(!offline)
                            }.disabled(store.busy)
                        }
                    }
                    if store.subscriptions.isEmpty { Text("Нет сохранённых подписок").foregroundStyle(.secondary) }
                }
                if store.busy { ProgressView() }
                if !message.isEmpty { Text(message).font(.caption) }
            }.navigationTitle("Подписки")
                .onAppear { if input.isEmpty && !initialURL.isEmpty { input = initialURL } }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Готово") { dismiss() } } }
                .alert("Удалить подписку и её серверы?", isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } })) {
                    Button("Отмена", role: .cancel) { remove = nil }
                    Button("Удалить", role: .destructive) {
                        if offline, let item = remove {
                            do { try store.removeSubscription(item.id) } catch { message = "Не удалось удалить подписку." }
                        }
                        remove = nil
                    }
                } message: { Text("Другие подписки, ручные профили и StealthSurf не изменяются.") }
        }.preferredColorScheme(.dark)
    }
    private func fetch(_ url: String, source: OrbitSubscriptionSource?) {
        preview = nil; message = ""
        Task {
            do {
                preview = try await store.previewSubscription(url: url, source: source)
                input = ""
            } catch { message = "Загрузка не удалась или формат не поддерживается. Старые данные сохранены." }
        }
    }
}
