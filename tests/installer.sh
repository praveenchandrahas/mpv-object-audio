#!/usr/bin/env bash
# The installer without a network: a stand-in `curl` serves a made-up release list. Checks which release and file it picks, that a file with the
# wrong sha256 is refused, and that a failed run leaves an existing install as it was.
set -euo pipefail
I="$(cd "$(dirname "$0")/.." && pwd)/scripts/object-audio-install.sh"
T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT
export T
OA="$T/home/.local/opt/mpv-object-audio"
mkdir -p "$T/bin" "$OA/bin"; echo old > "$OA/bin/mpv"
cat > "$T/bin/curl" <<'SH'
#!/usr/bin/env bash
out=; while [ $# -gt 1 ]; do [ "$1" != -o ] || out=$2; shift; done
echo "$1" >> "$T/urls"
if [ -n "$out" ]; then echo "not the real file" > "$out"; else cat "$T/releases.json"; fi
SH
printf '#!/bin/sh\nexit 0\n' > "$T/bin/unzip"; printf '#!/bin/sh\necho x86_64\n' > "$T/bin/uname"; chmod +x "$T/bin/"*
python3 - > "$T/releases.json" <<'PY'
import json
def rel(tag, name, draft=False, pre=False):
    names = [name.replace("linux-x86_64", "windows-x86_64"), name]
    return {"tag_name": tag, "draft": draft, "prerelease": pre,
            "assets": [{"name": n, "browser_download_url": "https://example.invalid/" + tag + "/" + n, "digest": "sha256:" + "0" * 64} for n in names]}
app = "mpv-omniphony-%s-linux-x86_64.AppImage"
print(json.dumps([rel("v0.9.0", "liborender-v0.9.0-linux-x86_64.zip"), rel("mpv-v0.9.1", app % "v0.9.1", draft=True),
                  rel("mpv-v0.9.0-beta", app % "v0.9.0-beta", pre=True), rel("mpv-v0.8.0", app % "v0.8.0"), rel("mpv-v0.7.0", app % "v0.7.0")]))
PY
set +e; out=$(env -u OA_HOME -u OA_MPV_TAG HOME="$T/home" PATH="$T/bin:$PATH" bash "$I" 2>&1); rc=$?; set -e
fail() { echo "FAIL $*"; echo "$out"; exit 1; }
[ "$rc" -ne 0 ] || fail "a file with the wrong sha256 was accepted"
picked=$(tail -1 "$T/urls")
[ "$picked" = https://example.invalid/mpv-v0.8.0/mpv-omniphony-v0.8.0-linux-x86_64.AppImage ] || fail "picked $picked"
echo "PASS picks the newest stable player release"
grep -q "does not match the sha256" <<<"$out" || fail "no sha256 message"
echo "PASS refuses a file with the wrong sha256"
[ "$(cat "$OA/bin/mpv")" = old ] && [ "$(ls "$T/home/.local/opt")" = mpv-object-audio ] && [ ! -e "$T/home/.local/bin" ] || fail "a failed run changed something"
echo "PASS a failed run leaves the installed version alone"
