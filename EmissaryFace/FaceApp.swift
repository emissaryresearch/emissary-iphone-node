// EMISSARY Face - a full-screen iPhone/iPad app that shows EMISSARY's face (web/face.html served by the Supervisor
// over Tailscale) and gives it native ears and voice: Apple speech recognition in, Apple voices out.
// The face page runs unchanged in Safari too; inside this app it detects `window.webkit.messageHandlers.emissary`.
// Nothing is recorded or stored on the device: speech is turned into text for one request at a time.
import SwiftUI
import WebKit
import AVFoundation
import Speech

enum FaceConfig {
    static let defaultSupervisor = "https://msi.tail21a0f7.ts.net"
    static let key = "supervisorURL"
    static var supervisor: String {
        get { UserDefaults.standard.string(forKey: key) ?? defaultSupervisor }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

@main
struct EmissaryFaceApp: App {
    var body: some Scene { WindowGroup { RootView() } }
}

struct RootView: View {
    @State private var showSettings = false
    @State private var address = FaceConfig.supervisor
    @State private var reloadToken = UUID()

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            FaceWebView(address: address, reloadToken: reloadToken).ignoresSafeArea()
            // invisible long-press corner opens settings, so nothing clutters the face
            Color.clear.frame(width: 70, height: 70).contentShape(Rectangle())
                .onLongPressGesture(minimumDuration: 1.2) { showSettings = true }
        }
        .statusBarHidden(true)
        .modifier(HideSystemOverlays())
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .sheet(isPresented: $showSettings) {
            NavigationView {
                Form {
                    Section(header: Text("Supervisor address (Tailscale must be on)")) {
                        TextField("https://...ts.net", text: $address)
                            .autocapitalization(.none).disableAutocorrection(true).keyboardType(.URL)
                    }
                    Section {
                        Button("Save and reload") { FaceConfig.supervisor = address; reloadToken = UUID(); showSettings = false }
                        Button("Reset to default") { address = FaceConfig.defaultSupervisor }
                    }
                    Section(footer: Text("Long-press the top-right corner to open this again.")) { EmptyView() }
                }
                .navigationTitle("EMISSARY Face")
            }
        }
    }
}

struct HideSystemOverlays: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) { content.persistentSystemOverlays(.hidden) } else { content }
    }
}

struct FaceWebView: UIViewRepresentable {
    let address: String
    let reloadToken: UUID

    func makeCoordinator() -> NativeBridge { NativeBridge() }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        cfg.userContentController.add(context.coordinator, name: "emissary")
        let web = WKWebView(frame: .zero, configuration: cfg)
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.isScrollEnabled = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.uiDelegate = context.coordinator
        context.coordinator.web = web
        load(web)
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        if context.coordinator.lastToken != reloadToken { context.coordinator.lastToken = reloadToken; load(web) }
    }

    private func load(_ web: WKWebView) {
        let base = address.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if let url = URL(string: base + "/face.html?app=1") { web.load(URLRequest(url: url)) }
    }
}

/// JS -> native: {cmd: "listen"} | {cmd: "stopListening"} | {cmd: "speak", text} | {cmd: "stopSpeaking"}
/// native -> JS: EMISSARY_NATIVE.heard(text) / .listenEnded(reason) / .speakStart() / .speakEnd()
final class NativeBridge: NSObject, WKScriptMessageHandler, WKUIDelegate, AVSpeechSynthesizerDelegate {
    weak var web: WKWebView?
    var lastToken: UUID?
    private let synth = AVSpeechSynthesizer()
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let audio = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var silenceTimer: Timer?
    private var bestText = ""

    override init() { super.init(); synth.delegate = self }

