# Key Sounds

A Mac menu bar app that plays a keyboard sound on every key you press.

Sounds: Mechanical, Clacky, Buckling Spring, Linear, Creamy, Thocky, Soft Dome, Low Profile, Typewriter, Electric Typewriter. They are all generated in `mac/Sounds.swift`; there are no recordings.

## Install

```bash
./build-app.sh
```

This builds the app, installs it in `~/Applications` and starts it. It needs macOS 15 or later, Xcode's command line tools and an "Apple Development" signing certificate, which keeps the permission below across rebuilds.

Then turn on Key Sounds in System Settings → Privacy & Security → Input Monitoring. The app reads only which key was pressed, to pick a sound. It keeps and sends nothing.

## Add a sound

Add a case to `SoundSet` with its name, note and loudness, then its key press and release in `render`. `noise` is an impact and `modes` are the resonances after it.

Checks: `KeySounds --render <folder>` writes every sound as a WAV, `--audio-test` plays silently, `--shot <file.png>` draws the panel.
