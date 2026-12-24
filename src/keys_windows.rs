// Hears key presses through a Windows keyboard hook. Only the key's kind and position are used; nothing is kept.
use keysounds::Kind::{self, *};
use std::cell::RefCell;
use std::ptr::null_mut;
use windows_sys::Win32::Foundation::{LPARAM, LRESULT, WPARAM};
use windows_sys::Win32::System::LibraryLoader::GetModuleHandleW;
use windows_sys::Win32::UI::Input::KeyboardAndMouse::*;
use windows_sys::Win32::UI::WindowsAndMessaging::*;

type Hit = fn(Kind, usize, bool);
thread_local!(static STATE: RefCell<(Option<Hit>, [bool; 256])> = const { RefCell::new((None, [false; 256])) });

pub fn start(hit: Hit) {
    std::thread::spawn(move || unsafe {
        STATE.with_borrow_mut(|s| s.0 = Some(hit));
        let h = SetWindowsHookExW(WH_KEYBOARD_LL, Some(hook), GetModuleHandleW(std::ptr::null()), 0);
        if h.is_null() { eprintln!("Key Sounds: no keyboard hook: {}", std::io::Error::last_os_error()); return; }
        let mut m: MSG = std::mem::zeroed();
        while GetMessageW(&mut m, null_mut(), 0, 0) > 0 {}
    });
}

unsafe extern "system" fn hook(n: i32, w: WPARAM, l: LPARAM) -> LRESULT {
    if n == HC_ACTION as i32 {
        let k = unsafe { &*(l as *const KBDLLHOOKSTRUCT) };
        let (vk, down) = ((k.vkCode & 255) as usize, k.flags & LLKHF_UP == 0);
        STATE.with_borrow_mut(|(hit, held)| {
            if std::mem::replace(&mut held[vk], down) == down { return; }   // a key held down repeats
            let kind = match vk as u16 {
                VK_SPACE => Space,
                VK_RETURN => Ret,
                VK_BACK | VK_DELETE => Del,
                VK_CAPITAL | VK_LWIN | VK_RWIN | VK_SHIFT..=VK_MENU | VK_LSHIFT..=VK_RMENU => Mod,
                _ => Normal,
            };
            if let Some(hit) = hit { hit(kind, k.scanCode as usize, down); }
        });
    }
    unsafe { CallNextHookEx(null_mut(), n, w, l) }
}
