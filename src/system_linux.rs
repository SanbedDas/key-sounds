use crate::app::App;
use std::os::linux::net::SocketAddrExt;
use std::os::unix::net::{SocketAddr, UnixListener};
use std::path::PathBuf;

fn config() -> PathBuf {
    std::env::var_os("XDG_CONFIG_HOME").filter(|v| !v.is_empty()).map_or_else(|| PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join(".config"), Into::into)
}
pub fn config_dir() -> PathBuf { config().join("key-sounds") }

fn login_file() -> PathBuf { config().join("autostart/key-sounds.desktop") }
pub fn login() -> bool { login_file().exists() }
pub fn set_login(on: bool) {
    let f = login_file();
    let r = if on {
        std::fs::create_dir_all(f.parent().unwrap()).and_then(|_| std::fs::write(&f, "[Desktop Entry]\nType=Application\nName=Key Sounds\nExec=key-sounds\nIcon=key-sounds\n"))
    } else { std::fs::remove_file(&f) };
    if let Err(e) = r { eprintln!("Key Sounds: open at login: {e}"); }
}

pub fn only_copy() -> bool {
    let name = format!("key-sounds-{}", unsafe { libc::getuid() });
    match UnixListener::bind_addr(&SocketAddr::from_abstract_name(name).unwrap()) { Ok(l) => { std::mem::forget(l); true } Err(_) => false }
}

pub fn menu_loop(mut app: App) {
    while let Ok(e) = tray_icon::menu::MenuEvent::receiver().recv() { if !app.clicked(&e.id().0) { return; } }
}
