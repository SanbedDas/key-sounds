import AVFoundation

let sr = 48000.0

enum SoundSet: String, CaseIterable, Identifiable {
    case mechanical, clacky, spring, linear, creamy, thock, dome, laptop, typewriter, electric
    var id: String { rawValue }
    var info: (name: String, note: String, gain: Double) {
        switch self {
        case .mechanical: ("Mechanical", "Crisp and clicky", 0.75)
        case .clacky: ("Clacky", "Bright and sharp", 0.75)
        case .spring: ("Buckling Spring", "Loud, with a ping", 0.9)
        case .linear: ("Linear", "Smooth, no click", 0.85)
        case .creamy: ("Creamy", "Round and poppy", 0.8)
        case .thock: ("Thocky", "Deep and soft", 0.95)
        case .dome: ("Soft Dome", "Quiet and cushioned", 0.85)
        case .laptop: ("Low Profile", "Short and light", 0.8)
        case .typewriter: ("Typewriter", "Metal strike", 0.75)
        case .electric: ("Electric Typewriter", "Fast thunk", 0.75)
        }
    }
    var hasBell: Bool { self == .typewriter || self == .electric }
}

enum KeyKind: String, CaseIterable {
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

struct RNG {
    var s: UInt64
    mutating func next() -> Double {   // 0..<1, splitmix64
        s &+= 0x9E3779B97F4A7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return Double((z ^ (z >> 31)) >> 11) / 9007199254740992
    }
    mutating func pm(_ r: Double) -> Double { 1 + r * (2 * next() - 1) }
}

// Sounds are made here, not recorded: filtered noise bursts (impacts) plus decaying resonances (case, plate, metal).
struct Synth {
    var b: [Double], g: RNG, p: Double
    init(_ seconds: Double, seed: UInt64, pitch: Double) { b = Array(repeating: 0, count: Int(seconds * sr)); g = RNG(s: seed); p = pitch }

    mutating func noise(_ t: Double, _ lo: Double, _ hi: Double, _ ms: Double, _ a: Double, rise: Double = 0.2) {
        let n = Int(ms * 7 * sr / 1000), i0 = Int(t * sr)
        let kl = 1 - exp(-2 * .pi * lo * p / sr), kh = 1 - exp(-2 * .pi * min(hi * p, 20000) / sr)
        var l1 = 0.0, l2 = 0.0, h1 = 0.0, h2 = 0.0, x = [Double](repeating: 0, count: n), peak = 1e-9
        for i in 0..<n {
            l1 += kh * (2 * g.next() - 1 - l1); l2 += kh * (l1 - l2)
            h1 += kl * (l2 - h1); let y = l2 - h1; h2 += kl * (y - h2)
            let ti = Double(i) / sr * 1000
            x[i] = (y - h2) * (1 - exp(-ti / rise)) * exp(-ti / ms); peak = max(peak, abs(x[i]))
        }
        let amp = a * g.pm(0.12) / peak
        for i in 0..<n where i0 + i < b.count { b[i0 + i] += x[i] * amp }
    }

    mutating func modes(_ t: Double, _ m: [(f: Double, ms: Double, a: Double)], rise: Double = 0.3) {
        let i0 = Int(t * sr)
        for q in m {
            let w = 2 * .pi * q.f * p * g.pm(0.012) / sr, a = q.a * g.pm(0.12), n = min(Int(q.ms * 7 * sr / 1000), b.count - i0)
            for i in 0..<max(n, 0) {
                let ti = Double(i) / sr * 1000
                b[i0 + i] += a * (1 - exp(-ti / rise)) * exp(-ti / q.ms) * sin(w * Double(i))
            }
        }
    }

