use crate::app::App;
use std::path::PathBuf;
use std::ptr::{null, null_mut};
use windows_sys::Win32::Foundation::{ERROR_ALREADY_EXISTS, GetLastError};
use windows_sys::Win32::System::Registry::*;
use windows_sys::Win32::System::Threading::CreateMutexW;
use windows_sys::Win32::UI::WindowsAndMessaging::*;
use windows_sys::w;

pub fn config_dir() -> PathBuf { PathBuf::from(std::env::var_os("APPDATA").unwrap_or_default()).join("Key Sounds") }

const RUN: windows_sys::core::PCWSTR = w!(r"Software\Microsoft\Windows\CurrentVersion\Run");
pub fn login() -> bool { unsafe { RegGetValueW(HKEY_CURRENT_USER, RUN, w!("Key Sounds"), RRF_RT_REG_SZ, null_mut(), null_mut(), null_mut()) == 0 } }
pub fn set_login(on: bool) {
    unsafe {
        if on {
            let cmd: Vec<u16> = format!("\"{}\"\0", std::env::current_exe().unwrap().display()).encode_utf16().collect();
            RegSetKeyValueW(HKEY_CURRENT_USER, RUN, w!("Key Sounds"), REG_SZ, cmd.as_ptr().cast(), cmd.len() as u32 * 2);
        } else { RegDeleteKeyValueW(HKEY_CURRENT_USER, RUN, w!("Key Sounds")); }
    }
}

pub fn only_copy() -> bool { unsafe { !CreateMutexW(null(), 0, w!("KeySoundsApp")).is_null() && GetLastError() != ERROR_ALREADY_EXISTS } }

pub fn menu_loop(mut app: App) {
    unsafe {
        let mut m: MSG = std::mem::zeroed();
        while GetMessageW(&mut m, null_mut(), 0, 0) > 0 {
            TranslateMessage(&m); DispatchMessageW(&m);
            while let Ok(e) = tray_icon::menu::MenuEvent::receiver().try_recv() { if !app.clicked(&e.id().0) { return; } }
        }
    }
}
