// Plays the sounds. The output is open only while you type and closes 30 s after the last key.
use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use cpal::{BufferSize, ErrorKind, FromSample, SampleFormat, SizedSample, Stream, StreamConfig};
use keysounds::*;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering::Relaxed};
use std::sync::mpsc::{Receiver, RecvTimeoutError, Sender, channel};
use std::sync::Arc;
use std::time::{Duration, Instant};

pub enum Cmd { Load(Set, f64, bool), Volume(f32), Hit(Kind, usize, bool, Instant), Preview(bool) }

pub static PEAK: AtomicU32 = AtomicU32::new(0);   // for --probe: loudest sample since the output last opened, number of sounds, times opened, longest wait in ms between requests for sound
pub static WAITED: AtomicU32 = AtomicU32::new(0);
pub static OPENED: AtomicU32 = AtomicU32::new(0);
pub static PLAYED: AtomicU32 = AtomicU32::new(0);
static VOLUME: AtomicU32 = AtomicU32::new(0);

type Sound = Arc<[f32]>;
struct Voice { b: Sound, pos: f64, gain: f32, at: Instant }
struct Out { _stream: Stream, tx: Sender<Voice>, dead: Arc<AtomicBool> }

pub fn start() -> Sender<Cmd> {
    let (tx, rx) = channel();
    std::thread::spawn(move || run(rx));
    tx
}

fn index(k: Kind, down: bool, variant: usize, take: usize) -> usize { ((k as usize * 2 + down as usize) * VARIANTS + variant) * TAKES + take }

fn run(rx: Receiver<Cmd>) {
    let mut bank: Vec<Sound> = vec![];
    let (mut out, mut last, mut rng): (Option<Out>, Instant, u32) = (None, Instant::now(), 2463534242);
    let mut due: Vec<(Instant, Kind, usize, bool)> = vec![];   // preview keys still to play, in order
    let ready = |out: &mut Option<Out>| {
        if out.as_ref().is_some_and(|o| o.dead.load(Relaxed)) { *out = None; }
        if out.is_none() { *out = open(); }
    };
    let mut hit = |bank: &[Sound], out: &mut Option<Out>, k: Kind, v: usize, down: bool| {
        ready(out);
        let mut rand = || { rng ^= rng << 13; rng ^= rng >> 17; rng ^= rng << 5; rng };
        let (take, gain) = (rand() as usize % TAKES, 0.82 + 0.18 * (rand() % 1000) as f32 / 1000.0);
        let v = if k == Kind::Normal { v % VARIANTS } else { 0 };
        if let (Some(o), Some(b)) = (out.as_ref(), bank.get(index(k, down, v, take))) {
            PLAYED.fetch_add(1, Relaxed);
            let _ = o.tx.send(Voice { b: b.clone(), pos: 0.0, gain, at: Instant::now() });
        }
    };
    loop {
        let wait = due.first().map_or(Duration::from_secs(if out.is_some() { 5 } else { 3600 }), |d| d.0.saturating_duration_since(Instant::now()));
        match rx.recv_timeout(wait) {
            Ok(Cmd::Load(set, pitch, bell)) => {
                bank.clear();
                for k in KINDS { for down in [false, true] { for v in 0..VARIANTS { for t in 0..TAKES {
                    bank.push(if v == 0 || k == Kind::Normal { render(set, k, down, v, t, pitch, bell).into() } else { Arc::new([]) });
                } } } }
            }
            Ok(Cmd::Volume(v)) => VOLUME.store((v * v).to_bits(), Relaxed),
            Ok(Cmd::Hit(_, _, _, at)) if at.elapsed().as_millis() > 150 => {}   // typed while the output was opening: too late, and all at once would be loud
            Ok(Cmd::Hit(k, v, down, _)) => { hit(&bank, &mut out, k, v, down); last = Instant::now(); }
            Ok(Cmd::Preview(up)) => {
                due.clear(); ready(&mut out);
                for (i, (k, v)) in [(Kind::Normal, 0), (Kind::Normal, 1), (Kind::Normal, 2), (Kind::Normal, 3), (Kind::Space, 0), (Kind::Normal, 5), (Kind::Normal, 4), (Kind::Ret, 0)].into_iter().enumerate() {
                    let t = Instant::now() + Duration::from_millis(50 + 130 * i as u64);
                    due.push((t, k, v, true));
                    if up { due.push((t + Duration::from_millis(70), k, v, false)); }
                }
            }
            Err(RecvTimeoutError::Timeout) => {}
            Err(RecvTimeoutError::Disconnected) => return,
        }
        while due.first().is_some_and(|d| d.0 <= Instant::now()) {
            let (_, k, v, down) = due.remove(0);
            hit(&bank, &mut out, k, v, down); last = Instant::now();
        }
        if last.elapsed().as_secs() >= 30 { out = None; }
    }
}

