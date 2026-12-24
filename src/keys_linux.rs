// Starts the key reader (src/listen.rs) and passes on what it says.
use keysounds::KINDS;
use std::io::Read;
use std::process::{Command, Stdio};

pub fn start(hit: fn(keysounds::Kind, usize, bool)) {
    std::thread::spawn(move || loop {
        let near = std::env::current_exe().ok().and_then(|p| Some(p.parent()?.join("key-sounds-listen"))).filter(|p| p.exists());
        let prog = near.unwrap_or("/usr/libexec/key-sounds/key-sounds-listen".into());
        match Command::new(&prog).stdin(Stdio::null()).stdout(Stdio::piped()).spawn() {
            Ok(mut c) => {
                let (mut o, mut b) = (c.stdout.take().unwrap(), [0u8; 3]);
                while o.read_exact(&mut b).is_ok() { if let Some(&k) = KINDS.get(b[0] as usize) { hit(k, b[1] as usize, b[2] == 1); } }
                let _ = c.wait();
            }
            Err(e) => eprintln!("Key Sounds: {}: {e}", prog.display()),
        }
        std::thread::sleep(std::time::Duration::from_secs(5));
    });
}
