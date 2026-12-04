import SwiftUI

/// D3: "Tabs: Research Node | Perception | Talk | Status." The Research Node tab is the
/// EXISTING ContentView (see App.swift), completely unaffected by any of this - D4: "the
/// iPhone 15 stays the default web-research node; perception is an extra job, not a
/// replacement," so Research Node must never be gated behind V4 pairing. These three tabs ARE
/// gated behind pairing (a device must be paired, per D6, before perception/talk make sense).
struct PerceptionPairingGate<Content: View>: View {
    @ObservedObject var state: PerceptionAppState
    @ViewBuilder var content: () -> Content

    var body: some View {
        if state.pairingSession.phase == .idle || state.pairingSession.phase == .pairing {
            PerceptionPairingView(state: state)
        } else {
            content()
        }
    }
}

struct PerceptionPairingView: View {
    @ObservedObject var state: PerceptionAppState
    @State private var code: String = ""
    @State private var isSubmitting = false

    var body: some View {
        VStack(spacing: 16) {
            Text("Mobile V4 Perception").font(.title2).bold()
            Text("Enter the 6-digit code shown on the Supervisor dashboard to enable Perception and Talk on this phone.")
                .font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center).padding(.horizontal)
            TextField("000000", text: $code)
                .keyboardType(.numberPad).textFieldStyle(.roundedBorder).frame(width: 160)
                .multilineTextAlignment(.center).font(.system(size: 28, weight: .semibold, design: .monospaced))
            if let error = state.pairingSession.lastError {
                Text(error).font(.footnote).foregroundColor(.red)
            }
            Button(isSubmitting ? "Pairing..." : "Pair this iPhone") {
                isSubmitting = true
                state.pairingSession.claim(code: code, deviceName: UIDevice.current.name) { _ in isSubmitting = false }
            }
            .buttonStyle(.borderedProminent)
            .disabled(code.count != 6 || isSubmitting)
        }
        .padding()
    }
}

struct PerceptionSessionView: View {
    @ObservedObject var state: PerceptionAppState

    var isActive: Bool { state.pairingSession.phase == .active }

    var body: some View {
        PerceptionPairingGate(state: state) {
            NavigationView {
                VStack(spacing: 20) {
                    Image(systemName: isActive ? "eye.fill" : "eye.slash")
                        .font(.system(size: 56)).foregroundColor(isActive ? .green : .secondary)
                    Text(isActive ? "Perception session active" : "Perception is stopped").font(.headline)
                    Text("While active, this phone reports reduced research capacity, and the Supervisor overflows research to other devices (D4).")
                        .font(.footnote).foregroundColor(.secondary).multilineTextAlignment(.center).padding(.horizontal)
                    Button(isActive ? "Stop" : "Start") {
                        if isActive {
                            state.pairingSession.pause()
                            state.setPerceptionSessionActive(false)
                        } else {
                            state.pairingSession.start()
                            state.setPerceptionSessionActive(true)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .navigationTitle("Perception")
            }
        }
    }
}

struct TalkTabView: View {
    @ObservedObject var state: PerceptionAppState
    @State private var isHolding = false
    @State private var replyText: String = ""

    var body: some View {
        PerceptionPairingGate(state: state) {
            NavigationView {
                VStack(spacing: 24) {
                    Text(replyText.isEmpty ? "Hold the button and speak to EMISSARY." : replyText)
                        .font(.body).multilineTextAlignment(.center).padding()
                    Spacer()
                    Circle()
                        .fill(isHolding ? Color.red : Color.blue)
                        .frame(width: 96, height: 96)
                        .overlay(Image(systemName: "mic.fill").foregroundColor(.white).font(.system(size: 32)))
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { _ in isHolding = true }
                                .onEnded { _ in isHolding = false }
                        )
                    Text(isHolding ? "Listening..." : "Hold to talk").font(.caption).foregroundColor(.secondary)
                }
                .padding()
                .navigationTitle("Talk")
            }
        }
    }
}

struct PerceptionStatusView: View {
    @ObservedObject var state: PerceptionAppState

    var body: some View {
        NavigationView {
            List {
                Section("Mobile V4 connection") {
                    LabeledContent("Pairing", value: state.pairingSession.phase.rawValue)
                    LabeledContent("Active path", value: state.activeTransportPath.rawValue)
                    LabeledContent("Governor", value: state.governorState.rawValue)
                }
                Section("Sensors") {
                    ForEach(SensorKind.allCases, id: \.self) { kind in
                        LabeledContent(kind.rawValue.capitalized, value: state.sensorStates[kind]?.rawValue ?? "unavailable")
                    }
                }
                if state.pairingSession.phase != .idle {
                    Section {
                        Button("Stop", role: .destructive) { state.pairingSession.stop() }
                    }
                }
            }
            .navigationTitle("Status")
            .onAppear { state.refreshSensorStates() }
        }
    }
}
