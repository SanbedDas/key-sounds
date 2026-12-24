# Key Sounds

Plays a keyboard sound on every key you press, on Mac, Windows and Ubuntu.

Sounds: Mechanical, Clacky, Buckling Spring, Linear, Creamy, Thocky, Soft Dome, Low Profile, Typewriter, Electric Typewriter. They are all generated in `src/lib.rs`; there are no recordings.

## Install

### Windows 10 or 11

1. Download `KeySounds-Setup.exe` from the [latest release](../../releases/latest).
2. Open it. If Windows says it protected your PC, choose **More info**, then **Run anyway**. The app isn't signed, so Windows doesn't recognise it.
3. Finish the installer and leave **Start Key Sounds** ticked. It doesn't need an administrator password.
4. Find the orange key icon near the clock. If you don't see it, click the **^** arrow.
5. Click the icon to choose a sound.

**Update:** run the newer installer over the old one.  
**Remove:** Settings → Apps → Installed apps → Key Sounds → Uninstall.

### Ubuntu 22.04 or later

For Intel and AMD computers.

1. Download `KeySounds.deb` from the [latest release](../../releases/latest).
2. Open a terminal and run:

   ```bash
   cd ~/Downloads
   sudo apt install ./KeySounds.deb
   ```

3. Open **Key Sounds** from the app list.
4. Click the orange key icon in the top bar to choose a sound.

**Update:** install the newer `KeySounds.deb` the same way, then quit Key Sounds from its menu and open it again.  
**Remove:** `sudo apt remove key-sounds`

### Mac (macOS 15 or later)

For Apple silicon and Intel Macs.

1. Download `KeySounds.dmg` from the [latest release](../../releases/latest).
2. Open it and drag **Key Sounds** onto **Applications**.
3. Open Key Sounds from Applications. macOS blocks it the first time, because Apple hasn't checked the app. Choose **Done**.
4. Go to System Settings → Privacy & Security, scroll down to the message about Key Sounds, choose **Open Anyway** and confirm.
5. Click the keyboard icon in the menu bar, then **Open Settings**, and turn on **Key Sounds** under Input Monitoring. If macOS offers to quit and reopen it, accept.
6. Click the icon again to choose a sound. If typing is still silent, choose **Restart App**.

**Update:** choose **Quit** from the icon, then repeat steps 1 to 4 with the newer file, replacing the old app. If typing goes silent, remove Key Sounds from Input Monitoring with the **–** button, add it again with **+**, and restart it.  
**Remove:** choose **Quit** from the icon, then move Key Sounds from Applications to the Trash.

<details>
<summary>Build it yourself instead</summary>

You need Apple's command line tools (`xcode-select --install`) and [Rust](https://rustup.rs). Choose **Code → Download ZIP** on this page, open the ZIP, then run:

```bash
cd ~/Downloads/key-sounds-main
zsh mac/build-app.sh
```

This installs Key Sounds in the Applications folder inside your home folder and starts it. Continue from step 5.

</details>

### No sound?

- Choose a sound from the icon. You should hear a short preview.
- If you don't, check the volume, both in Key Sounds and on the computer.
- If you hear the preview but not your typing, check that Key Sounds is turned on. On a Mac, also check step 5.

The first key after a pause can sound slightly late, because the app closes its sound output after 30 seconds without typing.

## Privacy

Key Sounds uses each key press only to pick a sound. It saves and sends nothing you type. On Ubuntu, a small helper reads the keyboard and tells the app only what kind of key was pressed, never which letter.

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
gh workflow run build.yml -f release=v1.2.1   # Windows and Ubuntu
./mac/build-app.sh --dmg && gh release upload v1.2.1 dist/KeySounds.dmg
```

## License

[MIT](LICENSE)
