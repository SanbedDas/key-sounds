// The Windows and Ubuntu app: an icon near the clock with a menu. The Mac app is in mac/.
#![cfg_attr(windows, windows_subsystem = "windows")]

#[cfg(any(windows, target_os = "linux"))]
mod app;
#[cfg(any(windows, target_os = "linux"))]
mod audio;
#[cfg(any(windows, target_os = "linux"))]
mod icon;
#[cfg_attr(windows, path = "keys_windows.rs")]
#[cfg_attr(target_os = "linux", path = "keys_linux.rs")]
#[cfg(any(windows, target_os = "linux"))]
mod keys;
#[cfg_attr(windows, path = "system_windows.rs")]
#[cfg_attr(target_os = "linux", path = "system_linux.rs")]
#[cfg(any(windows, target_os = "linux"))]
mod system;

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    match a.iter().map(|s| s.as_str()).collect::<Vec<_>>()[..] {
        ["--render", dir] => render_all(dir),
        #[cfg(any(windows, target_os = "linux"))]
        ["--login", v] => system::set_login(v == "on"),
        #[cfg(any(windows, target_os = "linux"))]
        ["--probe", secs, file] => app::run(Some((secs.parse().unwrap(), file.into()))),
        #[cfg(any(windows, target_os = "linux"))]
        _ => app::run(None),
        #[cfg(not(any(windows, target_os = "linux")))]
        _ => println!("On a Mac, use mac/build-app.sh"),
    }
}

// Writes every sound as a WAV, to compare systems and to measure.
fn render_all(dir: &str) {
    use keysounds::*;
    for s in ALL { for k in KINDS { for down in [true, false] {
        let x = render(s, k, down, 0, 0, 1.0, true);
        let n = x.len() as u32 * 4;
        let mut w = Vec::from(*b"RIFF");
        w.extend((36 + n).to_le_bytes()); w.extend(*b"WAVEfmt ");
        for v in [16u32, 3 | 1 << 16, SR as u32, SR as u32 * 4, 4 | 32 << 16] { w.extend(v.to_le_bytes()); }
        w.extend(*b"data"); w.extend(n.to_le_bytes());
        for v in x { w.extend(v.to_le_bytes()); }
        std::fs::write(format!("{dir}/{}-{}-{}.wav", s.info().id, format!("{k:?}").to_lowercase(), if down { "down" } else { "up" }), w).unwrap();
    } } }
}
