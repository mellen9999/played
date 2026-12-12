#!/usr/bin/env bash
# a wrong cover is worse than no cover: the catalog lookup must only take the
# song it was asked for, and the picture a song was heard with must be the one
# that lands in the file. offline: the catalog is a local http.server.
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
COVER="$HERE/../lib/played-cover"
TMP=$(mktemp -d)
SERVER=""
cleanup() { [[ -n "$SERVER" ]] && kill "$SERVER" 2>/dev/null; rm -rf "$TMP"; }
trap cleanup EXIT

# file:// art is only read from under home
export HOME="$TMP/home" XDG_CACHE_HOME="$TMP/cache"
mkdir -p "$HOME" "$TMP/www"

assert_eq() {
  if [[ "$1" == "$2" ]]; then printf '  ok   %s\n' "$3"
  else printf '  FAIL %s\n        got:  %q\n        want: %q\n' "$3" "$1" "$2"; exit 1; fi
}

echo "pick_cover:"
pick() {
  python3 - "$COVER" "$@" <<'EOF'
import json, sys
from importlib.machinery import SourceFileLoader
m = SourceFileLoader("played_cover", sys.argv[1]).load_module()
results, artist, title, length = json.loads(sys.argv[2]), sys.argv[3], sys.argv[4], float(sys.argv[5])
print(m.pick_cover(results, artist, title, length) or "none")
EOF
}
hit() { printf '{"title":"%s","title_short":"%s","duration":%s,"artist":{"name":"%s"},"album":{"cover_xl":"%s","md5_image":"%s"}}' "$2" "$2" "$3" "$1" "$4" "${5-x}"; }
assert_eq "$(pick "[$(hit "Duran Duran" "Ordinary World" 340 u1)]" "Duran Duran" "Ordinary World" 340)" u1 "the song asked for"
assert_eq "$(pick "[$(hit "Someone Else" "Ordinary World" 340 u1)]" "Duran Duran" "Ordinary World" 340)" none "another artist's song of that name"
assert_eq "$(pick "[$(hit "Duran Duran" "Ordinary World (Live)" 340 u1)]" "Duran Duran" "Ordinary World" 340)" none "a live cut is another release"
assert_eq "$(pick "[$(hit "Linkin Park" "Crawling - 2009 Remaster" 209 u1)]" "Linkin Park" "Crawling" 209)" u1 "remaster noise ignored"
assert_eq "$(pick "[$(hit "Beyonce" "Deja Vu" 240 u1)]" "Beyoncé" "Déjà Vu" 240)" u1 "accents folded"
assert_eq "$(pick "[$(hit "Duran Duran" "Ordinary World" 400 u1)]" "Duran Duran" "Ordinary World" 340)" none "a minute too long"
assert_eq "$(pick "[$(hit "Duran Duran" "Ordinary World" 340 u1 ""),$(hit "Duran Duran" "Ordinary World" 340 u2)]" "Duran Duran" "Ordinary World" 340)" u2 "placeholder art skipped"
assert_eq "$(pick "[$(hit "MXV" "Wander" 200 u1)]" "MXV & mölly" "Wander" 200)" u1 "lead artist of a collab"
assert_eq "$(pick "[$(hit "坂本龍一" "夜" 200 u1)]" "久石譲" "夜" 200)" none "other scripts are compared, not ignored"

if ! python3 -c 'import mutagen' 2>/dev/null; then
  echo "  skip (python mutagen missing): embed tests"
  echo "all cover tests passed"
  exit 0
fi

echo "embed:"
tone() { ffmpeg -nostdin -v error -f lavfi -i sine=frequency=440:duration=2 -c:a libopus -b:a 64k "$1" -y; }
# noise, so the file is big enough to be believed a picture
image() { ffmpeg -nostdin -v error -f lavfi -i "color=c=$1:s=256x256,noise=alls=40" -frames:v 1 "$2" -y; }
has_pic() { python3 -c 'import sys; from mutagen.oggopus import OggOpus; print("yes" if OggOpus(sys.argv[1]).get("metadata_block_picture") else "no")' "$1"; }
run() { local rc=0; "$COVER" "$@" 2>/dev/null || rc=$?; echo "rc=$rc"; }

image red "$HOME/red.png"
tone "$TMP/a.opus"
assert_eq "$(run "$TMP/a.opus" --art-url "file://$HOME/red.png")" $'player\nrc=0' "the art it was heard with"
assert_eq "$(has_pic "$TMP/a.opus")" yes "picture is in the file"

tone "$TMP/b.opus"; before=$(sha256sum < "$TMP/b.opus")
assert_eq "$(run "$TMP/b.opus")" "rc=1" "nothing to go on: no cover"
assert_eq "$(sha256sum < "$TMP/b.opus")" "$before" "and the file is untouched"
assert_eq "$(run "$TMP/b.opus" --art-url "file:///etc/hostname")" "rc=1" "a file outside home is not read"
assert_eq "$(run "$TMP/missing.opus" --art-url "file://$HOME/red.png")" "rc=2" "missing file"
assert_eq "$(run "$TMP/b.opus" --mpris-url "file://$HOME/red.png" --cache-key old)" $'player\nrc=0' "old flags still work"

echo "catalog:"
PORT=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
image blue "$TMP/www/cover.png"
printf '{"data":[%s]}' "$(hit "Duran Duran" "Ordinary World" 340 "http://127.0.0.1:$PORT/cover.png")" > "$TMP/www/search"
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$TMP/www" >/dev/null 2>&1 &
SERVER=$!
for _ in $(seq 50); do python3 -c "import socket; socket.create_connection(('127.0.0.1', $PORT), 0.2)" 2>/dev/null && break; sleep 0.1; done
export PLAYED_CATALOG_URL="http://127.0.0.1:$PORT/search"

tone "$TMP/c.opus"
assert_eq "$(run "$TMP/c.opus" --artist "Duran Duran" --title "Ordinary World" --length-sec 338)" $'catalog\nrc=0' "looked up when it has no art"
assert_eq "$(has_pic "$TMP/c.opus")" yes "picture is in the file"
tone "$TMP/d.opus"
assert_eq "$(run "$TMP/d.opus" --artist "Duran Duran" --title "Rio" --length-sec 338)" "rc=1" "no match in the catalog: no cover"
assert_eq "$(run "$TMP/d.opus" --art-url "file://$HOME/gone.png" --artist "Duran Duran" --title "Ordinary World")" $'catalog\nrc=0' "dead art url falls back to the catalog"

echo "all cover tests passed"
