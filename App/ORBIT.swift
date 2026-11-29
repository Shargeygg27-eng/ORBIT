import SwiftUI
import NetworkExtension

@main struct OrbitApp: App {
    var body: some Scene { WindowGroup { Dashboard() } }
}
struct Dashboard: View {
    @State private var link = ""
    @StateObject private var store = ServerStore()
    @StateObject private var metrics = NetworkMetrics()
    @StateObject private var vpn = VPNController()
    @State private var showImport = false
    var body: some View {
        ZStack {
            Color(red: 0.02, green: 0.03, blue: 0.07).ignoresSafeArea()
            ScrollView { VStack(spacing: 18) {
                HStack { Text("O R B I T").font(.title2.bold()); Spacer(); Image(systemName: "shield.lefthalf.filled") }
                Text("PRIVATE NETWORK").font(.caption.monospaced()).foregroundStyle(.cyan)
                OrbitGlobe(connected: vpn.status == .connected)
                    .frame(height: 270)
                    .background(RadialGradient(colors: [.blue.opacity(0.18), .clear], center: .center, startRadius: 10, endRadius: 150))
                    .accessibilityLabel("Interactive orbital globe")
                Text(vpn.label).font(.system(size: 30, weight: .light, design: .monospaced))
                Text(vpn.errorMessage).font(.caption).foregroundStyle(.secondary)
                Button { Task { await vpn.toggle(link: store.link) } } label: { Label(vpn.status == .connected || vpn.status == .connecting ? "DISCONNECT" : "CONNECT", systemImage: "power").font(.headline).frame(maxWidth: .infinity).padding(18).background(.blue, in: RoundedRectangle(cornerRadius: 22)) }
                Button { showImport = true } label: { HStack { Image(systemName: "plus.circle"); Text(store.servers.first { $0.id == store.selected }?.name ?? "Import server"); Spacer(); Image(systemName: "chevron.right") }.padding().background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18)) }
                HStack { metric("IP", metrics.ip); metric("HTTP RTT", metrics.latency); metric("DOWNLOAD", metrics.speed) }
                Button(metrics.busy ? "Testing…" : "Test connection (5 MB)") { Task { await metrics.measure() } }.disabled(metrics.busy || vpn.status != .connected)
                Text(metrics.message).font(.caption)
                Spacer(minLength: 0)
            }.padding(24).foregroundStyle(.white) }
        }.task { try? await vpn.load() }.preferredColorScheme(.dark).sheet(isPresented: $showImport) { NavigationStack { Form { TextEditor(text: $link).frame(minHeight: 100).textInputAutocapitalization(.never).autocorrectionDisabled(); Button("Import links or HTTPS subscription") { Task { await store.add(link) } }.disabled(store.busy); Text(store.message); ForEach(store.servers) { server in Button { store.selected = server.id } label: { HStack { Text(server.name); Spacer(); if store.selected == server.id { Image(systemName: "checkmark") } } } } }.navigationTitle("Import").toolbar { Button("Done") { showImport = false } } } }
    }
    func metric(_ name: String, _ value: String) -> some View { VStack(spacing: 8) { Text(name).font(.caption2).foregroundStyle(.secondary); Text(value).font(.caption.monospaced()).lineLimit(2).minimumScaleFactor(0.6) }.frame(maxWidth: .infinity).padding(.vertical, 16).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16)) }
}