    mutating func room(_ amount: Double) {   // a few early reflections off the desk
        let dry = b, k = 1 - exp(-2 * .pi * 3000 / sr)
        for (d, a) in [(0.0031, 0.22), (0.0057, 0.15), (0.0093, 0.10), (0.0147, 0.06)] {
            let n = Int(d * sr); var l = 0.0
            for i in n..<b.count { l += k * (dry[i - n] - l); b[i] += amount * a * l }
        }
    }

    func out(_ gain: Double) -> [Float] {
        let f = Int(0.004 * sr)   // short fade so no buffer ends in a click
        return b.indices.map { Float(tanh(b[$0] * gain) * min(1, Double(b.count - 1 - $0) / Double(f))) }
    }
}

func render(_ set: SoundSet, _ kind: KeyKind, down: Bool, variant: Int, take: Int, pitch: Double, bell: Bool) -> [Float] {
    var key = RNG(s: UInt64(variant * 7919 + 17))
    let big = kind == .space || kind == .ret
    let p = pitch * key.pm(0.06) * (kind == .space ? 0.8 : kind == .ret ? 0.86 : kind == .del ? 0.92 : 1)
    let long = set.hasBell && kind == .ret && down
    var s = Synth(long ? 1.6 : 0.26, seed: UInt64(variant * 1009 + take * 31 + (down ? 1 : 2)), pitch: p)
    var gain = set.info.gain * (kind == .mod ? 0.6 : big ? 1.05 : 1)
    switch (set, down) {
    case (.mechanical, true):
        s.noise(0, 2500, 9000, 1.2, 0.5)
        s.modes(0, [(3100, 3, 0.34), (4700, 2.5, 0.27), (6800, 1.8, 0.15)])
        s.noise(0.008, 300, 3500, 5, 0.5)
        s.modes(0.008, [(210, 14, 0.25), (420, 12, 0.35), (780, 9, 0.3), (1350, 6, 0.25), (2300, 4, 0.15)])
        if big { s.noise(0.019, 1500, 5000, 2, 0.12) }
        s.room(1)
    case (.mechanical, false):
        s.noise(0, 2200, 8000, 1, 0.28)
        s.modes(0, [(3500, 2.5, 0.18), (5200, 2, 0.1)])
        s.noise(0.006, 500, 3500, 4, 0.22)
        s.modes(0.006, [(600, 8, 0.16), (1150, 6, 0.13)])
        s.room(1)
    case (.thock, true):
        s.noise(0, 250, 2200, 5, 0.42, rise: 0.6)
        s.noise(0, 1500, 4500, 2, 0.12)
        s.modes(0, [(125, 22, 0.16), (200, 20, 0.28), (320, 18, 0.42), (480, 14, 0.42), (730, 10, 0.32), (1120, 6, 0.18), (1700, 4, 0.08)], rise: 0.6)
        if big { s.noise(0.017, 500, 2200, 3, 0.09, rise: 0.6) }
        s.room(0.8)
    case (.thock, false):
        s.noise(0, 250, 1800, 4, 0.16, rise: 0.6)
        s.modes(0, [(380, 12, 0.18), (640, 8, 0.14), (980, 5, 0.07)], rise: 0.5)
        s.room(0.8)
    case (.typewriter, true):
        s.noise(0, 900, 4000, 2, 0.14)   // key lever
        if long {
            for i in 0..<20 { s.noise(0.03 + 0.34 * pow(Double(i) / 20, 0.85), 1800, 6500, 1.3, 0.2) }   // carriage ratchet
            s.noise(0.38, 150, 2500, 9, 0.6)
            s.modes(0.38, [(150, 24, 0.4), (330, 16, 0.3), (1900, 25, 0.06)])
            if bell { let q = s.p; s.p = 1; s.modes(0.02, [(2093, 330, 0.08), (4230, 200, 0.035), (5710, 120, 0.02)]); s.p = q }
        } else if kind == .normal {
            s.noise(0.011, 900, 9000, 4.5, 0.95)   // type bar hits the paper and platen
            s.modes(0.011, [(180, 15, 0.2), (320, 12, 0.22), (640, 8, 0.2), (1150, 6, 0.16)])
            s.modes(0.011, [(1870, 24, 0.09), (2790, 30, 0.08), (4120, 22, 0.06), (5630, 16, 0.04)])
            s.noise(0.052, 2000, 6000, 1.3, 0.16)   // carriage moves one step
        } else {
            s.noise(0.007, 300, 3500, 6, 0.6)
            s.modes(0.007, [(170, 18, 0.25), (350, 14, 0.25), (800, 8, 0.15), (1500, 14, 0.06)])
            if kind != .mod { s.noise(0.04, 2000, 6000, 1.5, 0.25) }
        }
        s.room(1.3)
    case (.typewriter, false):
        s.noise(0, 900, 5000, 2, 0.16)
        s.modes(0, [(480, 9, 0.1), (2400, 14, 0.03)])
        s.room(1)
    case (.clacky, true):
        s.noise(0, 900, 7000, 3, 0.55)
        s.modes(0, [(520, 9, 0.2), (980, 9, 0.3), (1620, 8, 0.32), (2450, 6, 0.24), (3600, 4, 0.12)])
        if big { s.noise(0.016, 1200, 5000, 2, 0.12) }
        s.room(1)
    case (.clacky, false):
        s.noise(0, 1200, 7000, 2, 0.2)
        s.modes(0, [(1150, 7, 0.13), (1900, 6, 0.13), (2900, 4, 0.08)])
        s.room(1)
    case (.spring, true):
        s.noise(0, 1800, 9000, 1.5, 0.6)
        s.modes(0, [(2300, 6, 0.25), (3800, 4, 0.2)])
        s.modes(0.003, [(1480, 45, 0.04), (2960, 60, 0.035), (4350, 40, 0.022)])   // the spring rings
        s.noise(0.007, 250, 4000, 6, 0.5)
        s.modes(0.007, [(190, 18, 0.28), (390, 15, 0.3), (820, 10, 0.24), (1500, 7, 0.16)])
        if big { s.noise(0.02, 1200, 5000, 2.5, 0.14) }
        s.room(1)
    case (.spring, false):
        s.noise(0, 1800, 8000, 1.3, 0.3)
        s.modes(0, [(2500, 5, 0.18), (4000, 3, 0.1), (2960, 45, 0.015)])
        s.noise(0.007, 400, 3500, 4, 0.22)
        s.modes(0.007, [(520, 9, 0.16), (1000, 7, 0.12)])
        s.room(1)
    case (.linear, true):
        s.noise(0, 300, 3000, 4, 0.4, rise: 0.4)
        s.modes(0, [(240, 14, 0.18), (410, 13, 0.34), (690, 10, 0.32), (1080, 7, 0.22), (1750, 4, 0.1)], rise: 0.4)
        if big { s.noise(0.017, 800, 3000, 2.5, 0.09, rise: 0.4) }
        s.room(0.9)
    case (.linear, false):
        s.noise(0, 500, 3000, 3, 0.17, rise: 0.4)
        s.modes(0, [(560, 9, 0.16), (930, 7, 0.13), (1500, 4, 0.06)], rise: 0.4)
        s.room(0.9)
    case (.creamy, true):
        s.noise(0, 400, 2600, 3, 0.24, rise: 0.5)
        s.modes(0, [(360, 16, 0.25), (590, 16, 0.45), (860, 12, 0.4), (1290, 8, 0.22), (1900, 5, 0.08)], rise: 0.5)
        s.room(0.7)
    case (.creamy, false):
        s.noise(0, 600, 2600, 2, 0.08, rise: 0.5)
        s.modes(0, [(780, 11, 0.18), (1180, 8, 0.13), (1700, 5, 0.05)], rise: 0.5)
        s.room(0.7)
    case (.dome, true):
        s.noise(0, 150, 1100, 7, 0.35, rise: 1.2)
        s.modes(0, [(150, 18, 0.22), (270, 16, 0.33), (430, 11, 0.26), (680, 6, 0.12)], rise: 1)
        s.room(0.6)
    case (.dome, false):
        s.noise(0, 250, 1500, 5, 0.12, rise: 1)
        s.modes(0, [(330, 10, 0.1), (560, 7, 0.08)], rise: 0.8)
        s.room(0.6)
    case (.laptop, true):
        s.noise(0, 700, 5000, 2.2, 0.42)
        s.modes(0, [(450, 7, 0.22), (850, 6, 0.28), (1400, 5, 0.22), (2300, 3, 0.12)])
        s.room(0.6)
    case (.laptop, false):
        s.noise(0, 900, 5000, 1.6, 0.16)
        s.modes(0, [(950, 5, 0.12), (1700, 4, 0.08)])
        s.room(0.6)
    case (.electric, true):
        s.noise(0, 1200, 5000, 1.5, 0.12)   // key
        if long {
            s.noise(0.02, 350, 2200, 90, 0.11, rise: 30)   // motor pulls the carrier back
            s.noise(0.3, 150, 2500, 8, 0.6)
            s.modes(0.3, [(160, 22, 0.35), (340, 15, 0.3), (1100, 10, 0.08)])
            if bell { let q = s.p; s.p = 1; s.modes(0.02, [(2093, 330, 0.08), (4230, 200, 0.035), (5710, 120, 0.02)]); s.p = q }
        } else {
            s.noise(0.009, 500, 7000, 4, kind == .normal ? 0.8 : 0.4)   // type ball hits the paper
            s.modes(0.009, [(220, 16, 0.28), (430, 12, 0.28), (900, 8, 0.22), (1650, 8, 0.12), (3300, 12, 0.04)])
            if kind != .mod { s.noise(0.034, 700, 3500, 3, 0.2) }   // carrier steps
        }
        s.room(1.1)
    case (.electric, false):
        s.noise(0, 900, 4000, 1.8, 0.14)
        s.modes(0, [(620, 8, 0.1), (1300, 6, 0.06)])
        s.room(1)
    }
    if !down { gain *= 0.85 }
    return s.out(gain)
}

final class Player {
    let q = DispatchQueue(label: "keysounds.audio", qos: .userInteractive)
    let engine = AVAudioEngine(), fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1)!
    var voices: [AVAudioPlayerNode] = [], next = 0, last = Date.distantPast, bank: [String: AVAudioPCMBuffer] = [:]
    let variants = 10, takes = 3, idle = 30.0

