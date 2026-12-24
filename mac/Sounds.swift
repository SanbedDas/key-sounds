import AVFoundation

let sr = 48000.0

// The sounds themselves are made in Rust (src/lib.rs), shared with the Windows and Ubuntu app.
struct SoundSet: Identifiable, Equatable {
    let n: Int, id: String, name: String, note: String, hasBell: Bool
    static let all = (0..<ks_count()).map { n in
        func text(_ i: Int) -> String { var l = 0; let p = ks_text(n, i, &l)!; return String(decoding: UnsafeBufferPointer(start: p, count: l), as: UTF8.self) }
        return SoundSet(n: n, id: text(0), name: text(1), note: text(2), hasBell: ks_bell(n))
    }
    static func find(_ id: String) -> SoundSet { all.first { $0.id == id } ?? all.first { $0.id == "thock" }! }
}

enum KeyKind: Int, CaseIterable {   // same order as Kind in src/lib.rs
    case normal, space, ret, del, mod
    init(_ code: Int) {
        switch code {
        case 49: self = .space
        case 36, 76: self = .ret
        case 51, 117: self = .del
        case 54...63: self = .mod
        default: self = .normal
        }
    }
}

func render(_ set: SoundSet, _ kind: KeyKind, down: Bool, variant: Int, take: Int, pitch: Double, bell: Bool) -> [Float] {
    [Float](unsafeUninitializedCapacity: Int(sr * 2)) { b, n in n = ks_render(set.n, kind.rawValue, down, variant, take, pitch, bell, b.baseAddress, b.count) }
}

final class Player {
    let q = DispatchQueue(label: "keysounds.audio", qos: .userInteractive)
    let fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1)!
    var engine: AVAudioEngine?, voices: [AVAudioPlayerNode] = [], next = 0, last = Date.distantPast, bank: [String: AVAudioPCMBuffer] = [:], level: Float = 0
    let variants = 10, takes = 3, idle = 30.0

    init() {
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: nil) { [weak self] n in
            let changed = n.object as? AVAudioEngine
            self?.q.async { if let self, changed === self.engine { self.stop() } }   // output changed (headphones): the next key opens the new one
        }
    }

    func load(_ set: SoundSet, pitch: Double, bell: Bool) {
        q.async { [self] in
            var new: [String: AVAudioPCMBuffer] = [:]
            for k in KeyKind.allCases { for d in [true, false] { for v in 0..<(k == .normal ? variants : 1) { for t in 0..<takes {
                let x = render(set, k, down: d, variant: v, take: t, pitch: pitch, bell: bell)
                let b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(x.count))!
                b.frameLength = b.frameCapacity
                x.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: x.count) }
                new["\(k)\(d)\(v)\(t)"] = b
            } } } }
            bank = new
        }
    }

    func volume(_ v: Double) { q.async { self.level = Float(v * v); self.engine?.mainMixerNode.outputVolume = self.level } }

    func hit(_ code: Int, down: Bool) {
        q.async { [self] in
            let k = KeyKind(code), v = k == .normal ? code % variants : 0
            guard let b = bank["\(k)\(down)\(v)\(Int.random(in: 0..<takes))"], start() else { return }
            let n = voices[next]; next = (next + 1) % voices.count
            n.volume = Float.random(in: 0.82...1)
            n.scheduleBuffer(b, at: nil, options: .interrupts)
            last = Date()
        }
    }

    // The engine goes away after 30 s without typing, so it never keeps the Mac awake. Each start makes a new one:
    // an engine that is stopped and started again runs but plays silence.
    private func start() -> Bool {
        if engine?.isRunning == true { return true }
        stop()
        let e = AVAudioEngine()
        for _ in 0..<20 { let v = AVAudioPlayerNode(); e.attach(v); e.connect(v, to: e.mainMixerNode, format: fmt); voices.append(v) }
        e.mainMixerNode.outputVolume = level
        var frames: UInt32 = 128
        if let u = e.outputNode.audioUnit { AudioUnitSetProperty(u, kAudioDevicePropertyBufferFrameSize, kAudioUnitScope_Global, 0, &frames, 4) }
        do { try e.start() } catch { NSLog("Key Sounds: audio did not start: \(error)"); return false }
        voices.forEach { $0.play() }
        engine = e; last = Date(); checkIdle(e)
        return true
    }
    func stop() { engine?.stop(); engine = nil; voices = []; next = 0 }
    private func checkIdle(_ e: AVAudioEngine) {
        q.asyncAfter(deadline: .now() + 5) { [self] in
            guard engine === e else { return }
            if Date().timeIntervalSince(last) > idle { stop() } else { checkIdle(e) }
        }
    }
}
