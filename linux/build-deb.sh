#!/bin/bash
# Builds dist/KeySounds.deb. Needs Rust, pkg-config and libasound2-dev.
set -e
cd "$(dirname "$0")/.."; V=$(sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml | head -1)
cargo build --release --locked
T=$(mktemp -d); chmod 755 "$T"; D=$T/DEBIAN; mkdir -p "$D" dist
install -Dm755 target/release/key-sounds "$T/usr/bin/key-sounds"
install -Dm755 target/release/key-sounds-listen "$T/usr/libexec/key-sounds/key-sounds-listen"
install -Dm644 linux/key-sounds.desktop "$T/usr/share/applications/key-sounds.desktop"
install -Dm644 linux/key-sounds.svg "$T/usr/share/icons/hicolor/scalable/apps/key-sounds.svg"
cat > "$D/control" << C
Package: key-sounds
Version: $V
Architecture: $(dpkg --print-architecture)
Maintainer: SanbedDas <143322264+SanbedDas@users.noreply.github.com>
Section: utils
Priority: optional
Depends: libc6 (>= 2.35), libasound2 | libasound2t64
Recommends: pipewire-alsa | libasound2-plugins, gnome-shell-extension-appindicator
Description: Keyboard sounds as you type
 An icon near the clock with ten sounds, from mechanical switches to typewriters.
C
# Only the key reader may see the keyboard, and it never says which key was pressed (src/listen.rs).
cat > "$D/postinst" << 'C'
#!/bin/sh
set -e
if [ "$1" = configure ]; then
  chown root:input /usr/libexec/key-sounds/key-sounds-listen
  chmod 2755 /usr/libexec/key-sounds/key-sounds-listen
fi
C
chmod 755 "$D/postinst"
dpkg-deb --root-owner-group --build "$T" dist/KeySounds.deb; rm -rf "$T"
