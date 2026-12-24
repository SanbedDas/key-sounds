import SwiftUI
import AVFoundation
import ServiceManagement

// Listens for key presses only to time the sounds: reads the key's position code, never the character; nothing is kept or sent.
final class Keys {
    var tap: CFMachPort?, held = Set<Int>()
    let hit: (Int, Bool) -> Void
    init(_ hit: @escaping (Int, Bool) -> Void) { self.hit = hit }

    func start() -> Bool {
        if tap != nil { return true }
        guard CGPreflightListenEventAccess() else { return false }
        let mask = [CGEventType.keyDown, .keyUp, .flagsChanged].reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly, eventsOfInterest: mask, callback: { _, type, e, me in
            Unmanaged<Keys>.fromOpaque(me!).takeUnretainedValue().got(type, e)
            return Unmanaged.passUnretained(e)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else { return false }
        let src = CFMachPortCreateRunLoopSource(nil, tap, 0)
        let t = Thread { CFRunLoopAddSource(CFRunLoopGetCurrent(), src, .commonModes); CFRunLoopRun() }
        t.qualityOfService = .userInteractive; t.start()
        return true
    }
    func enable(_ on: Bool) { if let tap { CGEvent.tapEnable(tap: tap, enable: on) } }

    private func got(_ type: CGEventType, _ e: CGEvent) {
        let code = Int(e.getIntegerValueField(.keyboardEventKeycode))
        switch type {
        case .keyDown: if e.getIntegerValueField(.keyboardEventAutorepeat) == 0 { hit(code, true) }
        case .keyUp: hit(code, false)
        case .flagsChanged:
            if code == 57 { hit(code, true); return }   // Caps Lock reports once per press
            if held.remove(code) != nil { hit(code, false) } else { held.insert(code); hit(code, true) }
            if e.flags.intersection([.maskShift, .maskControl, .maskAlternate, .maskCommand, .maskSecondaryFn]).isEmpty { held = [] }
        case .tapDisabledByTimeout: enable(true)
        default: break
        }
    }
}

final class Model: ObservableObject {
    static let shared = Model()
    let d = UserDefaults.standard, player = Player()
    lazy var keys = Keys { [weak self] c, down in guard let self, down || self.up else { return }; self.player.hit(c, down: down) }
    @Published var on: Bool { didSet { d.set(on, forKey: "on"); keys.enable(on) } }
    @Published var set: SoundSet { didSet { d.set(set.id, forKey: "set"); reload() } }
    @Published var volume: Double { didSet { d.set(volume, forKey: "volume"); player.volume(volume) } }
    @Published var pitch: Double { didSet { d.set(pitch, forKey: "pitch") } }
    @Published var up: Bool { didSet { d.set(up, forKey: "up") } }
    @Published var bell: Bool { didSet { d.set(bell, forKey: "bell"); reload() } }
    @Published var allowed = false
    @Published var login = SMAppService.mainApp.status == .enabled

    init() {
        d.register(defaults: ["on": true, "set": "thock", "volume": 0.7, "pitch": 1.0, "up": true, "bell": true])
        on = d.bool(forKey: "on"); set = .find(d.string(forKey: "set")!)
        volume = d.double(forKey: "volume"); pitch = d.double(forKey: "pitch"); up = d.bool(forKey: "up"); bell = d.bool(forKey: "bell")
        player.volume(volume); reload()
    }
    func reload() { player.load(set, pitch: pitch, bell: bell) }
    func listen() {
        allowed = keys.start()
        if allowed { keys.enable(on) } else { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.listen() } }
    }
    var previews = 0
    func preview() {
        previews += 1; let id = previews   // a new preview cuts off the last one
        for (i, c) in [0, 1, 2, 3, 49, 5, 4, 36].enumerated() {
            let t = 0.05 + Double(i) * 0.13
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { if id == self.previews { self.player.hit(c, down: true) } }
            if up { DispatchQueue.main.asyncAfter(deadline: .now() + t + 0.07) { if id == self.previews { self.player.hit(c, down: false) } } }
        }
    }
    func setLogin(_ v: Bool) {
        do { if v { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { NSLog("Key Sounds: login item: \(error)") }
        login = SMAppService.mainApp.status == .enabled
    }
    func relaunch() {
        let c = NSWorkspace.OpenConfiguration(); c.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: c) { _, _ in DispatchQueue.main.async { NSApp.terminate(nil) } }
    }
}

struct Panel: View {
    @ObservedObject var m = Model.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Text("Key Sounds").font(.headline); Spacer(); Toggle("Key Sounds", isOn: $m.on).labelsHidden().toggleStyle(.switch) }
            if !m.allowed {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Turn on Key Sounds under Input Monitoring so it can hear when you press a key.").font(.callout).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Open Settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!) }
                        Button("Restart App") { m.relaunch() }
                    }
                }
            }
            VStack(spacing: 2) {
                ForEach(SoundSet.all) { s in
                    Button { m.set = s; m.preview() } label: {
                        HStack {
                            Image(systemName: "checkmark").fontWeight(.semibold).opacity(m.set == s ? 1 : 0)
                            Text(s.name)
                            Spacer()
                            Text(s.note).font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 5).contentShape(Rectangle())
                        .background(m.set == s ? Color.primary.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 7))
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal, -10)
            Grid(alignment: .leading, verticalSpacing: 10) {
                GridRow { Text("Volume"); Slider(value: $m.volume, in: 0...1) }
                GridRow {
                    Text("Tone")
                    Slider(value: $m.pitch, in: 0.7...1.3) { Text("Tone") } minimumValueLabel: { Text("Deep").font(.caption) } maximumValueLabel: { Text("Bright").font(.caption) } onEditingChanged: { if !$0 { m.reload(); m.preview() } }.labelsHidden()
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Sound on key release", isOn: $m.up)
                if m.set.hasBell { Toggle("Bell on Return", isOn: $m.bell) }
                Toggle("Open at login", isOn: Binding(get: { m.login }, set: { m.setLogin($0) }))
            }
            HStack { Spacer(); Button("Quit") { NSApp.terminate(nil) } }
        }.padding(16).frame(width: 310)
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ n: Notification) {
        let me = NSRunningApplication.current
        for a in NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier!) where a != me { a.terminate() }
        if !CGPreflightListenEventAccess() { CGRequestListenEventAccess() }
        Model.shared.listen()
    }
}

