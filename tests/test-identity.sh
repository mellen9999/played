#!/usr/bin/env bash
# the one identity rule: title variants a service bolts on must dedupe, real
# alternate recordings must not. runs the functions from bin/played itself.
set -euo pipefail
PLAYED="$(dirname "$0")/../bin/played"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

eval "$(sed -n '/^_KEY_AWK=/,/^}'"'"'$/p' "$PLAYED")"
eval "$(grep '^_OPEN_ROW=' "$PLAYED")"
eval "$(sed -n '/^_history_has() {/,/^}/p' "$PLAYED")"
eval "$(sed -n '/^_deleted_has() {/,/^}/p' "$PLAYED")"
eval "$(sed -n '/^_match_name() {/,/^}/p' "$PLAYED")"
eval "$(sed -n '/^_existing_file() {/,/^}/p' "$PLAYED")"
key() { awk -v s="$1" "$_KEY_AWK"'BEGIN{print key(s)}'; }

fail=0
same() { [[ "$(key "$1")" == "$(key "$2")" ]] && printf '  ok   same: %s | %s\n' "$1" "$2" || { printf '  FAIL should match: %s | %s\n' "$1" "$2"; fail=1; }; }
diff_() { [[ "$(key "$1")" != "$(key "$2")" ]] && printf '  ok   differ: %s | %s\n' "$1" "$2" || { printf '  FAIL should differ: %s | %s\n' "$1" "$2"; fail=1; }; }

echo "key:"
same "Crawling" "Crawling (Remastered)"
same "Crawling" "crawling_-_2009_remaster"
same "Hungry Like the Wolf" "Hungry Like The Wolf - 2009 Remaster"
same "Ordinary World" "Ordinary World (Official Music Video)"
same "Campioni" "CAMPIONI (OFFICIAL AUDIO)"
same "Come Undone" "come_undone"
same "Slide" "Slide [HD] (Lyrics) #rock"
same "Numb" "Numb (Remastered 2013)"
same "Twisted" "Twisted (2007 Remaster)"
diff_ "Crawling" "Crawling (Live)"
diff_ "Cosmos" "Cosmos (Extended Mix)"
diff_ "Numb" "Numb (Acoustic)"
diff_ "Slide" "Slide (feat. Someone)"
diff_ "Hanging On" "Hanging On (CRi Remix ⧸ Visualizer)"
diff_ "Alive" "Alive - Radio Edit"
same "1979" "1979 (Remastered 2012)"
diff_ "1979" "Zero"
# a name with nothing latin in it keeps its own script: two such titles are two songs
diff_ "Привет" "Пока"
diff_ "坂本龍一" "久石譲"
same "夜に駆ける" "夜に駆ける (Official Audio)"
same "Привет" "Привет [HD]"
# every service spells punctuation and accents its own way: none of it counts
same "Don't Stop Believin'" "Don’t Stop Believin’"
same "Rüfüs Du Sol" "RÜFÜS DU SOL"
same "Underwater" "Underwater ｜ Official Audio"
same "Wake Me Up – Radio Edit" "Wake Me Up - Radio Edit"
same "Beyoncé" "Beyoncé…"
diff_ "Don’t Stop" "Don’t Go"
[[ -n "$(key "夜に駆ける")" ]] && echo "  ok   a kana title has a key" || { echo "  FAIL kana title keys to nothing"; fail=1; }

