use crate::audio::{self, Cmd};
use crate::{icon, keys, system};
use keysounds::*;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering::Relaxed};
use std::sync::{OnceLock, mpsc::Sender};
use std::time::{Duration, Instant};
use tray_icon::menu::{CheckMenuItem, Menu, MenuItem, PredefinedMenuItem, Submenu};
use tray_icon::{Icon, TrayIcon, TrayIconBuilder};

const VOLUMES: [i32; 6] = [10, 20, 40, 60, 80, 100];
const TONES: [(&str, i32); 5] = [("Deepest", 70), ("Deep", 85), ("Normal", 100), ("Bright", 115), ("Brightest", 130)];

static AUDIO: OnceLock<Sender<Cmd>> = OnceLock::new();
static ON: AtomicBool = AtomicBool::new(true);
static UP: AtomicBool = AtomicBool::new(true);
static HEARD: [AtomicU32; 10] = [const { AtomicU32::new(0) }; 10];

fn hit(k: Kind, variant: usize, down: bool) {
    HEARD[k as usize * 2 + down as usize].fetch_add(1, Relaxed);
    if ON.load(Relaxed) && (down || UP.load(Relaxed)) { send(Cmd::Hit(k, variant, down, Instant::now())); }
}
fn send(c: Cmd) { if let Some(a) = AUDIO.get() { let _ = a.send(c); } }

struct Settings { on: bool, set: Set, volume: i32, tone: i32, up: bool, bell: bool }
impl Settings {
    fn file() -> PathBuf { system::config_dir().join("settings.txt") }
    fn load() -> Settings {
        let mut s = Settings { on: true, set: Set::Thock, volume: 60, tone: 100, up: true, bell: true };
        for l in std::fs::read_to_string(Self::file()).unwrap_or_default().lines() {
            let Some((k, v)) = l.split_once('=') else { continue };
            match k {
                "on" => s.on = v == "true",
                "up" => s.up = v == "true",
                "bell" => s.bell = v == "true",
                "set" => s.set = Set::find(v).unwrap_or(s.set),
                "volume" => s.volume = v.parse().unwrap_or(s.volume).clamp(0, 100),
                "tone" => s.tone = v.parse().unwrap_or(s.tone).clamp(70, 130),
                _ => {}
            }
        }
        s
    }
    fn save(&self) {
        let t = format!("on={}\nset={}\nvolume={}\ntone={}\nup={}\nbell={}\n", self.on, self.set.info().id, self.volume, self.tone, self.up, self.bell);
        let _ = std::fs::create_dir_all(system::config_dir());
        if let Err(e) = std::fs::write(Self::file(), t) { eprintln!("Key Sounds: settings not saved: {e}"); }
    }
    fn load_sounds(&self) { send(Cmd::Load(self.set, self.tone as f64 / 100.0, self.bell)); }
}

pub struct App { s: Settings, tray: TrayIcon, items: Vec<CheckMenuItem> }

impl App {
    fn new() -> App {
        let mut items = vec![];
        let mut check = |id: String, text: &str| { let i = CheckMenuItem::with_id(id, text, true, false, None); items.push(i.clone()); i };
        let (menu, volume, tone) = (Menu::new(), Submenu::new("Volume", true), Submenu::new("Tone", true));
        let line = PredefinedMenuItem::separator;
        for v in VOLUMES { volume.append(&check(format!("volume={v}"), &format!("{v}%"))).unwrap(); }
        for (n, v) in TONES { tone.append(&check(format!("tone={v}"), n)).unwrap(); }
        menu.append_items(&[&check("on".into(), "Sounds on"), &line()]).unwrap();
        for s in ALL { menu.append(&check(format!("set={}", s.info().id), &format!("{}  ({})", s.info().name, s.info().note.to_lowercase()))).unwrap(); }
        menu.append_items(&[&line(), &volume, &tone, &check("up".into(), "Sound on key release"), &check("bell".into(), "Bell on Return"),
            &check("login".into(), "Open at login"), &line(), &MenuItem::with_id("quit", "Quit Key Sounds", true, None)]).unwrap();
        let s = Settings::load();
        let tray = TrayIconBuilder::new().with_id("key-sounds").with_title("Key Sounds").with_tooltip("Key Sounds").with_icon(picture(s.on)).with_menu(Box::new(menu)).build().expect("tray icon");
        let app = App { s, tray, items };
        app.show();
        send(Cmd::Volume(app.s.volume as f32 / 100.0));
        app.s.load_sounds();
        app
    }

    fn show(&self) {   // ticks in the menu follow the settings
        ON.store(self.s.on, Relaxed); UP.store(self.s.up, Relaxed);
        for i in &self.items {
            i.set_checked(match i.id().0.split_once('=') {
                Some(("set", v)) => v == self.s.set.info().id,
                Some(("volume", v)) => v == self.s.volume.to_string(),
                Some(("tone", v)) => v == self.s.tone.to_string(),
                _ => match i.id().0.as_str() { "on" => self.s.on, "up" => self.s.up, "bell" => self.s.bell, _ => system::login() },
            });
            if i.id() == "bell" { i.set_enabled(self.s.set.info().bell); }
        }
        let _ = self.tray.set_icon(Some(picture(self.s.on)));
    }

    pub fn clicked(&mut self, id: &str) -> bool {   // false: quit
        let mut preview = false;
        match id.split_once('=') {
            Some(("set", v)) => { self.s.set = Set::find(v).unwrap(); self.s.load_sounds(); preview = true; }
            Some(("volume", v)) => { self.s.volume = v.parse().unwrap(); send(Cmd::Volume(self.s.volume as f32 / 100.0)); preview = true; }
            Some(("tone", v)) => { self.s.tone = v.parse().unwrap(); self.s.load_sounds(); preview = true; }
            _ => match id {
                "on" => self.s.on = !self.s.on,
                "up" => self.s.up = !self.s.up,
                "bell" => { self.s.bell = !self.s.bell; self.s.load_sounds(); }
                "login" => system::set_login(!system::login()),
                _ => return false,
            },
        }
        self.s.save(); self.show();
        if preview { send(Cmd::Preview(self.s.up)); }
        true
    }
}

fn picture(on: bool) -> Icon { Icon::from_rgba(icon::rgba(64, on), 64, 64).unwrap() }

pub fn run(probe: Option<(u64, String)>) {
    if !system::only_copy() { return; }
    let _ = AUDIO.set(audio::start());
    let app = App::new();
    keys::start(hit);
    if let Some((secs, file)) = probe {   // for tests: run for a while, then say what was heard and played
        std::thread::spawn(move || {
            std::thread::sleep(Duration::from_secs(secs));
            let n: Vec<String> = KINDS.iter().map(|k| format!("\"{k:?}\": [{}, {}]", HEARD[*k as usize * 2 + 1].load(Relaxed), HEARD[*k as usize * 2].load(Relaxed))).collect();
            let t = format!("{{{}, \"played\": {}, \"peak\": {:.3}, \"opened\": {}, \"waited\": {}}}\n", n.join(", "), audio::PLAYED.load(Relaxed), f32::from_bits(audio::PEAK.load(Relaxed)), audio::OPENED.load(Relaxed), audio::WAITED.load(Relaxed));
            std::fs::write(file, t).unwrap();
            std::process::exit(0);
        });
    }
    system::menu_loop(app);
}
