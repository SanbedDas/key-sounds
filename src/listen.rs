// Ubuntu only: the one part that may read the keyboard (installed with group "input").
// It never passes on which key was pressed. For each press or release it writes three bytes: the kind
// (normal, space, return, delete, modifier), a random number that picks the sound, and down or up.
// It speaks only to the user who is at the screen.
#[cfg(target_os = "linux")]
fn main() {
    use std::collections::HashMap;
    use std::fs::{File, OpenOptions};
    use std::io::{Read, Write};
    use std::os::fd::AsRawFd;
    use std::os::unix::fs::OpenOptionsExt;
    use std::path::PathBuf;
    use std::time::Instant;

    fn keyboard(p: &PathBuf) -> Option<File> {
        let f = OpenOptions::new().read(true).custom_flags(libc::O_NONBLOCK).open(p).ok()?;
        let mut bits = [0u8; 96];
        let get = 2u64 << 30 | (bits.len() as u64) << 16 | (b'E' as u64) << 8 | 0x21;   // EVIOCGBIT(EV_KEY)
        if unsafe { libc::ioctl(f.as_raw_fd(), get as _, bits.as_mut_ptr()) } < 0 { return None; }
        [30, 44, 57, 28].iter().all(|k| bits[k / 8] & 1 << (k % 8) != 0).then_some(f)   // has A, Z, space and Return
    }
    fn at_screen() -> bool {
        let me = format!("ACTIVE_UID={}", unsafe { libc::getuid() });
        std::fs::read_to_string("/run/systemd/seats/seat0").is_ok_and(|s| s.lines().any(|l| l == me))
    }
    fn kind(code: u16) -> u8 {
        match code { 57 => 1, 28 | 96 => 2, 14 | 111 => 3, 29 | 42 | 54 | 56 | 58 | 97 | 100 | 125 | 126 | 464 => 4, _ => 0 }
    }

    unsafe { libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM) };
    let watch = unsafe { libc::inotify_init1(libc::IN_CLOEXEC | libc::IN_NONBLOCK) };
    unsafe { libc::inotify_add_watch(watch, c"/dev/input".as_ptr(), libc::IN_CREATE | libc::IN_ATTRIB | libc::IN_DELETE) };
    let (mut open, mut held, mut scan): (HashMap<PathBuf, File>, HashMap<u16, u8>, bool) = (HashMap::new(), HashMap::new(), true);
    let (mut allowed, mut asked) = (at_screen(), Instant::now());
    loop {
        if scan {
            for e in std::fs::read_dir("/dev/input").into_iter().flatten().flatten() {
                let p = e.path();
                if e.file_name().to_string_lossy().starts_with("event") && !open.contains_key(&p)
                    && let Some(f) = keyboard(&p) { open.insert(p, f); }
            }
            scan = false;
        }
        let (paths, mut fds): (Vec<_>, Vec<_>) = open.iter().map(|(p, f)| (p.clone(), libc::pollfd { fd: f.as_raw_fd(), events: libc::POLLIN, revents: 0 })).unzip();
        fds.push(libc::pollfd { fd: watch, events: libc::POLLIN, revents: 0 });
        fds.push(libc::pollfd { fd: 1, events: 0, revents: 0 });
        if unsafe { libc::poll(fds.as_mut_ptr(), fds.len() as _, -1) } < 0 { continue; }
        if fds[fds.len() - 1].revents != 0 { return; }   // the app has gone
        if fds[fds.len() - 2].revents != 0 {
            let mut b = [0u8; 4096];
            while unsafe { libc::read(watch, b.as_mut_ptr().cast(), b.len()) } > 0 {}
            scan = true;
        }
        for (p, fd) in paths.iter().zip(&fds) {
            if fd.revents == 0 { continue; }
            let mut b = [0u8; 24 * 64];
            let n = match open.get_mut(p).unwrap().read(&mut b) {
                Ok(n) if n > 0 => n,
                Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => continue,
                _ => { open.remove(p); continue; }   // unplugged
            };
            for e in b[..n].as_chunks::<24>().0 {
                let (ty, code, v) = (u16::from_ne_bytes([e[16], e[17]]), u16::from_ne_bytes([e[18], e[19]]), i32::from_ne_bytes([e[20], e[21], e[22], e[23]]));
                if ty != 1 || v > 1 || (0x100..0x160).contains(&code) { continue; }   // only keys: no repeats, no mouse buttons
                let pick = if v == 1 {
                    let mut r = 0u8;
                    unsafe { libc::getrandom((&raw mut r).cast(), 1, 0) };
                    held.insert(code, r % 10); r % 10
                } else { held.remove(&code).unwrap_or(0) };
                if asked.elapsed().as_millis() > 500 { (allowed, asked) = (at_screen(), Instant::now()); }
                let mut o = std::io::stdout().lock();
                if allowed && (o.write_all(&[kind(code), pick, v as u8]).is_err() || o.flush().is_err()) { return; }
            }
        }
    }
}
#[cfg(not(target_os = "linux"))]
fn main() {}
