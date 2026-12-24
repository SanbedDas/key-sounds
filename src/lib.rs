// The sounds, shared by the Mac, Windows and Ubuntu apps. They are generated, not recorded:
// filtered noise bursts (impacts) plus decaying resonances (case, plate, metal).
use std::f64::consts::PI;
use Kind::*;
use Set::*;

pub const SR: f64 = 48000.0;
pub const VARIANTS: usize = 10;
pub const TAKES: usize = 3;

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Set { Mechanical, Clacky, Spring, Linear, Creamy, Thock, Dome, Laptop, Typewriter, Electric }
pub const ALL: [Set; 10] = [Mechanical, Clacky, Spring, Linear, Creamy, Thock, Dome, Laptop, Typewriter, Electric];
pub struct Info { pub id: &'static str, pub name: &'static str, pub note: &'static str, pub gain: f64, pub bell: bool }
static INFO: [Info; 10] = [
    Info { id: "mechanical", name: "Mechanical", note: "Crisp and clicky", gain: 0.75, bell: false },
    Info { id: "clacky", name: "Clacky", note: "Bright and sharp", gain: 0.75, bell: false },
    Info { id: "spring", name: "Buckling Spring", note: "Loud, with a ping", gain: 0.9, bell: false },
    Info { id: "linear", name: "Linear", note: "Smooth, no click", gain: 0.85, bell: false },
    Info { id: "creamy", name: "Creamy", note: "Round and poppy", gain: 0.8, bell: false },
    Info { id: "thock", name: "Thocky", note: "Deep and soft", gain: 0.95, bell: false },
    Info { id: "dome", name: "Soft Dome", note: "Quiet and cushioned", gain: 0.85, bell: false },
    Info { id: "laptop", name: "Low Profile", note: "Short and light", gain: 0.8, bell: false },
    Info { id: "typewriter", name: "Typewriter", note: "Metal strike", gain: 0.75, bell: true },
    Info { id: "electric", name: "Electric Typewriter", note: "Fast thunk", gain: 0.75, bell: true },
];
impl Set {
    pub fn info(self) -> &'static Info { &INFO[self as usize] }
    pub fn find(id: &str) -> Option<Set> { ALL.into_iter().find(|s| s.info().id == id) }
}

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Kind { Normal, Space, Ret, Del, Mod }
pub const KINDS: [Kind; 5] = [Normal, Space, Ret, Del, Mod];

struct Rng(u64);
impl Rng {
    fn next(&mut self) -> f64 {   // 0..1, splitmix64
        self.0 = self.0.wrapping_add(0x9E3779B97F4A7C15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58476D1CE4E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D049BB133111EB);
        ((z ^ (z >> 31)) >> 11) as f64 / 9007199254740992.0
    }
    fn pm(&mut self, r: f64) -> f64 { 1.0 + r * (2.0 * self.next() - 1.0) }
}

struct Synth { b: Vec<f64>, g: Rng, p: f64 }
impl Synth {
    fn noise(&mut self, t: f64, lo: f64, hi: f64, ms: f64, a: f64, rise: f64) {
        let (n, i0) = ((ms * 7.0 * SR / 1000.0) as usize, (t * SR) as usize);
        let kl = 1.0 - (-2.0 * PI * lo * self.p / SR).exp();
        let kh = 1.0 - (-2.0 * PI * (hi * self.p).min(20000.0) / SR).exp();
        let (mut l1, mut l2, mut h1, mut h2, mut peak) = (0.0, 0.0, 0.0, 0.0, 1e-9f64);
        let mut x = vec![0.0; n];
        for (i, x) in x.iter_mut().enumerate() {
            l1 += kh * (2.0 * self.g.next() - 1.0 - l1); l2 += kh * (l1 - l2);
            h1 += kl * (l2 - h1); let y = l2 - h1; h2 += kl * (y - h2);
            let ti = i as f64 / SR * 1000.0;
            *x = (y - h2) * (1.0 - (-ti / rise).exp()) * (-ti / ms).exp(); peak = peak.max(x.abs());
        }
        let amp = a * self.g.pm(0.12) / peak;
        for (b, x) in self.b.iter_mut().skip(i0).zip(&x) { *b += x * amp; }
    }

    fn modes(&mut self, t: f64, m: &[(f64, f64, f64)], rise: f64) {   // (Hz, decay ms, loudness)
        let i0 = (t * SR) as usize;
        for &(f, ms, a) in m {
            let w = 2.0 * PI * f * self.p * self.g.pm(0.012) / SR;
            let (a, n) = (a * self.g.pm(0.12), (ms * 7.0 * SR / 1000.0) as usize);
            for (i, b) in self.b.iter_mut().skip(i0).take(n).enumerate() {
                let ti = i as f64 / SR * 1000.0;
                *b += a * (1.0 - (-ti / rise).exp()) * (-ti / ms).exp() * (w * i as f64).sin();
            }
        }
    }

