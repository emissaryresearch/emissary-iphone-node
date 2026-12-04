// EMISSARY iPhone Node - screen. The phone works only while this app is open (iOS rule),
// so "Start worker" keeps the screen awake. Plug the phone in while it works.
import SwiftUI

@main
struct EmissaryNodeApp: App {
    @StateObject private var worker = WorkerService()
    // Mobile V4 (docs/mobile_v4/10_DESIGN_DECISIONS_FOR_BRIDGE.md D3): a separate state object,
    // never touching WorkerService/ModelStore above - "don't rewrite the research node."
    @StateObject private var perceptionState = PerceptionAppState()
    var body: some Scene {
        WindowGroup {
            RootTabs()
                .environmentObject(worker).environmentObject(worker.models)
                .environmentObject(perceptionState)
        }
    }
}

/// D3: "Tabs: Research Node | Perception | Talk | Status." Research Node is the EXISTING
/// ContentView below, completely unchanged and never gated behind V4 pairing (D4: this phone
/// stays the default web-research node regardless of perception/pairing state).
struct RootTabs: View {
    @EnvironmentObject var perceptionState: PerceptionAppState

    var body: some View {
        TabView {
            ContentView()
                .tabItem { Label("Research Node", systemImage: "antenna.radiowaves.left.and.right") }
            PerceptionSessionView(state: perceptionState)
                .tabItem { Label("Perception", systemImage: "eye") }
            TalkTabView(state: perceptionState)
                .tabItem { Label("Talk", systemImage: "mic") }
            PerceptionStatusView(state: perceptionState)
                .tabItem { Label("Status", systemImage: "gauge") }
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var worker: WorkerService
    @EnvironmentObject var models: ModelStore
    @State private var modelLink = ModelStore.defaultURL
    @State private var expectedSHA = ""
    @State private var downloading = false

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Status")) {
                    HStack {
                        Circle().fill(worker.busy ? Color.orange : (worker.running ? Color.green : Color.gray)).frame(width: 12, height: 12)
                        Text(worker.status)
                    }
                    Text("Pieces completed: \(worker.completed)").font(.footnote)
                    Button(worker.running ? "Stop worker" : "Start worker") { worker.running ? worker.stop() : worker.start() }
                        .disabled(worker.nodeId == nil || models.current == nil)
                    Text("Keep this app open and the phone plugged in while it works.").font(.footnote).foregroundColor(.secondary)
                }
                Section(header: Text("1 · Model (runs on this phone)")) {
                    if let m = models.current {
                        Text(m.name).bold()
                        Text("SHA-256 \(String(m.sha256.prefix(16)))…").font(.caption).foregroundColor(.secondary)
                        Button("Test on this phone (try airplane mode)") { Task { await worker.benchmark() } }
                        Button("Remove model", role: .destructive) { models.remove() }
                    }
                    Button("Use recommended model (Qwen2.5 1.5B)") { modelLink = ModelStore.defaultURL }
                    TextField("Model link (.gguf)", text: $modelLink).autocapitalization(.none).disableAutocorrection(true).font(.caption)
                    TextField("Expected SHA-256 (optional)", text: $expectedSHA).autocapitalization(.none).font(.caption)
                    Button(downloading ? "Downloading…" : "Download model") {
                        downloading = true
                        Task {
                            do { try await models.download(from: modelLink, expectedSHA256: expectedSHA) }
                            catch { worker.note("Model download failed: \(error.localizedDescription)") }
                            downloading = false
                        }
                    }.disabled(downloading)
                    if !models.progress.isEmpty { Text(models.progress).font(.footnote) }
                }
                Section(header: Text(Brand.connectHeader)) {
                    TextField("Supervisor address (https://...ts.net)", text: $worker.supervisorURL).autocapitalization(.none).disableAutocorrection(true)
                    TextField("Name for this phone", text: $worker.nodeName).autocapitalization(.none)
                    if let id = worker.nodeId {
                        Text("Registered as \(id)").font(.footnote)
                        Button("Forget registration", role: .destructive) { worker.forget() }
                    } else {
                        Button("Register with the Supervisor") { Task { await worker.register() } }
                    }
                    Text(Brand.approveHint).font(.footnote).foregroundColor(.secondary)
                }
                Section(header: Text("Activity")) {
                    ForEach(worker.log, id: \.self) { Text($0).font(.caption2) }
                }
            }
            .navigationTitle(Brand.title)
        }
        .navigationViewStyle(.stack)
    }
}