echo "history:"
HISTORY_FILE="$TMP/history.tsv"
printf 'unknown\tLinkin Park\tCrawling\t2026-01-01T00:00:00Z\tok\n' > "$HISTORY_FILE"
printf 'youtube:abc\tDuran Duran\tOrdinary World\t2026-01-01T00:00:00Z\tok\n' >> "$HISTORY_FILE"
chk() { if _history_has "$1" "$2" "$3"; then r=has; else r=no; fi; [[ "$r" == "$4" ]] && printf '  ok   %s %s → %s\n' "$2" "$3" "$r" || { printf '  FAIL %s %s → %s (want %s)\n' "$2" "$3" "$r" "$4"; fail=1; }; }
chk "" "Linkin Park" "Crawling (Remastered)" has
chk "" "linkin park" "CRAWLING" has
chk "" "Linkin Park" "Crawling (Live)" no
chk "youtube:abc" "Nobody" "Nothing" has
chk "youtube:zzz" "Duran Duran" "Ordinary World (Official Video)" has
chk "" "Linkin Park" "Numb" no
# youtube refusing to serve a file is no verdict on the song: those rows must not
# block the next listen the way a real rejection does
printf 'unknown\tSade\tThe Sweetest Taboo\t2026-01-01T00:00:00Z\terror\n' >> "$HISTORY_FILE"
printf 'spotify:track:nc\tToto\tRosanna\t2026-01-01T00:00:00Z\tno-candidates\n' >> "$HISTORY_FILE"
printf "unknown\tGenesis\tThat's All\t2026-01-01T00:00:00Z\trejected\n" >> "$HISTORY_FILE"
chk "" "Sade" "The Sweetest Taboo" no
chk "spotify:track:nc" "Toto" "Rosanna" no
chk "" "Genesis" "That's All" has
# a full disk and a delete are not verdicts either: free the space or undo the
# delete and the song may come in
printf 'unknown\tToto\tAfrica\t2026-01-01T00:00:00Z\tdiskfull\n' >> "$HISTORY_FILE"
printf 'unknown\tToto\tHold the Line\t2026-01-01T00:00:00Z\tdeleted\n' >> "$HISTORY_FILE"
chk "" "Toto" "Africa" no
chk "" "Toto" "Hold the Line" no

echo "existing file:"
mkdir -p "$TMP/duran_duran"
touch "$TMP/duran_duran/Come Undone.opus" "$TMP/duran_duran/hungry_like_the_wolf_-_2009_remaster.opus" \
      "$TMP/duran_duran/Duran Duran - Save A Prayer (Official Audio).opus" "$TMP/duran_duran/.deleted.log"
ex() { got=$(_existing_file "$TMP/duran_duran" "Duran Duran" "$1"); [[ "${got##*/}" == "$2" ]] && printf '  ok   %s → %s\n' "$1" "${2:-none}" || { printf '  FAIL %s → %q (want %q)\n' "$1" "$got" "$2"; fail=1; }; }
ex "Come Undone" "Come Undone.opus"
ex "come undone (remastered)" "Come Undone.opus"
ex "Hungry Like the Wolf" "hungry_like_the_wolf_-_2009_remaster.opus"
ex "Save A Prayer" "Duran Duran - Save A Prayer (Official Audio).opus"
ex "Rio" ""
ex "Come Undone (Live)" ""
touch "$TMP/duran_duran/Duran Duran, CRi - Rio (CRi Remix ⧸ Visualizer).opus" "$TMP/duran_duran/Someone Else - Come Undone.opus"
ex "Rio" ""
mkdir -p "$TMP/mxv"; touch "$TMP/mxv/MXV & mölly & Courtney Storm - Wander.mp3"
got=$(_existing_file "$TMP/mxv" "MXV" "Wander"); [[ "${got##*/}" == "MXV & mölly & Courtney Storm - Wander.mp3" ]] && echo "  ok   collab prefix" || { echo "  FAIL collab prefix: $got"; fail=1; }

echo "deleted log:"
# a song deleted on purpose stays deleted — whatever machine wrote the line,
# whatever the title looked like when it was heard again
DELETED_LOG="$TMP/.deleted.log"
del() { if _deleted_has "/music/$1" "$2" "$3"; then r=deleted; else r=no; fi; [[ "$r" == "$4" ]] && printf '  ok   %s — %s → %s\n' "$2" "$3" "$r" || { printf '  FAIL %s — %s → %s (want %s)\n' "$2" "$3" "$r" "$4"; fail=1; }; }
del "terro" "terro" "Something New" no
cat > "$DELETED_LOG" <<'EOF'
2026-10-01 11:55 titan:/storage/emulated/0/Music/terro/something_new.opus
2026-11-29 09:07 titan:/storage/emulated/0/Music/veha/Swimming - Mixed.opus
2026-12-02 09:47 /home/someone/sync/music/britney_spears/gimme_more.opus
not a path at all
EOF
del "terro" "terro" "Something New" deleted
del "terro" "terro" "Something New (Official Audio)" deleted
del "terro" "terro" "Something Else" no
del "terro" "terro" "Something New (Live)" no
del "veha" "Veha" "Swimming - Mixed" deleted
del "britney_spears" "Britney Spears" "Gimme More" deleted
del "someone_else" "Someone Else" "Gimme More" no

[[ $fail == 0 ]] && echo "all ok" || { echo "FAILED"; exit 1; }
