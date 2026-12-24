#!/bin/zsh
# Builds "Key Sounds.app" (menu bar only), installs it in ~/Applications and starts it. --no-open: don't start it.
set -e
V="$(sed -n 's/^version = "\(.*\)"/\1/p' "${0:A:h:h}/Cargo.toml" | head -1)"
M="${0:A:h}"; DIR="${M:h}"; NAME="Key Sounds"; ID=com.keysounds.app; OS=15.0
T="$(mktemp -d "${TMPDIR:-/tmp}/keysounds.XXXX")"; APP="$T/$NAME.app"; INST="$HOME/Applications/$NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$T/AppIcon.iconset"
cd "$DIR"; MACOSX_DEPLOYMENT_TARGET=$OS cargo build --release --lib   # the sounds
xcrun swiftc -O -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macos$OS" -import-objc-header "$M/keysounds.h" "$M/Sounds.swift" "$M/KeySounds.swift" "$DIR/target/release/libkeysounds.a" -o "$APP/Contents/MacOS/KeySounds"
swift "$M/make-icon.swift" "$T/icon.png"
for s in 16 32 128 256 512; do
  sips -z $s $s "$T/icon.png" --out "$T/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$T/icon.png" --out "$T/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$T/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" << PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>$ID</string>
  <key>CFBundleExecutable</key><string>KeySounds</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$V</string>
  <key>CFBundleVersion</key><string>$(date +%Y%m%d%H%M%S)</string>
  <key>LSMinimumSystemVersion</key><string>$OS</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PL
# a development certificate keeps the Input Monitoring permission across rebuilds; without one, macOS asks again after each build
if security find-identity -v -p codesigning | grep -q "Apple Development"; then SIGN="Apple Development"; else SIGN=-; fi
codesign --force -s "$SIGN" "$APP"
for p in $(pgrep -x KeySounds); do   # stop the installed copy only
  [[ "$(ps -p "$p" -o comm=)" == "$INST/Contents/MacOS/KeySounds" ]] && { kill "$p" 2>/dev/null || true; }
done
sleep 0.5; mkdir -p "$HOME/Applications"; rm -rf "$INST"; ditto "$APP" "$INST"; rm -rf "$T"
[[ "$1" == "--no-open" ]] || open "$INST"
echo "Installed $INST"
[[ "$SIGN" != - ]] || echo "If you updated: remove Key Sounds from Input Monitoring and add it again, as macOS sees each build as a new app."