struct KeySoundsApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    @ObservedObject var m = Model.shared
    var body: some Scene {
        MenuBarExtra("Key Sounds", systemImage: m.on ? "keyboard.fill" : "keyboard") { Panel() }.menuBarExtraStyle(.window)
    }
}

@main struct Main {
    static func main() {
        let a = CommandLine.arguments
        if let i = a.firstIndex(of: "--render") { renderAll(a[i + 1]) }        // write every sound as a WAV
        else if a.contains("--audio-test") { audioTest() }                     // play silently on the real output
        else if let i = a.firstIndex(of: "--shot") { MainActor.assumeIsolated { shot(a[i + 1]) } }   // picture of the panel
        else { KeySoundsApp.main() }
    }
    static func renderAll(_ dir: String) {
        let f = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1)!
        for s in SoundSet.all { for k in KeyKind.allCases { for d in [true, false] {
            let x = render(s, k, down: d, variant: 0, take: 0, pitch: 1, bell: true)
            let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(x.count))!; b.frameLength = b.frameCapacity
            for i in x.indices { b.floatChannelData![0][i] = x[i] }
            try! AVAudioFile(forWriting: URL(fileURLWithPath: "\(dir)/\(s.id)-\(k)-\(d ? "down" : "up").wav"), settings: f.settings).write(from: b)
        } } }
    }
    // Types quietly, measures what comes out, and does it again after a stop and after a real 30 s pause.
    static func audioTest() {
        let p = Player(); var peak: Float = 0, ok = true
        p.volume(0.1); p.load(.find("thock"), pitch: 1, bell: true)
        for (name, before) in [("first", {}), ("after a stop", { p.q.sync { p.stop() } }), ("after a pause", { sleep(37) })] as [(String, () -> Void)] {
            before(); let paused = p.q.sync { p.engine == nil }, t = Date()
            p.hit(0, down: true); p.q.sync {}
            let ms = Int(Date().timeIntervalSince(t) * 1000)
            p.q.sync { p.engine!.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { b, _ in
                for c in 0..<Int(b.format.channelCount) { for i in 0..<Int(b.frameLength) { peak = max(peak, abs(b.floatChannelData![c][i])) } } } }
            usleep(200000); peak = 0
            for i in 0..<8 { p.hit(i, down: true); usleep(60000) }
            p.q.sync {}; usleep(200000)
            print(name, "- was closed:", paused, "- opened in", ms, "ms - loudest sample", peak); ok = ok && paused && peak > 0.001
        }
        print(ok ? "all played" : "FAILED"); exit(ok ? 0 : 1)
    }
    @MainActor static func shot(_ path: String) {
        _ = NSApplication.shared
        let v = NSHostingView(rootView: Panel().background(Color(nsColor: .windowBackgroundColor))); v.frame.size = v.fittingSize
        let w = NSWindow(contentRect: v.frame, styleMask: .borderless, backing: .buffered, defer: false); w.contentView = v
        RunLoop.main.run(until: Date() + 0.5)
        let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r)
        try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }
}
