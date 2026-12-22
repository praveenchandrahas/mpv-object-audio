#!/usr/bin/env bash
# object-audio-install.sh: installs the Omniphony player stack and the `mpv-object-audio` command, completely independent of the existing
# mpv-atmos (own mpv build, own engine, own bridges, own mpv config folder).
#
#   object-audio-install.sh              install or update (safe to re-run; each run takes the latest releases)
#   object-audio-install.sh status       what is installed, which versions, whether the engine and bridges load
#   object-audio-install.sh remove       delete the install, the command and the menu entries (keeps ~/.config/mpv-object-audio)
#   object-audio-install.sh deps         print the apt line for the few libraries and tools it needs
#
# Nothing is compiled. Where each piece comes from (the newest release that is not a pre-release):
#   player   mpv-omniphony   mgth/Omniphony, release mpv-v*, asset mpv-omniphony-<tag>-linux-x86_64.AppImage. It carries its own FFmpeg, libplacebo
#                            and the rest, so it does not depend on the distribution's versions (needs glibc 2.38: Ubuntu 24.04 or later).
#                            It is unpacked, not run as one file: no FUSE, a normal $OA_HOME/bin/mpv, and a process that is still called mpv.
#   engine   liborender      mgth/Omniphony, release v*, asset liborender-<tag>-linux-x86_64.zip
#   bridges  3 .so files     harletty/harletty-bridge, asset harletty-bridge-<tag>-linux-x86_64.zip
# Each download is compared with the sha256 GitHub publishes for it (that catches a damaged download, not a compromised release).
# The three must match (the engine's ABI, the bridges' bridge_api); their latest releases normally do. A new version is put together in
# $OA_HOME.new and has to play a Dolby Digital test tone with the engine and all three bridges loaded; until then the installed one is not touched.
# The version it replaces is kept in $OA_HOME/previous.
# Since 0.8.0 the engine refuses bridges that another account could replace: every folder from / down to them must be writable by you (or root) only.
# The folders made here are; for the ones above them the script prints the chmod and stops, it does not change them itself.
#
# Environment: OA_HOME (default ~/.local/opt/mpv-object-audio); OA_MPV_TAG (such as mpv-v0.7.0), OA_OMNIPHONY_TAG, OA_BRIDGE_TAG: a release to
# use instead of the latest; GITHUB_TOKEN against the API's rate limit. Needs curl, unzip, python3. Nothing here touches mpv-atmos,
# ~/.config/mpv, ~/.local/share/omniphony or the CamillaDSP/router setup.
set -euo pipefail

umask 022
OA_HOME="${OA_HOME:-$HOME/.local/opt/mpv-object-audio}"; OA_HOME="${OA_HOME%/}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN="$HOME/.local/bin"
# The Debian package sets OA_SYSTEM_WRAPPER=/usr/bin/mpv-object-audio: the command is then NOT copied into ~/.local/bin (a copy there would hide the packaged one).
WRAPPER="${OA_SYSTEM_WRAPPER:-$BIN/mpv-object-audio}"
APPS="$HOME/.local/share/applications"
SVC="$HOME/.local/share/kio/servicemenus"
CONF="$HOME/.config/mpv-object-audio"
NEW="$OA_HOME.new"
REPO_OMNI=mgth/Omniphony
REPO_BRIDGE=harletty/harletty-bridge
MIME="video/x-matroska;video/mp4;video/webm;video/quicktime;video/x-msvideo;video/mpeg;video/mp2t;audio/x-matroska;audio/mpeg;audio/flac;audio/x-flac;audio/mp4;audio/ac3;audio/eac3;audio/vnd.dts;audio/vnd.dts.hd;audio/x-wav;audio/ogg;inode/directory;application/x-cd-image;application/x-iso9660-image;application/vnd.efi.iso;"

say() { printf '\n>> %s\n' "$*"; }
die() { printf '\n!! %s\n' "$*" >&2; exit 1; }

# The tools this script uses, and the libraries the player takes from the system on purpose because they belong to the machine's own drivers and
# daemons (Vulkan, VA-API, PipeWire, ALSA). libopus0 is the IAMF bridge's. socat and ffmpeg are for the router and the Dolphin menu.
DEPS_APT="curl unzip python3 libpipewire-0.3-0t64 libasound2t64 libvulkan1 libva2 libva-drm2 libva-x11-2 libva-wayland2 libopus0 socat ffmpeg"