fn open() -> Option<Out> {
    let dev = cpal::default_host().default_output_device()?;
    let c = dev.default_output_config().map_err(|e| eprintln!("Key Sounds: {e}")).ok()?;
    let small = StreamConfig { channels: c.channels(), sample_rate: c.sample_rate(), buffer_size: BufferSize::Fixed(512) };
    [small, StreamConfig { buffer_size: BufferSize::Default, ..small }].into_iter().find_map(|cfg| match c.sample_format() {
        SampleFormat::F32 => build::<f32>(&dev, cfg),
        SampleFormat::I16 => build::<i16>(&dev, cfg),
        SampleFormat::I32 => build::<i32>(&dev, cfg),
        SampleFormat::U8 => build::<u8>(&dev, cfg),
        SampleFormat::F64 => build::<f64>(&dev, cfg),
        _ => None,
    })
}

fn build<T: SizedSample + FromSample<f32>>(dev: &cpal::Device, cfg: StreamConfig) -> Option<Out> {
    let (tx, rx) = channel::<Voice>();
    let (dead, fails) = (Arc::new(AtomicBool::new(false)), Arc::new(AtomicU32::new(0)));
    let (d, f, step, ch) = (dead.clone(), fails.clone(), SR / cfg.sample_rate as f64, cfg.channels as usize);
    let (mut voices, mut called): (Vec<Voice>, Instant) = (Vec::with_capacity(32), Instant::now());
    let s = dev.build_output_stream::<T, _, _>(cfg, move |data, _| {
        fails.store(0, Relaxed);
        WAITED.fetch_max(called.elapsed().as_millis() as u32, Relaxed); called = Instant::now();
        while let Ok(v) = rx.try_recv() {
            if v.at.elapsed().as_millis() > 150 { continue; }   // waited for a sleeping output to wake: too late, and all at once would be loud
            if voices.len() == 20 { voices.remove(0); }
            voices.push(v);
        }
        let (vol, mut peak) = (f32::from_bits(VOLUME.load(Relaxed)), 0f32);
        for frame in data.chunks_mut(ch) {
            let mut x = 0.0;
            for v in &mut voices {
                let i = v.pos as usize;
                if i + 1 < v.b.len() { x += v.gain * (v.b[i] + (v.b[i + 1] - v.b[i]) * (v.pos - i as f64) as f32); }
                v.pos += step;
            }
            x = (x * vol).clamp(-1.0, 1.0); peak = peak.max(x.abs());
            frame.fill(T::from_sample(x));
        }
        voices.retain(|v| (v.pos as usize) + 1 < v.b.len());
        if peak > f32::from_bits(PEAK.load(Relaxed)) { PEAK.store(peak.to_bits(), Relaxed); }
    }, move |e| match e.kind() {
        ErrorKind::DeviceChanged | ErrorKind::RealtimeDenied | ErrorKind::Xrun => {}
        ErrorKind::DeviceNotAvailable | ErrorKind::StreamInvalidated | ErrorKind::HostUnavailable => d.store(true, Relaxed),   // the next key opens the new device
        _ => {   // Linux can report errors for some ms while the output starts; if it lasts, open it again
            let n = f.fetch_add(1, Relaxed);
            if n == 0 { eprintln!("Key Sounds: {e}"); }
            if n > 250 { d.store(true, Relaxed); }
            std::thread::sleep(Duration::from_millis(2));
        }
    }, None).and_then(|s| s.play().map(|_| s)).map_err(|e| eprintln!("Key Sounds: {e}")).ok()?;
    PEAK.store(0, Relaxed); WAITED.store(0, Relaxed); OPENED.fetch_add(1, Relaxed);
    Some(Out { _stream: s, tx, dead })
}
