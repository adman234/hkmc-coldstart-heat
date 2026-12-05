#!/system/bin/sh
# Wheel-key probe. READ-ONLY: changes nothing on the head unit. It records how the steering
# wheel Mute button reaches Android (key layout files, input devices, key events, audio state)
# so we can tell whether the button can be remapped to play/pause by a NEMESIS package.
# Output goes to a folder "wheel-key-probe" on the USB stick the script runs from.
export PATH=/sbin:/vendor/bin:/system/sbin:/system/bin:/system/xbin:$PATH
export LD_LIBRARY_PATH=/vendor/lib:/system/lib
WAIT=75     # seconds of live capture: press the wheel Mute button during this window

# --- find a writable folder on the USB stick ---
OUT=
try() { [ -d "$1" ] && mkdir -p "$1/wheel-key-probe" 2>/dev/null && : > "$1/wheel-key-probe/.w" 2>/dev/null && { rm -f "$1/wheel-key-probe/.w"; OUT="$1/wheel-key-probe"; return 0; }; return 1; }
SELF=${0%/*}
try "$SELF" || {
    while read -r _dev _mp _fs _rest; do
        case "$_fs" in vfat|exfat|ntfs|sdfat|texfat|fuseblk|msdos) case "$_mp" in */emulated*|*/sdcard*|/data*|/system*) ;; *) try "$_mp" && break;; esac;; esac
    done < /proc/mounts
}
[ -n "$OUT" ] || for _d in /storage/usb* /mnt/usb* /mnt/media_rw/*; do try "$_d" && break; done
[ -n "$OUT" ] || { OUT=/data/nemesis/wheel-key-probe; mkdir -p "$OUT"; }
R=$OUT/report.txt
say() { echo "$*" >> "$R"; echo "probe: $*"; }
sec() { echo "" >> "$R"; echo "===== $* =====" >> "$R"; }
run() { sec "$*"; sh -c "$*" >> "$R" 2>&1; }

: > "$R"
say "wheel-key-probe started; output folder $OUT"
say "script path: $0"

run "date; uptime; id"
run "getprop | grep -E 'ro.build|ro.product|ro.hmg|ro.boot'"
run "uname -a"
run "grep -E ' /system | / | /data ' /proc/mounts"
sec "is /system writable by file mode (no remount attempted)"
[ -w /system/usr/keylayout ] && say "/system/usr/keylayout writable now" || say "/system/usr/keylayout NOT writable now (a package would need to remount rw)"

# --- key layout files ---
run "ls -l /system/usr/keylayout /system/usr/keychars /data/system/devices/keylayout /system/usr/idc"
mkdir -p "$OUT/keylayout"
for f in /system/usr/keylayout/*.kl /data/system/devices/keylayout/*.kl; do [ -f "$f" ] && cp "$f" "$OUT/keylayout/" 2>/dev/null; done
run "grep -n -iE 'MUTE|MEDIA_PLAY|^key 37 |^key 0x25 ' /system/usr/keylayout/*.kl"
run "md5sum /system/usr/keylayout/*.kl"

# --- input devices and which key layout each one uses ---
run "cat /proc/bus/input/devices"
run "ls -l /dev/input"
run "getevent -p"
run "dumpsys input"

# --- who handles the key: window focus, audio state, media button receivers ---
run "dumpsys window windows | grep -E 'mCurrentFocus|mFocusedApp'"
run "dumpsys activity | grep -E 'mFocusedActivity|mResumedActivity'"
run "dumpsys audio"
run "dumpsys media.audio_flinger | head -n 60"
run "getprop | grep -iE 'key|mute|micom'"
run "ps | grep -iE 'micom|keydisp|modemanager|inputpolicy|mediabutton'"

# --- live capture: press the wheel Mute button now ---
sec "LIVE CAPTURE (press the wheel Mute button during the next ${WAIT}s)"
dumpsys audio > "$OUT/audio-before.txt" 2>&1
logcat -c 2>/dev/null
getevent -lt > "$OUT/getevent-labels.txt" 2>&1 &
G1=$!
getevent -t > "$OUT/getevent-raw.txt" 2>&1 &
G2=$!
say "capture window open: ${WAIT}s. Press wheel Mute 3 times with music playing, then 3 times with music paused. Press Volume Up once as a control."
sleep "$WAIT"
kill "$G1" "$G2" 2>/dev/null
dumpsys audio > "$OUT/audio-after.txt" 2>&1
logcat -d -v threadtime > "$OUT/logcat-full.txt" 2>/dev/null
grep -iE 'key|mute|micom|dispatch|media|audio' "$OUT/logcat-full.txt" > "$OUT/logcat-keys.txt" 2>/dev/null
say "capture window closed. getevent lines: $(wc -l < "$OUT/getevent-raw.txt" 2>/dev/null)"
say "done. Take the stick out and send me the wheel-key-probe folder."
sync 2>/dev/null
exit 0
