#!/usr/bin/env bash
# When the wrapper uses the disk cache: network files with room for them, nothing else. A stand-in player and stand-in stat/df; plays nothing.
set -euo pipefail
W="$(cd "$(dirname "$0")/.." && pwd)/scripts/mpv-object-audio"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/oa/bin" "$T/bin" "$T/net"
printf '#!/bin/bash\nprintf "%%s\\n" "$@"\n' > "$T/oa/bin/mpv"
cat > "$T/bin/stat" <<'SH'
#!/bin/bash
case "$*" in
  "-f -L -c %T -- "*/net/*) echo fuseblk ;;
  "-f "*) echo "${CACHE_FS:-ext2/ext3}" ;;
  *) echo 60000000000 ;;          # a 60 GB film
esac
SH
printf '#!/bin/bash\nprintf "Avail\\n%%s\\n" "$FREE_GB"\n' > "$T/bin/df"
chmod +x "$T/oa/bin/mpv" "$T/bin/"*
: > "$T/net/film.mkv"; : > "$T/local.mkv"
check() {   # check on|off WHAT [VAR=value ...] -- ARGS...
  local want=$1 what=$2 got=off env=(); shift 2
  while [ "$1" != -- ]; do env+=("$1"); shift; done; shift
  out=$(env PATH="$T/bin:$PATH" OA_HOME="$T/oa" XDG_CACHE_HOME="$T/cache" OBJECT_AUDIO_DSP=0 OBJECT_AUDIO_3D=0 FREE_GB=150 "${env[@]}" bash "$W" "$@" 2>/dev/null)
  ! grep -qx -- --cache-on-disk=yes <<<"$out" || got=on
  [ $got = off ] || grep -qx -- --cache-secs=600 <<<"$out" || { echo "FAIL $what: a disk cache with no limit"; exit 1; }
  [ $got = "$want" ] || { echo "FAIL $what: disk cache $got, wanted $want"; exit 1; }
  echo "PASS disk cache $want: $what"
}
check on "a film on a network mount" -- "$T/net/film.mkv"
check on "a local intro, then a film on a network mount" -- "$T/local.mkv" '--{' --aid=2 "$T/net/film.mkv" '--}'
check on "an http address" -- http://127.0.0.1:8686/dav/x/film.mkv
check off "a local file" -- "$T/local.mkv"
check off "not enough room for the film" FREE_GB=80 -- "$T/net/film.mkv"
check off "not enough room for a film of unknown size" FREE_GB=110 -- http://127.0.0.1:8686/dav/x/film.mkv
check off "a cache folder in memory" CACHE_FS=tmpfs -- "$T/net/film.mkv"
check off "OBJECT_AUDIO_CACHE=0" OBJECT_AUDIO_CACHE=0 -- "$T/net/film.mkv"
