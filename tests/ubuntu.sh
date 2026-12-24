#!/bin/bash
# Installs the package on a throwaway Ubuntu machine, types on a virtual keyboard and records what is played.
# Changes the machine it runs on: for GitHub's build machines only.
[ "$CI" = true ] || { echo "only for CI"; exit 1; }
export DEBIAN_FRONTEND=noninteractive; T=$(mktemp -d); bad=""
no() { echo "FAILED: $1"; bad="$bad; $1"; }
sudo -E apt-get install -y -qq pulseaudio pulseaudio-utils libasound2-plugins python3-evdev dbus-x11 python3-dbus > /dev/null
sudo -E apt-get install -y --no-install-recommends ./dist/KeySounds.deb 2>&1 | tail -2
L=/usr/libexec/key-sounds/key-sounds-listen; stat -c '%A %U:%G' $L
[ "$(stat -c '%a %U:%G' $L)" = "2755 root:input" ] || no "key reader permissions"

sudo modprobe uinput || { sudo -E apt-get install -y -qq "linux-modules-extra-$(uname -r)" > /dev/null; sudo modprobe uinput; }
pulseaudio --start --exit-idle-time=-1; pactl load-module module-null-sink sink_name=t norewinds=1 > /dev/null 
printf 'pcm.!default pulse\nctl.!default pulse\n' > ~/.asoundrc
seat() { sudo mkdir -p /run/systemd/seats; echo "ACTIVE_UID=$1" | sudo tee /run/systemd/seats/seat0 > /dev/null; }

cat > "$T/type.py" << 'P'
import time, evdev
from evdev import UInput, ecodes as e
ui = UInput({e.EV_KEY: list(range(1, 128)) + [e.BTN_LEFT]}, name='test keyboard'); time.sleep(3)
def put(k, v): ui.write(e.EV_KEY, k, v); ui.syn(); time.sleep(0.03)
put(e.KEY_A, 1); put(e.KEY_A, 0); time.sleep(1.5)   # opens the sound output, which can take a moment
for k in [e.KEY_A, e.KEY_S, e.KEY_D, e.KEY_F] * 5: put(k, 1); put(k, 0)
for k in [e.KEY_SPACE, e.KEY_ENTER, e.KEY_BACKSPACE, e.KEY_LEFTSHIFT]: put(k, 1); put(k, 0)
put(e.KEY_G, 1); [put(e.KEY_G, 2) for _ in range(10)]; put(e.KEY_G, 0)   # held down: one sound only
put(e.BTN_LEFT, 1); put(e.BTN_LEFT, 0)                                      # a mouse button: none
time.sleep(1)
P
cat > "$T/menu.py" << 'P'
import dbus, sys, time
b = dbus.SessionBus(); n = [x for x in b.list_names() if x.startswith('org.kde.StatusNotifierItem')][0]
sni = dbus.Interface(b.get_object(n, '/StatusNotifierItem'), 'org.freedesktop.DBus.Properties')
m = dbus.Interface(b.get_object(n, sni.Get('org.kde.StatusNotifierItem', 'Menu')), 'com.canonical.dbusmenu')
def items(): 
    def walk(x, d=0):
        yield d, int(x[0]), str(x[1].get('label', '--')), int(x[1].get('toggle-state', -1))
        for c in x[2]: yield from walk(c, d + 1)
    return list(walk(m.GetLayout(0, -1, dbus.Array([], signature='s'))[1]))
for d, i, l, t in items(): print('  ' * d + ('[x] ' if t == 1 else '') + l)
for want in sys.argv[1:]:
    i = next(i for _, i, l, _ in items() if l.startswith(want)); m.Event(i, 'clicked', dbus.Int32(0, variant_level=1), dbus.UInt32(0)); time.sleep(1)
print('now ticked:', [l for _, _, l, t in items() if t == 1])
P

