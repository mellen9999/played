#!/usr/bin/env bash
# the whole road, offline: a fake player and a fake yt-dlp on PATH, the real
# played in between. every bug that ever lost or mislabelled a song lived in the
# joins between the parts — the candidate loop, the track change, the list
# parser — so this drives the joins: watch → queue → fetch → verify → tag → cover.
set -euo pipefail
# shellcheck disable=SC2016  # check/wait_for take their condition as a string, on purpose

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PLAYED="$HERE/../bin/played"
TMP=$(mktemp -d)
WATCHER=""
cleanup() { [[ -n "$WATCHER" ]] && kill "$WATCHER" 2>/dev/null; rm -rf "$TMP"; }
trap cleanup EXIT

export HOME="$TMP/home" STUB="$TMP/stub"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.state" XDG_CACHE_HOME="$HOME/.cache"
export PLAYED_CONFIG="$TMP/no-config" PLAYED_MUSIC_DIR="$HOME/Music" PLAYED_STATE_DIR="$TMP/state"
export PLAYED_POLL_INTERVAL=1 PLAYED_MIN_DURATION=1 PLAYED_PLAYERS=spotify
export PLAYED_CATALOG_URL="http://127.0.0.1:9/search"   # nothing listens: no network in tests
MUSIC="$PLAYED_MUSIC_DIR" STATE="$PLAYED_STATE_DIR" LOG="$TMP/state/played.log"
mkdir -p "$HOME" "$STUB" "$TMP/bin" "$MUSIC"

# ── the fakes ────────────────────────────────────────────────────────────────

cat > "$TMP/bin/playerctl" <<'EOF'
#!/usr/bin/env bash
case " $* " in
  *" -l "*) [[ -f "$STUB/player" ]] && echo spotify; exit 0 ;;
  *" metadata "*) [[ -f "$STUB/player" ]] || exit 1; cat "$STUB/player" ;;
  *) exit 1 ;;
esac
EOF

# search answers with one confident candidate; a download is a tone of that length.
# $STUB/yt-mode: ok | refuse (exit 1, as a bot check does) | empty (no results)
cat > "$TMP/bin/yt-dlp" <<'EOF'
#!/usr/bin/env bash
mode=$(cat "$STUB/yt-mode" 2>/dev/null || echo ok)
len=$(cat "$STUB/yt-len" 2>/dev/null || echo 4)
out="" url="" query=""
while (( $# )); do
  case "$1" in
    --version) date +%Y.%m.%d; exit 0 ;;
    --output) out="$2"; shift ;;
    ytsearch*) query="${1#*:}" ;;
    https://*) url="$1" ;;
  esac
  shift
done
[[ "$mode" == refuse ]] && exit 1
if [[ -n "$query" ]]; then
  [[ "$mode" == empty ]] && exit 0
  python3 -c 'import json, sys
print(json.dumps({"id": "vid12345678", "title": sys.argv[1], "duration": int(sys.argv[2]),
                  "uploader": "Label - Topic", "view_count": 2000000}))' "$query" "$len"
  exit 0
fi
[[ -n "$out" && -n "$url" ]] || exit 1
ffmpeg -nostdin -v error -f lavfi -i "sine=frequency=440:duration=$len" -c:a libopus -b:a 64k \
  "${out/'%(ext)s'/opus}" -y
EOF
chmod +x "$TMP/bin/playerctl" "$TMP/bin/yt-dlp"
export PATH="$TMP/bin:$PATH"

# ── helpers ──────────────────────────────────────────────────────────────────

ok()   { printf '  ok   %s\n' "$1"; }
fail() { printf '  FAIL %s\n' "$1"; [[ -f "$LOG" ]] && tail -25 "$LOG" | sed 's/^/        | /'; exit 1; }
check() { if eval "$2"; then ok "$1"; else fail "$1"; fi; }
wait_for() { local i; for ((i = 0; i < $2 * 5; i++)); do eval "$1" && return 0; sleep 0.2; done; return 1; }

