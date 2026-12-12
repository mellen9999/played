#!/usr/bin/env bash
# unit test for the candidate scorer.
set -euo pipefail

MATCH="$(dirname "$0")/../lib/played-match"

assert() {
  local name="$1" expected="$2" got="$3"
  if [[ "$got" == "$expected" ]]; then
    printf '  ok   %s\n' "$name"
  else
    printf '  FAIL %s\n        got:  %q\n        want: %q\n' "$name" "$got" "$expected"
    exit 1
  fi
}

# fixture: 4 plausible candidates for "Sam Davies - Cosmos" (240s album cut)
fixture='{"id":"abc123","title":"Sam Davies - Cosmos","duration":240,"uploader":"Sam Davies - Topic","view_count":50000}
{"id":"def456","title":"Cosmos (Extended Mix)","duration":414,"uploader":"Monstercat Silk","view_count":250000}
{"id":"ghi789","title":"Sam Davies - Cosmos (Live)","duration":260,"uploader":"some random","view_count":1000}
{"id":"jkl012","title":"Cosmos by Carl Sagan","duration":300,"uploader":"Doc Channel","view_count":5000000}'

echo "scorer:"

# album cut (Topic) should pick at top
top=$(printf '%s\n' "$fixture" | "$MATCH" --artist "Sam Davies" --title "Cosmos" --length-sec 240 --threshold 70 | head -1 | cut -f3)
assert "Topic 240s album cut wins" "abc123" "$top"

# the Topic 240s candidate must score 'pick'
pick_flag=$(printf '%s\n' "$fixture" | "$MATCH" --artist "Sam Davies" --title "Cosmos" --length-sec 240 --threshold 70 | head -1 | cut -f1)
assert "winner has pick flag" "pick" "$pick_flag"

# extended mix should be rejected by duration even with high views
ext_flag=$(printf '%s\n' "$fixture" | "$MATCH" --artist "Sam Davies" --title "Cosmos" --length-sec 240 --threshold 70 | grep '^[a-z]*	[^	]*	def456' | cut -f1)
assert "extended mix flagged skip" "skip" "$ext_flag"

# wrong-song with massive views should NOT win (title penalty)
wrong=$(printf '%s\n' "$fixture" | "$MATCH" --artist "Sam Davies" --title "Cosmos" --length-sec 240 --threshold 70 | grep '^[a-z]*	[^	]*	jkl012' | cut -f1)
assert "wrong-song flagged skip" "skip" "$wrong"

# when no length is known, duration neutralizes — still picks Topic by trust+title
top_nolen=$(printf '%s\n' "$fixture" | "$MATCH" --artist "Sam Davies" --title "Cosmos" --length-sec 0 --threshold 70 | head -1 | cut -f3)
assert "no length: Topic still wins" "abc123" "$top_nolen"

# threshold tuning: at 95, even the Topic shouldn't score 'pick' for this fixture
high_thresh=$(printf '%s\n' "$fixture" | "$MATCH" --artist "Sam Davies" --title "Cosmos" --length-sec 240 --threshold 95 | head -1 | cut -f1)
assert "high threshold rejects all" "skip" "$high_thresh"

# an artist's own channel titles its uploads loosely, so the title overlap is
# poor; with no length to lean on, this exact upload scored 57.9 and nothing was
# saved. the artist's channel is as trustworthy as a Topic channel.
own='{"id":"own111","title":"The Doobie Brothers - What a Fool Believes (Official Audio)","duration":227,"uploader":"The Doobie Brothers","view_count":900000}
{"id":"fan222","title":"The Doobie Brothers: What A fool Believes (1979) Classic Rock","duration":228,"uploader":"2chann","view_count":900000}'
row=$(printf '%s\n' "$own" | "$MATCH" --artist "The Doobie Brothers" --title "What a Fool Believes" --length-sec 0 --threshold 60 | head -1)
assert "artist channel wins" "own111" "$(cut -f3 <<< "$row")"
assert "artist channel is a pick" "pick" "$(cut -f1 <<< "$row")"
fan=$(printf '%s\n' "$own" | "$MATCH" --artist "The Doobie Brothers" --title "What a Fool Believes" --length-sec 0 --threshold 60 | grep 'fan222' | cut -f1)
assert "a stranger's upload gets no lift" "skip" "$fan"

# several credited artists: the channel of the first one counts
multi='{"id":"dp1","title":"Get Lucky (Official Audio)","duration":369,"uploader":"Daft Punk","view_count":100}'
flag=$(printf '%s\n' "$multi" | "$MATCH" --artist "Daft Punk, Pharrell Williams, Nile Rodgers" --title "Get Lucky" --length-sec 369 --threshold 60 | cut -f1)
assert "lead artist's channel counts" "pick" "$flag"

# sharing a word with the artist is not being the artist
near='{"id":"nr1","title":"Get Lucky (Official Audio)","duration":369,"uploader":"Daft Punk Fans","view_count":100}'
flag=$(printf '%s\n' "$near" | "$MATCH" --artist "Daft Punk, Pharrell Williams, Nile Rodgers" --title "Get Lucky" --length-sec 369 --threshold 60 | cut -f1)
assert "a lookalike channel is not the artist" "skip" "$flag"

echo "all match tests passed"
