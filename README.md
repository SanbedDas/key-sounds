# Key Sounds

Plays a keyboard sound on every key you press, on Mac, Windows and Ubuntu.

Sounds: Mechanical, Clacky, Buckling Spring, Linear, Creamy, Thocky, Soft Dome, Low Profile, Typewriter, Electric Typewriter. They are all generated in `src/lib.rs`; there are no recordings.

The app reads only which key was pressed, to pick a sound. It keeps and sends nothing.

## Install

**Windows 10 or 11:** run `KeySounds-Setup.exe` from the [latest release](../../releases/latest). It isn't signed, so Windows may warn you: choose More info, then Run anyway. The icon appears near the clock, sometimes behind the ^ arrow.

**Ubuntu 22.04 or later:** download `KeySounds.deb` from the [latest release](../../releases/latest), then:

```bash
sudo apt install ./KeySounds.deb
```

Open Key Sounds from the app list. The icon appears in the top bar.

**Mac (macOS 15 or later):** needs Rust, Xcode's command line tools and an "Apple Development" signing certificate, which keeps the permission below across rebuilds.

```bash
./mac/build-app.sh
```

Then turn on Key Sounds in System Settings → Privacy & Security → Input Monitoring.

## Code

| Where | What |
|---|---|
| `src/lib.rs` | the sounds, shared by all three systems |
| `src/app.rs`, `audio.rs`, `keys_*.rs`, `system_*.rs` | the Windows and Ubuntu app |
| `src/listen.rs` | Ubuntu's key reader, the only part that may see the keyboard; it never says which key was pressed |
| `mac/` | the Mac menu bar app, in Swift, playing the Rust sounds |
| `tests/`, `.github/workflows/` | builds and tests on Windows and Ubuntu |

To add a sound, add it to `Set` and `INFO` in `src/lib.rs`, then describe its key press and release in `render`: `noise` is an impact and `modes` are the resonances after it. `--render <folder>` writes every sound as a WAV.

To release, make the release on GitHub, then attach the tested files:

```bash
gh workflow run build.yml -f release=v1.2.0
```