# what the fake player reports: status, uri, artist, title, length-µs, album, track, art
play() {
  printf 'Playing\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f1\x1f%s\n' \
    "spotify:track:$(printf '%s' "$1$2" | md5sum | cut -c1-12)" "$1" "$2" 4000000 "$3" "$4" > "$STUB/player.new"
  mv "$STUB/player.new" "$STUB/player"
}
watch_start() {
  "$PLAYED" watch >/dev/null 2>&1 &
  WATCHER=$!
  wait_for "[[ -s $STATE/daemon ]]" 10 || fail "watcher did not start"
}
watch_stop() { kill -TERM "$WATCHER"; wait "$WATCHER" 2>/dev/null || true; WATCHER=""; }
tag() { ffprobe -v error -show_entries stream_tags="$2" -of default=nw=1:nk=1 "$1"; }
status_of() { awk -F'\t' -v a="$1" -v t="$2" '$2==a && $3==t {s=$5} END{print s}' "$STATE/history.tsv"; }
wanted_line() { printf '2026-01-01T00:00:00Z\tphone\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4"; }

HAVE_MUTAGEN=0; python3 -c 'import mutagen' 2>/dev/null && HAVE_MUTAGEN=1
# the dominant colour of the picture inside a file: red, blue or none
cover_colour() {
  python3 - "$1" <<'EOF'
import base64, subprocess, sys
from mutagen.flac import Picture
from mutagen.oggopus import OggOpus
pics = OggOpus(sys.argv[1]).get("metadata_block_picture")
if not pics:
    print("none"); sys.exit()
data = Picture(base64.b64decode(pics[0])).data
r, g, b = subprocess.run(["ffmpeg", "-v", "error", "-i", "-", "-vf", "scale=1:1", "-f", "rawvideo",
                          "-pix_fmt", "rgb24", "-"], input=data, capture_output=True).stdout[:3]
print("red" if r > b else "blue")
EOF
}
# noise, so the file is big enough to be believed a picture
ffmpeg -nostdin -v error -f lavfi -i "color=c=red:s=256x256,noise=alls=40" -frames:v 1 "$HOME/red.png" -y
ffmpeg -nostdin -v error -f lavfi -i "color=c=blue:s=256x256,noise=alls=40" -frames:v 1 "$HOME/blue.png" -y

# ── 1. listening: heard songs are saved, with their own picture ──────────────

echo "watch:"
printf '2026-10-01 11:55 phone:/storage/Music/gone_band/unwanted.opus\n' > "$MUSIC/.deleted.log"
watch_start
play "Red Band" "First Song" "Red Album" "file://$HOME/red.png"
sleep 5
play "Blue Band" "Second Song" "Blue Album" "file://$HOME/blue.png"
wait_for "[[ -f $MUSIC/red_band/first_song.opus ]]" 30 || fail "a song heard to the end is saved"
ok "a song heard to the end is saved"
check "tagged from the player, not from youtube" \
  '[[ "$(tag "$MUSIC/red_band/first_song.opus" artist)" == "Red Band" && "$(tag "$MUSIC/red_band/first_song.opus" album)" == "Red Album" ]]'
if (( HAVE_MUTAGEN )); then
  # the next track is already playing when the file is written: its art must not leak in
  check "the cover is the heard song's, not the one playing now" \
    '[[ "$(cover_colour "$MUSIC/red_band/first_song.opus")" == red ]]'
else
  echo "  skip (python mutagen missing): cover checks"
fi
sleep 4
play "Gone Band" "Unwanted" "" ""
wait_for "[[ -f $MUSIC/blue_band/second_song.opus ]]" 30 || fail "the next song is saved too"
ok "the next song is saved too"
sleep 5
play "Last Band" "Cut Short" "" ""
wait_for "grep -q 'skip (deleted): Gone Band - Unwanted' $LOG" 30 || fail "a deleted song is not saved again"
check "a deleted song is not saved again" '[[ ! -e "$MUSIC/gone_band" || -z "$(ls "$MUSIC/gone_band")" ]]'
"$PLAYED" status > "$TMP/status.out" 2>&1 || true
check "status sees the watcher" 'grep -q "^watcher:  running" "$TMP/status.out" || { cat "$TMP/status.out"; false; }'
check "doctor passes" '"$PLAYED" doctor > "$TMP/doctor.out" 2>&1 || { cat "$TMP/doctor.out"; false; }'

# ── 2. stopping mid-song loses nothing ───────────────────────────────────────

sleep 5
watch_stop
check "a song playing at shutdown is written down" 'grep -q "Last Band	Cut Short" "$STATE/heard.tsv"'
check "and not fetched yet" '[[ ! -f "$MUSIC/last_band/cut_short.opus" ]]'
"$PLAYED" status > "$TMP/status.out" 2>&1 || true
check "status says the watcher is down" 'grep -q "^watcher:  NOT running" "$TMP/status.out" || { cat "$TMP/status.out"; false; }'

"$PLAYED" retry gone band unwanted > "$TMP/retry.out" 2>&1 || fail "retry finds the deleted song"
check "retry lifts the delete" '! grep -q unwanted "$MUSIC/.deleted.log"'

rm -f "$STUB/player"
watch_start
wait_for "[[ -f $MUSIC/last_band/cut_short.opus ]]" 30 || fail "the next start fetches what was owed"
ok "the next start fetches what was owed"
wait_for "[[ -f $MUSIC/gone_band/unwanted.opus ]]" 30 || fail "the un-deleted song comes back"
ok "the un-deleted song comes back"
watch_stop

# ── 3. a list: refusals wait, fields stay in their columns ───────────────────

echo "list:"
LIST="$TMP/list.tsv"
{ wanted_line "Wait Band" "One" "Album" 4000; wanted_line "Wait Band" "Two" "Album" 4000
  wanted_line "Wait Band" "Three" "Album" 4000; } > "$LIST"
echo refuse > "$STUB/yt-mode"
"$PLAYED" wanted "$LIST" >/dev/null 2>&1 || true
check "youtube refusing saves nothing" '[[ ! -d "$MUSIC/wait_band" || -z "$(ls "$MUSIC/wait_band")" ]]'
check "two failures in a row stop the pass" 'grep -q "two fetches in a row failed" "$LOG" && [[ $(wc -l < "$STATE/tries.tsv") == 2 ]]'
check "no line was written off" '[[ ! -s "$(ls "$STATE"/wanted-*.seen)" ]]'

echo ok > "$STUB/yt-mode"
"$PLAYED" wanted "$LIST" >/dev/null 2>&1 || true
check "a failed line waits its turn; the others go on" \
  '[[ -f "$MUSIC/wait_band/three.opus" && ! -f "$MUSIC/wait_band/one.opus" ]]'
awk -F'\t' -v OFS='\t' '{ $2 -= 7200; print }' "$STATE/tries.tsv" > "$STATE/tries.new" && mv "$STATE/tries.new" "$STATE/tries.tsv"
"$PLAYED" wanted "$LIST" >/dev/null 2>&1 || true
check "and is fetched once the wait is over" '[[ -f "$MUSIC/wait_band/one.opus" && -f "$MUSIC/wait_band/two.opus" ]]'

# a phone that does not know the album leaves the field empty: the length must
# still be the length, not slide into its place
{ wanted_line "Empty Band" "No Album" "" 4000; wanted_line "Empty Band" "Wrong Length" "" 60000
  wanted_line "Evil Band" "Injected" "Album" "a[\$(touch $TMP/pwned)]"; } > "$TMP/list2.tsv"
"$PLAYED" wanted "$TMP/list2.tsv" >/dev/null 2>&1 || true
check "an empty album stays empty" \
  '[[ -f "$MUSIC/empty_band/no_album.opus" && -z "$(tag "$MUSIC/empty_band/no_album.opus" album)" ]]'
check "and the length is still checked" '[[ "$(status_of "Empty Band" "Wrong Length")" == rejected ]]'
check "a number field cannot run a command" '[[ ! -e "$TMP/pwned" ]]'
"$PLAYED" retry wrong length >/dev/null 2>&1 || fail "retry finds the rejected song"
check "retry forgets a rejection" '[[ -z "$(status_of "Empty Band" "Wrong Length")" ]]'

echo "all pipeline tests passed"