    fn room(&mut self, amount: f64) {   // a few early reflections off the desk
        let (dry, k) = (self.b.clone(), 1.0 - (-2.0 * PI * 3000.0 / SR).exp());
        for (d, a) in [(0.0031, 0.22), (0.0057, 0.15), (0.0093, 0.10), (0.0147, 0.06)] {
            let mut l = 0.0;
            for (b, x) in self.b.iter_mut().skip((d * SR) as usize).zip(&dry) { l += k * (x - l); *b += amount * a * l; }
        }
    }

    fn bell(&mut self) {
        let p = std::mem::replace(&mut self.p, 1.0);
        self.modes(0.02, &[(2093.0, 330.0, 0.08), (4230.0, 200.0, 0.035), (5710.0, 120.0, 0.02)], 0.3);
        self.p = p;
    }

    fn out(&self, gain: f64) -> Vec<f32> {   // short fade so no sound ends in a click
        let (n, f) = (self.b.len(), (0.004 * SR) as usize as f64);
        self.b.iter().enumerate().map(|(i, b)| ((b * gain).tanh() * ((n - 1 - i) as f64 / f).min(1.0)) as f32).collect()
    }
}

pub fn render(set: Set, kind: Kind, down: bool, variant: usize, take: usize, pitch: f64, bell: bool) -> Vec<f32> {
    let big = kind == Space || kind == Ret;
    let p = pitch * Rng(variant as u64 * 7919 + 17).pm(0.06) * match kind { Space => 0.8, Ret => 0.86, Del => 0.92, _ => 1.0 };
    let long = set.info().bell && kind == Ret && down;
    let seed = (variant * 1009 + take * 31 + if down { 1 } else { 2 }) as u64;
    let mut s = Synth { b: vec![0.0; (if long { 1.6 } else { 0.26 } * SR) as usize], g: Rng(seed), p };
    let mut gain = set.info().gain * if kind == Mod { 0.6 } else if big { 1.05 } else { 1.0 };
    match (set, down) {
        (Mechanical, true) => {
            s.noise(0.0, 2500.0, 9000.0, 1.2, 0.5, 0.2);
            s.modes(0.0, &[(3100.0, 3.0, 0.34), (4700.0, 2.5, 0.27), (6800.0, 1.8, 0.15)], 0.3);
            s.noise(0.008, 300.0, 3500.0, 5.0, 0.5, 0.2);
            s.modes(0.008, &[(210.0, 14.0, 0.25), (420.0, 12.0, 0.35), (780.0, 9.0, 0.3), (1350.0, 6.0, 0.25), (2300.0, 4.0, 0.15)], 0.3);
            if big { s.noise(0.019, 1500.0, 5000.0, 2.0, 0.12, 0.2) }
            s.room(1.0);
        }
        (Mechanical, false) => {
            s.noise(0.0, 2200.0, 8000.0, 1.0, 0.28, 0.2);
            s.modes(0.0, &[(3500.0, 2.5, 0.18), (5200.0, 2.0, 0.1)], 0.3);
            s.noise(0.006, 500.0, 3500.0, 4.0, 0.22, 0.2);
            s.modes(0.006, &[(600.0, 8.0, 0.16), (1150.0, 6.0, 0.13)], 0.3);
            s.room(1.0);
        }
        (Thock, true) => {
            s.noise(0.0, 250.0, 2200.0, 5.0, 0.42, 0.6);
            s.noise(0.0, 1500.0, 4500.0, 2.0, 0.12, 0.2);
            s.modes(0.0, &[(125.0, 22.0, 0.16), (200.0, 20.0, 0.28), (320.0, 18.0, 0.42), (480.0, 14.0, 0.42), (730.0, 10.0, 0.32), (1120.0, 6.0, 0.18), (1700.0, 4.0, 0.08)], 0.6);
            if big { s.noise(0.017, 500.0, 2200.0, 3.0, 0.09, 0.6) }
            s.room(0.8);
        }
        (Thock, false) => {
            s.noise(0.0, 250.0, 1800.0, 4.0, 0.16, 0.6);
            s.modes(0.0, &[(380.0, 12.0, 0.18), (640.0, 8.0, 0.14), (980.0, 5.0, 0.07)], 0.5);
            s.room(0.8);
        }
        (Typewriter, true) => {
            s.noise(0.0, 900.0, 4000.0, 2.0, 0.14, 0.2);   // key lever
            if long {
                for i in 0..20 { s.noise(0.03 + 0.34 * (i as f64 / 20.0).powf(0.85), 1800.0, 6500.0, 1.3, 0.2, 0.2) }   // carriage ratchet
                s.noise(0.38, 150.0, 2500.0, 9.0, 0.6, 0.2);
                s.modes(0.38, &[(150.0, 24.0, 0.4), (330.0, 16.0, 0.3), (1900.0, 25.0, 0.06)], 0.3);
                if bell { s.bell(); }
            } else if kind == Normal {
                s.noise(0.011, 900.0, 9000.0, 4.5, 0.95, 0.2);   // type bar hits the paper and platen
                s.modes(0.011, &[(180.0, 15.0, 0.2), (320.0, 12.0, 0.22), (640.0, 8.0, 0.2), (1150.0, 6.0, 0.16)], 0.3);
                s.modes(0.011, &[(1870.0, 24.0, 0.09), (2790.0, 30.0, 0.08), (4120.0, 22.0, 0.06), (5630.0, 16.0, 0.04)], 0.3);
                s.noise(0.052, 2000.0, 6000.0, 1.3, 0.16, 0.2);   // carriage moves one step
            } else {
                s.noise(0.007, 300.0, 3500.0, 6.0, 0.6, 0.2);
                s.modes(0.007, &[(170.0, 18.0, 0.25), (350.0, 14.0, 0.25), (800.0, 8.0, 0.15), (1500.0, 14.0, 0.06)], 0.3);
                if kind != Mod { s.noise(0.04, 2000.0, 6000.0, 1.5, 0.25, 0.2) }
            }
            s.room(1.3);
        }
        (Typewriter, false) => {
            s.noise(0.0, 900.0, 5000.0, 2.0, 0.16, 0.2);
            s.modes(0.0, &[(480.0, 9.0, 0.1), (2400.0, 14.0, 0.03)], 0.3);
            s.room(1.0);
        }
        (Clacky, true) => {
            s.noise(0.0, 900.0, 7000.0, 3.0, 0.55, 0.2);
            s.modes(0.0, &[(520.0, 9.0, 0.2), (980.0, 9.0, 0.3), (1620.0, 8.0, 0.32), (2450.0, 6.0, 0.24), (3600.0, 4.0, 0.12)], 0.3);
            if big { s.noise(0.016, 1200.0, 5000.0, 2.0, 0.12, 0.2) }
            s.room(1.0);
        }
        (Clacky, false) => {
            s.noise(0.0, 1200.0, 7000.0, 2.0, 0.2, 0.2);
            s.modes(0.0, &[(1150.0, 7.0, 0.13), (1900.0, 6.0, 0.13), (2900.0, 4.0, 0.08)], 0.3);
            s.room(1.0);
        }
        (Spring, true) => {
            s.noise(0.0, 1800.0, 9000.0, 1.5, 0.6, 0.2);
            s.modes(0.0, &[(2300.0, 6.0, 0.25), (3800.0, 4.0, 0.2)], 0.3);
            s.modes(0.003, &[(1480.0, 45.0, 0.04), (2960.0, 60.0, 0.035), (4350.0, 40.0, 0.022)], 0.3);   // the spring rings
            s.noise(0.007, 250.0, 4000.0, 6.0, 0.5, 0.2);
            s.modes(0.007, &[(190.0, 18.0, 0.28), (390.0, 15.0, 0.3), (820.0, 10.0, 0.24), (1500.0, 7.0, 0.16)], 0.3);
            if big { s.noise(0.02, 1200.0, 5000.0, 2.5, 0.14, 0.2) }
            s.room(1.0);
        }
        (Spring, false) => {
            s.noise(0.0, 1800.0, 8000.0, 1.3, 0.3, 0.2);
            s.modes(0.0, &[(2500.0, 5.0, 0.18), (4000.0, 3.0, 0.1), (2960.0, 45.0, 0.015)], 0.3);
            s.noise(0.007, 400.0, 3500.0, 4.0, 0.22, 0.2);
            s.modes(0.007, &[(520.0, 9.0, 0.16), (1000.0, 7.0, 0.12)], 0.3);
            s.room(1.0);
        }
        (Linear, true) => {
            s.noise(0.0, 300.0, 3000.0, 4.0, 0.4, 0.4);
            s.modes(0.0, &[(240.0, 14.0, 0.18), (410.0, 13.0, 0.34), (690.0, 10.0, 0.32), (1080.0, 7.0, 0.22), (1750.0, 4.0, 0.1)], 0.4);
            if big { s.noise(0.017, 800.0, 3000.0, 2.5, 0.09, 0.4) }
            s.room(0.9);
        }
        (Linear, false) => {
            s.noise(0.0, 500.0, 3000.0, 3.0, 0.17, 0.4);
            s.modes(0.0, &[(560.0, 9.0, 0.16), (930.0, 7.0, 0.13), (1500.0, 4.0, 0.06)], 0.4);
            s.room(0.9);
        }
        (Creamy, true) => {
            s.noise(0.0, 400.0, 2600.0, 3.0, 0.24, 0.5);
            s.modes(0.0, &[(360.0, 16.0, 0.25), (590.0, 16.0, 0.45), (860.0, 12.0, 0.4), (1290.0, 8.0, 0.22), (1900.0, 5.0, 0.08)], 0.5);
            s.room(0.7);
        }
        (Creamy, false) => {
            s.noise(0.0, 600.0, 2600.0, 2.0, 0.08, 0.5);
            s.modes(0.0, &[(780.0, 11.0, 0.18), (1180.0, 8.0, 0.13), (1700.0, 5.0, 0.05)], 0.5);
            s.room(0.7);
        }
        (Dome, true) => {
            s.noise(0.0, 150.0, 1100.0, 7.0, 0.35, 1.2);
            s.modes(0.0, &[(150.0, 18.0, 0.22), (270.0, 16.0, 0.33), (430.0, 11.0, 0.26), (680.0, 6.0, 0.12)], 1.0);
            s.room(0.6);
        }
        (Dome, false) => {
            s.noise(0.0, 250.0, 1500.0, 5.0, 0.12, 1.0);
            s.modes(0.0, &[(330.0, 10.0, 0.1), (560.0, 7.0, 0.08)], 0.8);
            s.room(0.6);
        }
        (Laptop, true) => {
            s.noise(0.0, 700.0, 5000.0, 2.2, 0.42, 0.2);
            s.modes(0.0, &[(450.0, 7.0, 0.22), (850.0, 6.0, 0.28), (1400.0, 5.0, 0.22), (2300.0, 3.0, 0.12)], 0.3);
            s.room(0.6);
        }
        (Laptop, false) => {
            s.noise(0.0, 900.0, 5000.0, 1.6, 0.16, 0.2);
            s.modes(0.0, &[(950.0, 5.0, 0.12), (1700.0, 4.0, 0.08)], 0.3);
            s.room(0.6);
        }
        (Electric, true) => {
            s.noise(0.0, 1200.0, 5000.0, 1.5, 0.12, 0.2);   // key
            if long {
                s.noise(0.02, 350.0, 2200.0, 90.0, 0.11, 30.0);   // motor pulls the carrier back
                s.noise(0.3, 150.0, 2500.0, 8.0, 0.6, 0.2);
                s.modes(0.3, &[(160.0, 22.0, 0.35), (340.0, 15.0, 0.3), (1100.0, 10.0, 0.08)], 0.3);
                if bell { s.bell(); }
            } else {
                s.noise(0.009, 500.0, 7000.0, 4.0, if kind == Normal { 0.8 } else { 0.4 }, 0.2);   // type ball hits the paper
                s.modes(0.009, &[(220.0, 16.0, 0.28), (430.0, 12.0, 0.28), (900.0, 8.0, 0.22), (1650.0, 8.0, 0.12), (3300.0, 12.0, 0.04)], 0.3);
                if kind != Mod { s.noise(0.034, 700.0, 3500.0, 3.0, 0.2, 0.2) }   // carrier steps
            }
            s.room(1.1);
        }
        (Electric, false) => {
            s.noise(0.0, 900.0, 4000.0, 1.8, 0.14, 0.2);
            s.modes(0.0, &[(620.0, 8.0, 0.1), (1300.0, 6.0, 0.06)], 0.3);
            s.room(1.0);
        }
    }
    if !down { gain *= 0.85; }
    s.out(gain)
}

// For the Mac app, which is written in Swift (mac/keysounds.h).
#[unsafe(no_mangle)] pub extern "C" fn ks_count() -> usize { ALL.len() }
#[unsafe(no_mangle)] pub extern "C" fn ks_text(set: usize, which: usize, len: &mut usize) -> *const u8 {
    let i = ALL[set].info();
    let t = [i.id, i.name, i.note][which];
    *len = t.len();
    t.as_ptr()
}
#[unsafe(no_mangle)] pub extern "C" fn ks_bell(set: usize) -> bool { ALL[set].info().bell }
/// # Safety
/// `out` must have room for `cap` samples; the return value is how many were written.
#[unsafe(no_mangle)] pub unsafe extern "C" fn ks_render(set: usize, kind: usize, down: bool, variant: usize, take: usize, pitch: f64, bell: bool, out: *mut f32, cap: usize) -> usize {
    let x = render(ALL[set], KINDS[kind], down, variant, take, pitch, bell);
    let n = x.len().min(cap);
    unsafe { std::ptr::copy_nonoverlapping(x.as_ptr(), out, n) };
    n
}