    init() {
        for _ in 0..<20 { let v = AVAudioPlayerNode(); engine.attach(v); engine.connect(v, to: engine.mainMixerNode, format: fmt); voices.append(v) }
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
            self?.q.async { self?.engine.stop() }   // output changed (headphones): the next key starts it again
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

    func volume(_ v: Double) { q.async { self.engine.mainMixerNode.outputVolume = Float(v * v) } }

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

    // The engine stops after 30 s without typing, so it never keeps the Mac awake.
    private func start() -> Bool {
        if engine.isRunning { return true }
        engine.connect(engine.mainMixerNode, to: engine.outputNode, format: nil)
        var frames: UInt32 = 128
        if let u = engine.outputNode.audioUnit { AudioUnitSetProperty(u, kAudioDevicePropertyBufferFrameSize, kAudioUnitScope_Global, 0, &frames, 4) }
        do { try engine.start() } catch { NSLog("Key Sounds: audio did not start: \(error)"); return false }
        voices.forEach { $0.play() }
        last = Date(); checkIdle()
        return true
    }
    private func checkIdle() {
        q.asyncAfter(deadline: .now() + 5) { [self] in
            guard engine.isRunning else { return }
            if Date().timeIntervalSince(last) > idle { engine.stop() } else { checkIdle() }
        }
    }
}