preflight() {
    local missing=()
    [ "$(uname -m)" = x86_64 ] || die "the player is published for x86_64 Linux only (this is $(uname -m))"
    for t in curl unzip python3 sha256sum; do command -v "$t" >/dev/null 2>&1 || missing+=("$t"); done
    if [ ${#missing[@]} -gt 0 ]; then
        echo "missing tools: ${missing[*]}"
        echo "install the dependencies first:   $0 deps    (prints the apt line)"
        exit 1
    fi
    mkdir -p "$(dirname "$OA_HOME")"
}

# find_asset REPO TAG-OR-EMPTY TAG-REGEX NAME-REGEX -> prints "tag<TAB>url<TAB>sha256" of the matching asset: in release TAG, or in the newest
# release whose tag matches. (Not GitHub's "latest": mgth/Omniphony publishes the engine, v*, and the player, mpv-v*, side by side.)
find_asset() {
    local tag="$2" api="https://api.github.com/repos/$1/releases"
    if [ -n "$tag" ]; then api="$api/tags/$tag"; else api="$api?per_page=100"; fi
    curl -fsSL -H 'Accept: application/vnd.github+json' ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} "$api" | python3 -c '
import json, re, sys
tag_rx, name_rx = sys.argv[1:]
try:
    r = json.load(sys.stdin)
except ValueError:
    sys.exit("GitHub returned something that is not JSON (blocked, rate-limited or offline)")
if isinstance(r, list):
    r = [x for x in r if not x["draft"] and not x["prerelease"] and re.fullmatch(tag_rx, x["tag_name"])][:1]
    if not r:
        sys.exit("no release with a tag like " + tag_rx)
    r = r[0]
for a in r.get("assets", []):
    if re.fullmatch(name_rx, a["name"]):
        d = a.get("digest") or ""
        print(r["tag_name"], a["browser_download_url"], d[7:] if d.startswith("sha256:") else "-", sep="\t"); break
else:
    sys.exit("no asset matching " + name_rx + " in release " + r.get("tag_name", "?") + ": " + ", ".join(a["name"] for a in r.get("assets", [])))
' "$3" "$4"
}

# fetch REPO TAG-OR-EMPTY TAG-REGEX NAME-REGEX FILE -> downloads the asset to FILE, checks its sha256, prints the tag
fetch() {
    local line t url sum
    line=$(find_asset "$1" "$2" "$3" "$4") || die "could not find a release asset of $1 (GitHub unreachable, rate-limited or renamed). Set GITHUB_TOKEN to lift the rate limit."
    IFS=$'\t' read -r t url sum <<<"$line"
    curl -fsSL -o "$5" "$url" || die "download failed: $url"
    if [ "$sum" = - ]; then echo "   note: GitHub publishes no sha256 for $(basename "$url"), so it was not checked" >&2
    else echo "$sum  $5" | sha256sum -c --status || die "$(basename "$url") does not match the sha256 GitHub publishes for it. Nothing was installed; run this again."; fi
    echo "$t"
}

bridge_list() { printf '%s:%s:%s' "$1/lib/libharletty_dolby_bridge.so" "$1/lib/libharletty_dts_bridge.so" "$1/lib/libharletty_iamf_bridge.so"; }

# smoke DIR: play the test tone through DIR's mpv with DIR's engine and bridges (no sound, no window); prints the log lines that matter. Fails
# unless the engine and all three bridges were loaded. The tone must be Dolby Digital: the engine does not open its bridges for plain PCM.
smoke() {
    local out f bad=0 tone="$1/lib/test-tone.mka"
    [ -f "$tone" ] || { tone=av://lavfi:sine; echo "   (no test tone in this install, so only the engine is checked, not the bridges)"; }
    out=$("$1/bin/mpv" --no-config --ao=null --vo=null --length=1 -v --ad=orender --ad-orender-library="$1/lib/liborender.so.0" \
          --ad-orender-bridge-path="$(bridge_list "$1")" "$tone" </dev/null 2>&1 || true)
    echo "$out" | grep -E "loaded liborender|harletty-[a-z]+-bridge [0-9]|bridge skipped|orender_create failed" | head -12 | sed 's/^/   /' || true
    echo "$out" | grep -q "loaded liborender" || { echo "$out" | tail -15; return 1; }
    [ "$tone" != av://lavfi:sine ] || return 0
    for f in dolby dts iamf; do echo "$out" | grep -q "harletty-$f-bridge [0-9]" || { echo "   the $f bridge was NOT loaded"; bad=1; }; done
    return $bad
}

# one second of a 440 Hz tone, coded to Dolby Digital by the new player itself
make_tone() {
    python3 -c '
import math, struct, sys, wave
w = wave.open(sys.argv[1], "wb"); w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000)
w.writeframes(b"".join(struct.pack("<h", int(3000 * math.sin(2 * math.pi * 440 * i / 48000))) * 2 for i in range(48000)))
' "$NEW/dl/tone.wav"
    "$NEW/bin/mpv" --no-config --vo=null --o="$NEW/lib/test-tone.mka" --oac=ac3 "$NEW/dl/tone.wav" </dev/null >"$NEW/dl/tone.log" 2>&1 || true
    [ -s "$NEW/lib/test-tone.mka" ] || { tail -15 "$NEW/dl/tone.log"; die "the new player does not run or could not write the test tone, so nothing was installed"; }
}

# the folders above $OA_HOME that are yours and that a group or everybody may write (a sticky folder such as /tmp is fine)
open_folders() {
    local d; d=$(cd "$(dirname "$OA_HOME")" && pwd -P)
    while [ "$d" != / ]; do
        [ -z "$(find "$d" -maxdepth 0 -user "$(id -u)" -perm /022 ! -perm -1000)" ] || printf ' %q' "$d"
        d=$(dirname "$d")
    done
}

do_install() {
    local t_mpv t_omni t_bridge f missing
    preflight
    rm -rf "$NEW"; mkdir -p "$NEW/bin" "$NEW/lib" "$NEW/dl"
    trap 'rm -rf "$NEW"' EXIT
    say "installing into $OA_HOME (put together and tested in $NEW first)"

    say "1/5 player (mpv-omniphony release of $REPO_OMNI, about 70 MB)"
    t_mpv=$(fetch "$REPO_OMNI" "${OA_MPV_TAG:-}" 'mpv-v[0-9.]+(-[0-9]+)?' 'mpv-omniphony-.*-linux-x86_64\.AppImage' "$NEW/dl/mpv.AppImage")
    chmod +x "$NEW/dl/mpv.AppImage"
    ( cd "$NEW/dl" && ./mpv.AppImage --appimage-extract >/dev/null ) || die "could not unpack the player"
    [ -x "$NEW/dl/squashfs-root/usr/bin/mpv" ] || die "the player archive has no usr/bin/mpv (layout changed?)"
    mv "$NEW/dl/squashfs-root" "$NEW/player"
    ln -s ../player/usr/bin/mpv "$NEW/bin/mpv"
    echo "   player $t_mpv"
    missing=$(ldd "$NEW/player/usr/bin/mpv" 2>&1 | grep "not found" | sed 's/^[[:space:]]*/   /' || true)
    [ -z "$missing" ] || { echo "$missing"; die "this system lacks libraries the player needs. Install them with the line printed by: $0 deps
   (a GLIBC version in the list means the distribution is older than Ubuntu 24.04)"; }

    say "2/5 engine (liborender release of $REPO_OMNI)"
    t_omni=$(fetch "$REPO_OMNI" "${OA_OMNIPHONY_TAG:-}" 'v[0-9.]+' 'liborender-.*-linux-x86_64\.zip' "$NEW/dl/engine.zip")
    unzip -q "$NEW/dl/engine.zip" -d "$NEW/dl/engine"
    [ -f "$NEW/dl/engine/liborender.so" ] || die "the engine archive has no liborender.so at its root (layout changed?): $(ls "$NEW/dl/engine")"
    install -m 755 "$NEW/dl/engine/liborender.so" "$NEW/lib/liborender.so.0"
    [ ! -f "$NEW/dl/engine/orender.h" ] || install -m 644 "$NEW/dl/engine/orender.h" "$NEW/lib/orender.h"
    echo "   engine $t_omni"

    say "3/5 decoder bridges (release of $REPO_BRIDGE)"
    t_bridge=$(fetch "$REPO_BRIDGE" "${OA_BRIDGE_TAG:-}" 'v[0-9.]+' 'harletty-bridge-.*-linux-x86_64\.zip' "$NEW/dl/bridge.zip")
    unzip -q "$NEW/dl/bridge.zip" -d "$NEW/dl/bridge"
    for f in dolby dts iamf; do
        [ -f "$NEW/dl/bridge/libharletty_${f}_bridge.so" ] || die "bridge archive lacks libharletty_${f}_bridge.so: $(ls "$NEW/dl/bridge")"
        install -m 755 "$NEW/dl/bridge/libharletty_${f}_bridge.so" "$NEW/lib/"
    done
    echo "   bridge $t_bridge"

    say "4/5 verifying: this player loads this engine and the three bridges"
    make_tone
    rm -rf "$NEW/dl"
    if ! smoke "$NEW"; then
        f=$(open_folders)
        [ -z "$f" ] || die "not every part loaded, so nothing was installed. If the reason above is a folder that a group may write, close these folders and
   run this again (the engine does not load decoders that another account could replace):
     chmod go-w$f"
        die "not every part loaded, so nothing was installed. Likely releases that do not match: try earlier ones with OA_MPV_TAG, OA_OMNIPHONY_TAG, OA_BRIDGE_TAG"
    fi
    {
        echo "installed $(date -Is)"
        echo "player (mgth/Omniphony release) $t_mpv"
        echo "engine (mgth/Omniphony release) $t_omni"
        echo "bridge (harletty-bridge release) $t_bridge"
        "$NEW/bin/mpv" --version | head -1
    } > "$NEW/VERSIONS"

    say "5/5 installing: the player, the command and the menus"
    swap_in
    install_wrapper
    install_menus
    sed 's/^/   /' "$OA_HOME/VERSIONS"
    cat <<EOF

Done. Try:
  mpv-object-audio film.mkv          (terminal)
  right-click a film in Dolphin  ->  "mpv-object-audio"
  mpv-object-audio --oa-info         (what it runs; plays a test tone through the engine)
mpv-atmos is untouched.
EOF
    if [ -d "$OA_HOME/previous" ]; then cat <<EOF

The version this replaced is in $OA_HOME/previous. To go back to it:
  cd "$OA_HOME" && rm -rf bin lib player VERSIONS && cp -a previous/. .
EOF
    fi
    [ ! -d "$OA_HOME/src" ] || echo "
$OA_HOME/src and build.log are left from versions that compiled mpv; nothing uses them now."
}

# move the tested version into place; what was there goes to previous/ (one version back). Other files in $OA_HOME are left alone.
swap_in() {
    local f
    mkdir -p "$OA_HOME"; chmod go-w "$OA_HOME"
    if [ -e "$OA_HOME/bin/mpv" ]; then
        rm -rf "$OA_HOME/previous"; mkdir "$OA_HOME/previous"
        for f in bin lib player VERSIONS; do [ ! -e "$OA_HOME/$f" ] || mv "$OA_HOME/$f" "$OA_HOME/previous/"; done
    else
        rm -rf "${OA_HOME:?}"/{bin,lib,player,VERSIONS}      # leftovers of an install that never finished
    fi
    for f in bin lib player VERSIONS; do mv "$NEW/$f" "$OA_HOME/"; done
}

install_wrapper() {
    [ -n "${OA_SYSTEM_WRAPPER:-}" ] || [ -f "$HERE/mpv-object-audio" ] || die "mpv-object-audio (the wrapper) must sit next to this script"
    mkdir -p "$BIN" "$CONF/scripts"
    [ -n "${OA_SYSTEM_WRAPPER:-}" ] || install -m 755 "$HERE/mpv-object-audio" "$BIN/mpv-object-audio"
    [ -f "$CONF/mpv.conf" ] || printf '# mpv config for mpv-object-audio only. mpv-atmos and plain mpv read ~/.config/mpv instead.\n' > "$CONF/mpv.conf"
    # One-time snapshot of the current mpv setup (keys, the uosc on-screen UI, the overlay script) so the player feels the same. After this the two
    # folders are separate: editing one never changes the other. Nothing is overwritten on later runs.
    if [ ! -e "$CONF/.seeded" ]; then
        for f in input.conf script-opts scripts fonts; do
            if [ -e "$HOME/.config/mpv/$f" ]; then cp -an "$HOME/.config/mpv/$f" "$CONF/" 2>/dev/null || true; fi
        done
        [ -f "$CONF/scripts/mpv-atmos-overlay-off.lua" ] || { [ -f "$HERE/mpv-atmos-overlay-off.lua" ] && cp "$HERE/mpv-atmos-overlay-off.lua" "$CONF/scripts/" || true; }
        touch "$CONF/.seeded"
    fi
    return 0
}

install_menus() {
    mkdir -p "$APPS" "$SVC"
    # "Open with" entry (Dolphin, Kate, file dialogs), shown for the media types above. Not made the default handler.
    cat > "$APPS/mpv-object-audio.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=mpv-object-audio
GenericName=Object-audio media player
Comment=mpv with live Atmos/object rendering through Omniphony
Exec=$WRAPPER --force-window=yes -- %U
Icon=mpv
Terminal=false
Categories=AudioVideo;Player;
MimeType=$MIME
Actions=Log;

[Desktop Action Log]
Name=Play with log in a terminal
Exec=konsole --hold -e $WRAPPER --force-window=yes -v -- %U
EOF
    # Dolphin right-click entries. Works on Plasma 5.27 and 6; Plasma 6 only honours service menus that are executable.
    cat > "$SVC/mpv-object-audio.desktop" <<EOF
[Desktop Entry]
Type=Service
X-KDE-ServiceTypes=KonqPopupMenu/Plugin
MimeType=$MIME
Actions=oaPlay;oaFs;oaLog;oaInfo;
X-KDE-Priority=TopLevel
X-KDE-Submenu=mpv-object-audio
Icon=mpv

[Desktop Action oaPlay]
Name=Play with mpv-object-audio
Icon=media-playback-start
Exec=$WRAPPER --force-window=yes -- %U

[Desktop Action oaFs]
Name=Play fullscreen
Icon=view-fullscreen
Exec=$WRAPPER --force-window=yes --fs -- %U

[Desktop Action oaLog]
Name=Play with log in Konsole
Icon=utilities-terminal
Exec=konsole --hold -e $WRAPPER --force-window=yes -v -- %U

[Desktop Action oaInfo]
Name=Show audio streams (ffprobe) in Konsole
Icon=dialog-information
Exec=konsole --hold -e sh -c 'ffprobe -hide_banner "\$1" 2>&1 | grep -E "Input|Stream|Duration"' sh %f
EOF
    chmod +x "$SVC/mpv-object-audio.desktop" "$APPS/mpv-object-audio.desktop"
    command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APPS" 2>/dev/null || true
    for k in kbuildsycoca6 kbuildsycoca5; do command -v "$k" >/dev/null 2>&1 && { "$k" >/dev/null 2>&1 || true; break; }; done
    echo "   command: $WRAPPER   (make sure it is on PATH)"
    echo "   menus:   $APPS/mpv-object-audio.desktop, $SVC/mpv-object-audio.desktop"
    echo "   Dolphin picks the menu up on its next window; if not, log out and in once."
}

do_status() {
    [ -d "$OA_HOME" ] || { echo "not installed ($OA_HOME missing)"; exit 1; }
    cat "$OA_HOME/VERSIONS" 2>/dev/null || echo "no VERSIONS file: the last install did not finish"
    for f in "$WRAPPER" "$OA_HOME/bin/mpv" "$OA_HOME/lib/liborender.so.0" "$APPS/mpv-object-audio.desktop" "$SVC/mpv-object-audio.desktop"; do
        [ -e "$f" ] && echo "OK    $f" || echo "MISSING $f"
    done
    smoke "$OA_HOME" || true
}

do_remove() {
    rm -rf "$OA_HOME"
    [ -n "${OA_SYSTEM_WRAPPER:-}" ] || rm -f "$BIN/mpv-object-audio"
    rm -f "$APPS/mpv-object-audio.desktop" "$SVC/mpv-object-audio.desktop"
    command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APPS" 2>/dev/null || true
    echo "Removed the install, the command and the menu entries. Kept $CONF (your mpv-object-audio config)."
}

case "${1:-install}" in
    install|update) do_install ;;
    status) do_status ;;
    remove) do_remove ;;
    deps) echo "sudo apt install $DEPS_APT" ;;
    *) sed -n 2,8p "$0"; exit 2 ;;
esac