    // camera for the optional "eyes" (motion only, frames stay in the page)
    @available(iOS 15.0, *)
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) { decisionHandler(.grant) }

    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let cmd = body["cmd"] as? String else { return }
        switch cmd {
        case "listen": startListening()
        case "stopListening": finishListening(reason: "stopped")
        case "speak": speak(body["text"] as? String ?? "")
        case "stopSpeaking": synth.stopSpeaking(at: .immediate)
        default: break
        }
    }

    private func js(_ code: String) { DispatchQueue.main.async { self.web?.evaluateJavaScript(code, completionHandler: nil) } }
    private func quoted(_ s: String) -> String {
        let data = try? JSONSerialization.data(withJSONObject: [s])
        let arr = data.flatMap { String(data: $0, encoding: .utf8) } ?? "[\"\"]"
        return String(arr.dropFirst().dropLast())
    }

    // MARK: voice out
    private func speak(_ text: String) {
        guard !text.isEmpty else { js("window.EMISSARY_NATIVE && EMISSARY_NATIVE.speakEnd()"); return }
        try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
        try? AVAudioSession.sharedInstance().setActive(true)
        let u = AVSpeechUtterance(string: String(text.prefix(1500)))
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "en-US" }
        var best: AVSpeechSynthesisVoice? = nil
        if #available(iOS 16.0, *) { best = voices.first(where: { $0.quality == .premium }) }
        u.voice = best ?? voices.first(where: { $0.quality == .enhanced }) ?? AVSpeechSynthesisVoice(language: "en-US")
        synth.stopSpeaking(at: .immediate)
        synth.speak(u)
    }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart u: AVSpeechUtterance) { js("window.EMISSARY_NATIVE && EMISSARY_NATIVE.speakStart()") }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { js("window.EMISSARY_NATIVE && EMISSARY_NATIVE.speakEnd()") }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) { js("window.EMISSARY_NATIVE && EMISSARY_NATIVE.speakEnd()") }

    // MARK: ears in
    private func startListening() {
        SFSpeechRecognizer.requestAuthorization { status in
            guard status == .authorized else { self.js("window.EMISSARY_NATIVE && EMISSARY_NATIVE.listenEnded('speech recognition not allowed')"); return }
            AVAudioSession.sharedInstance().requestRecordPermission { ok in
                guard ok else { self.js("window.EMISSARY_NATIVE && EMISSARY_NATIVE.listenEnded('microphone not allowed')"); return }
                DispatchQueue.main.async { self.beginRecognition() }
            }
        }
    }

    private func beginRecognition() {
        guard task == nil, let recognizer = recognizer, recognizer.isAvailable else {
            js("window.EMISSARY_NATIVE && EMISSARY_NATIVE.listenEnded('speech recognition unavailable')"); return
        }
        synth.stopSpeaking(at: .immediate)
        bestText = ""
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch { js("window.EMISSARY_NATIVE && EMISSARY_NATIVE.listenEnded('audio busy')"); return }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }   // stays on the phone
        request = req
        let input = audio.inputNode
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buf, _ in req.append(buf) }
        audio.prepare()
        do { try audio.start() } catch { finishListening(reason: "mic failed"); return }
        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            guard let self = self else { return }
            if let r = result {
                self.bestText = r.bestTranscription.formattedString
                self.armSilence()                       // finish 1.2 s after the speaker stops
                if r.isFinal { self.finishListening(reason: "final") }
            } else if error != nil { self.finishListening(reason: "error") }
        }
        armSilence(first: true)
    }

    private func armSilence(first: Bool = false) {
        DispatchQueue.main.async {
            self.silenceTimer?.invalidate()
            self.silenceTimer = Timer.scheduledTimer(withTimeInterval: first ? 7.0 : 1.2, repeats: false) { [weak self] _ in
                self?.finishListening(reason: "silence")
            }
        }
    }

    private func finishListening(reason: String) {
        DispatchQueue.main.async {
            guard self.task != nil || self.request != nil else { return }
            self.silenceTimer?.invalidate(); self.silenceTimer = nil
            self.audio.stop(); self.audio.inputNode.removeTap(onBus: 0)
            self.request?.endAudio(); self.task?.cancel()
            self.request = nil; self.task = nil
            let text = self.bestText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { self.js("window.EMISSARY_NATIVE && EMISSARY_NATIVE.heard(\(self.quoted(text)))") }
            else { self.js("window.EMISSARY_NATIVE && EMISSARY_NATIVE.listenEnded(\(self.quoted(reason)))") }
        }
    }
}