echo "== typing"; seat "$(id -u)"
parec -d t.monitor --format=s16le --rate=48000 --channels=1 --latency-msec=20 > "$T/rec.raw" & R=$!
dbus-run-session -- key-sounds --probe 10 "$T/a.json" & sleep 2; sudo python3 "$T/type.py"; wait %2 2>/dev/null; sleep 4; kill $R
cat "$T/a.json"
python3 - "$T" << 'P' || no "typing"
import json, sys, array
r = json.load(open(sys.argv[1] + '/a.json')); raw = open(sys.argv[1] + '/rec.raw', 'rb').read(); x = array.array('h', raw[:len(raw) // 2 * 2])
p = max(map(abs, x), default=0) / 32768; w = 240; loud = [max(map(abs, x[i:i + w])) / 32768 > 0.05 for i in range(0, len(x) - w, w)]
print('recorded peak', round(p, 3), 'over', round(len(x) / 48000, 1), 's; loud for', sum(loud) * 5, 'ms')
want = {'Normal': [22, 22], 'Space': [1, 1], 'Ret': [1, 1], 'Del': [1, 1], 'Mod': [1, 1]}
sys.exit(any(r[k] != v for k, v in want.items()) or r['played'] < 51 or not 0.05 < p < 0.7)
P

echo "== typing again after a pause, when the sound output has closed"
cat > "$T/pause.py" << 'P'
import time
from evdev import UInput, ecodes as e
ui = UInput({e.EV_KEY: list(range(1, 128))}, name='test keyboard'); time.sleep(3)
def tap(k):
    for v in (1, 0): ui.write(e.EV_KEY, k, v); ui.syn(); time.sleep(0.04)
tap(e.KEY_A); time.sleep(38); tap(e.KEY_A); time.sleep(1); open('/tmp/again', 'w').close()
for k in [e.KEY_S, e.KEY_D, e.KEY_F] * 4: tap(k)
time.sleep(1)
P
dbus-run-session -- key-sounds --probe 50 "$T/d.json" & A=$!; sleep 2; sudo python3 "$T/pause.py" & Y=$!
while [ ! -e /tmp/again ] && kill -0 $Y 2>/dev/null; do sleep 0.1; done
timeout 3 parec -d t.monitor --format=s16le --rate=48000 --channels=1 --latency-msec=20 > "$T/again.raw"; wait $A; cat "$T/d.json"
grep -q '"opened": 2' "$T/d.json" || no "the output did not close and open again"
python3 - "$T/again.raw" << 'P' || no "silent or distorted after a pause"
import array, sys
raw = open(sys.argv[1], 'rb').read(); x = array.array('h', raw[:len(raw) // 2 * 2]); p = max(map(abs, x), default=0) / 32768
print('recorded after the pause, peak', round(p, 3)); sys.exit(not 0.05 < p < 0.7)
P

echo "== someone else is at the screen: must hear nothing"; seat 4242
dbus-run-session -- key-sounds --probe 8 "$T/b.json" & sleep 1; sudo python3 "$T/type.py"; wait $!; cat "$T/b.json"; grep -q '"played": 0' "$T/b.json" || no "heard keys for another user"

echo "== menu"; seat "$(id -u)"
parec -d t.monitor --format=s16le --rate=48000 --channels=1 --latency-msec=20 > "$T/menu.raw" & R=$!
dbus-run-session -- bash -c "key-sounds --probe 14 $T/c.json & sleep 2; python3 $T/menu.py Clacky 40% Bright 'Sound on key' 'Open at login'; key-sounds; echo 'second copy left at once'; wait"
kill $R; cat "$T/c.json"
python3 - "$T/menu.raw" << 'P' || no "preview not heard, or distorted"
import array, sys
raw = open(sys.argv[1], 'rb').read(); x = array.array('h', raw[:len(raw) // 2 * 2]); p = max(map(abs, x), default=0) / 32768
print('preview recorded, peak', round(p, 3)); sys.exit(not 0.02 < p < 0.7)
P
cat ~/.config/key-sounds/settings.txt
for s in set=clacky volume=40 tone=115 up=false; do grep -qx "$s" ~/.config/key-sounds/settings.txt || no "menu: $s"; done
[ -e ~/.config/autostart/key-sounds.desktop ] || no "open at login"
grep -q '"played": 0' "$T/c.json" && no "no preview played"

ldd /usr/bin/key-sounds | grep -c '=>' ; du -h /usr/bin/key-sounds | cut -f1
sudo -E apt-get remove -y key-sounds > /dev/null; for p in /usr/bin/key-sounds /usr/libexec/key-sounds; do [ -e $p ] && no "left $p"; done
[ -z "$bad" ] && echo "all passed" || { echo "FAILED$bad"; exit 1; }
