import AVFoundation
import PhotosUI
import SwiftUI
import UserNotifications

/// Pairing with Nyxlight on the Mac, throwing things there, and its timers.
struct MacScreen: View {
    let shelf: Shelf
    @State private var link: MacLink?
    @State private var isScanning = false
    @State private var isSure = false
    @State private var note: String?
    @State private var text = ""
    @State private var photo: PhotosPickerItem?
    @State private var clocks: [LinkTalk.Clock] = []
    @State private var rings = UserDefaults.standard.bool(forKey: "ringsHere")

    var body: some View {
        Form {
            if let note { Text(note).foregroundStyle(.secondary) }
            if link == nil {
                Section {
                    Button("Scan the code", systemImage: "qrcode.viewfinder") { isScanning = true }
                } footer: { Text("On your Mac: Nyxlight → Settings → iPhone keyboard → Pair an iPhone.") }
            } else {
                Section("Throw to Mac") {
                    TextField("A text or a link", text: $text, axis: .vertical)
                    Button("Throw it", systemImage: "paperplane") { give(LinkTalk.Ask(.text, text: text)) { text = "" } }.disabled(text.isEmpty)
                    PhotosPicker("Choose a photo", selection: $photo, matching: .images)
                }
                Section {
                    ForEach(clocks) { clock in
                        HStack {
                            Text(clock.label.isEmpty ? "\(max(1, clock.seconds / 60)) min" : clock.label)
                            Spacer()
                            Text(timerInterval: Date.now ... max(Date.now, clock.ends)).monospacedDigit()
                        }
                        .swipeActions { Button("Stop", role: .destructive) { give(LinkTalk.Ask(.stop, id: clock.id)) {} } }
                    }
                    if clocks.isEmpty { Text("Nothing is running").foregroundStyle(.secondary) }
                    Toggle("Ring on this iPhone too", isOn: $rings)
                } header: { Text("Timers on the Mac") } footer: { Text("A timer rings here if it was running the last time this app was open.") }
                Section {
                    Button(isSure ? "Really forget this Mac?" : "Forget this Mac", role: .destructive) {
                        if isSure { MacLink.forget(shelf.group); link = nil; clocks = []; schedule() }
                        isSure.toggle()
                    }
                }
            }
        }
        .navigationTitle("Mac")
        .onAppear { link = MacLink.load(shelf.group).map(MacLink.init) }
        .sheet(isPresented: $isScanning) { Scanner { found($0) }.ignoresSafeArea() }
        .onChange(of: photo) { _, new in
            guard let new else { return }
            photo = nil
            note = "Throwing the photo…"
            Task {
                guard let data = try? await new.loadTransferable(type: Data.self), let small = await Task.detached(operation: { MacLink.shrink(data) }).value else { note = "That photo can’t be thrown."; return }
                give(LinkTalk.Ask(.photo, photo: small)) {}
            }
        }
        .onChange(of: rings) { _, new in
            UserDefaults.standard.set(new, forKey: "ringsHere")
            Task {
                if new, (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) != true { rings = false; note = "Allow notifications for this app in Settings first." }
                schedule()
            }
        }
        .task(id: link.map(ObjectIdentifier.init)) { await watch() }
    }

    private func found(_ code: String) {
        isScanning = false
        guard let new = MacLink.read(code) else { note = "That isn’t the code from Nyxlight."; return }
        if let problem = MacLink.save(new, shelf.group) { note = "This iPhone couldn’t keep the key (\(problem))."; return }
        link = MacLink(new)
        note = "Paired. The Mac button on the keyboard has your clipboard now."
    }

    private func give(_ ask: LinkTalk.Ask, then done: @escaping () -> Void) {
        guard let link else { return }
        Task {
            do { try await link.give(ask); note = ask.kind == .stop ? nil : "On its way to your Mac"; done() } catch { note = (error as? MacLink.Trouble ?? .unreachable).words }
        }
    }

    private func watch() async {
        guard let link else { return }
        var since = 0
        while !Task.isCancelled {
            do {
                let news = try await link.look(at: LinkTalk.state, since: since, wait: since == 0 ? 0 : 20)
                since = max(1, news.seq)
                if let box = news.boxes.last(where: { $0.id == LinkTalk.timers }) {
                    clocks = ((try? JSONDecoder().decode([LinkTalk.Clock].self, from: box.data)) ?? []).filter { $0.ends > Date() }
                    schedule()
                }
            } catch {
                guard !Task.isCancelled else { return }
                note = (error as? MacLink.Trouble ?? .unreachable).words
                if case .notPaired? = error as? MacLink.Trouble { return }
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    /// The notifications are always exactly the timers that were last seen.
    private func schedule() {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard rings else { return }
        for clock in clocks where clock.ends.timeIntervalSinceNow > 1 {
            let what = UNMutableNotificationContent()
            what.title = clock.label.isEmpty ? "Time’s up" : clock.label
            what.body = "Your timer from the Mac is done."
            what.sound = .default
            center.add(UNNotificationRequest(identifier: clock.id, content: what, trigger: UNTimeIntervalNotificationTrigger(timeInterval: clock.ends.timeIntervalSinceNow, repeats: false)))
        }
    }
}

/// The camera, until it sees a QR code.
private struct Scanner: UIViewControllerRepresentable {
    let found: (String) -> Void

    func makeUIViewController(context: Context) -> Camera { Camera(found) }
    func updateUIViewController(_ camera: Camera, context: Context) {}

    final class Camera: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        private let found: (String) -> Void
        private let session = AVCaptureSession()
        private let queue = DispatchQueue(label: "camera")
        private var layer: AVCaptureVideoPreviewLayer?
        private var isDone = false

        init(_ found: @escaping (String) -> Void) { self.found = found; super.init(nibName: nil, bundle: nil) }
        required init?(coder: NSCoder) { fatalError("Made in code only") }

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .black
            Task { @MainActor in
                guard await AVCaptureDevice.requestAccess(for: .video), let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else { return explain() }
                let output = AVCaptureMetadataOutput()
                session.addInput(input)
                guard session.canAddOutput(output) else { return explain() }
                session.addOutput(output)
                output.setMetadataObjectsDelegate(self, queue: .main)
                output.metadataObjectTypes = [.qr]
                let layer = AVCaptureVideoPreviewLayer(session: session)
                layer.videoGravity = .resizeAspectFill
                layer.frame = view.bounds
                view.layer.addSublayer(layer)
                self.layer = layer
                queue.async { [session] in session.startRunning() }
            }
        }

        private func explain() {
            let label = UILabel(frame: view.bounds.insetBy(dx: 30, dy: 0))
            label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            label.text = "The camera is off for this app. Turn it on in Settings to scan the code."
            label.textColor = .white
            label.textAlignment = .center
            label.numberOfLines = 0
            view.addSubview(label)
        }

        override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); layer?.frame = view.bounds }
        override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); queue.async { [session] in session.stopRunning() } }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard !isDone, let code = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue else { return }
            isDone = true
            found(code)
        }
    }
}
