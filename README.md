# played

[![lint](https://github.com/mellen9999/played/actions/workflows/lint.yml/badge.svg)](https://github.com/mellen9999/played/actions/workflows/lint.yml)

Auto-archive music you actually listen to.

`played` watches your music player and quietly downloads tracks you finished — to opus files, properly tagged, with cover art, in your library. It's a personal listening-history archiver, not a bulk ripper. Only what you heard, only after you heard most of it.

```
$ played status
played 0.3.0 (v0.3.0)

watcher:  running
playing:  Flume — Skin (Playing, spotify)
music:    /home/you/Music (4.1G used, 212G free)
waiting:  0 heard but not fetched yet

7 days:    saved 41 · already had 12 · rejected 1 · deleted by you 2   (97% of new songs saved)
30 days:   saved 163 · already had 58 · rejected 4 · deleted by you 5   (97% of new songs saved)
all time:  saved 347 · already had 96 · rejected 9 · deleted by you 7   (97% of new songs saved)
```

Spotify Wrapped tells you what you played. `played` *keeps* it. Build a personal library of music you've actually committed to over time, with no manual curation. Survives lost subscriptions, removed tracks, and country-locked catalogs.

## is it for me?

You'll get the most out of `played` if you stream music on Linux and miss having a local library.

It needs:

- **Linux with a desktop session.** macOS and Windows don't have MPRIS — the player-agnostic protocol `played` listens on — so it can't run there.
- **A music player that exposes MPRIS.** Spotify (desktop), spotifyd, mpd (with mpDris2), VLC, Strawberry, Rhythmbox, GNOME Music, Mopidy, Clementine, Tauon, Amberol, audacious, lollypop. Run `playerctl --list-all` to see what's exposed on your system. **Spotify Web Player in a browser is not exposed** — use the desktop client.
- **Internet.** Downloads come from YouTube via yt-dlp. A song heard while offline is not lost: it waits and is fetched later.
- **Disk.** ~5 GB per ~500 tracks at default quality.

## install

`played` is a bash script + two small Python helpers. Install the deps, then drop the files into `~/.local`.

### 1. dependencies

| distro | command |
|---|---|
| Arch / Manjaro | `sudo pacman -S bash playerctl yt-dlp ffmpeg util-linux python python-mutagen` |
| Debian / Ubuntu / Mint | `sudo apt install bash playerctl yt-dlp ffmpeg util-linux python3 python3-mutagen` |
| Fedora | `sudo dnf install bash playerctl yt-dlp ffmpeg util-linux python3 python3-mutagen` |
| openSUSE | `sudo zypper install bash playerctl yt-dlp ffmpeg util-linux python3 python3-mutagen` |
| Alpine | `sudo apk add bash playerctl yt-dlp ffmpeg util-linux python3 py3-mutagen` |
| Void | `sudo xbps-install -S bash playerctl yt-dlp ffmpeg util-linux python3 python3-mutagen` |
| NixOS | add `bash playerctl yt-dlp ffmpeg util-linux python3 python3Packages.mutagen` to your config |

A few caveats:

- **Fedora** users need [RPM Fusion](https://rpmfusion.org/) for a full ffmpeg.
- If your distro packages a stale yt-dlp (>3 months old), prefer `pipx install yt-dlp`. YouTube changes break old yt-dlp builds.

### 2. played itself

```sh
git clone https://github.com/mellen9999/played
cd played
make user-install
played init
systemctl --user enable --now played
played doctor
```

That's it. `played` is now running in the background and will save tracks as you finish them. `played doctor` checks every part of the setup; if a line says `FAIL`, the line under it is the command that fixes it.

#### Arch: PKGBUILD

The repo ships a PKGBUILD if you'd rather install via pacman:

```sh
git clone https://github.com/mellen9999/played
cd played
makepkg -si
played init
systemctl --user enable --now played
```

#### Headless / always-on

If you want `played` to keep running when you're logged out (e.g. on a home server with mpd):

```sh
sudo loginctl enable-linger $USER
```

## first run

Play a song you like and let it finish. When the next track starts, the previous one shows up under your music dir as a tagged opus file. To force a download for whatever's playing right now:

```sh
played download
```

To see how it has been doing, and what it saved:

```sh
played status
played history
played history search flume
```

## uninstall

```sh
systemctl --user disable --now played
cd played
make user-uninstall
rm -rf ~/.config/played ~/.local/state/played
```

Your music dir is left alone.

## configure

`~/.config/played/config.sh` — plain bash, sourced on each run. Run `played config edit` to open it in `$EDITOR`.

```sh
MUSIC_DIR="$HOME/Music"          # where downloads go
THRESHOLD=80                     # percent of the track you actually listened to (time, not position) before saving
MIN_DURATION_SEC=30              # skip intros, skits, ads
MAX_DURATION_SEC=600             # skip DJ sets, mixes (10 min)
QUALITY=opus                     # best | opus | opus-compact
SCORE_THRESHOLD=70               # 0-100; how confident the YT match must be
DURATION_TOLERANCE_SEC=5         # reject downloads >5s off Spotify length
DURATION_TOLERANCE_WIDE_SEC=15    # ...but allow this much when the match score is >= WIDE_MIN_SCORE
WIDE_MIN_SCORE=65
SEARCH_LIMIT=10                  # YT search candidates per track
EMBED_COVER=1                    # 1 to embed cover art, 0 to skip
POLL_INTERVAL=3                  # MPRIS poll seconds
PLAYERS="spotify spotifyd"       # MPRIS player names, priority order
# ALERT_CMD="notify-send played" # run with one sentence when saves keep failing
# DRY_RUN=1                      # log what would save, don't download
```

Every setting also has a `PLAYED_*` environment variable that overrides the file (e.g. `PLAYED_THRESHOLD=90 played watch`).

After changing the config:

```sh
played init
systemctl --user restart played
```

### custom music dir

The service is only allowed to write inside your music dir. Set `MUSIC_DIR` in the config, then run the two commands above: `played init` tells the service about the new folder.

### getting told when it breaks

`played` can't save a song if YouTube changes and your yt-dlp is too old, and you won't notice a song that quietly didn't arrive. Set `ALERT_CMD` to any command that takes a sentence, and it runs — at most once a day — when 10 of the last 20 new songs were rejected, or songs have been waiting more than a day to be fetched:

```sh
ALERT_CMD="notify-send played"
```

### from your phone

A phone cannot run this daemon, but it can say what it heard. Anything that appends a
line to `MUSIC_DIR/.wanted` gets fetched here, with the same search, scoring and
verification as a local listen:

```
2026-09-29T02:41:07Z	youtube-music	Duran Duran	Ordinary World	Duran Duran	340241
```

utc time, source, artist, title, album, duration in ms — tab separated; album may be
empty. Share the music folder with syncthing, let the phone append, and enable the watcher:

```sh
played init
systemctl --user enable --now played-wanted.path played-wanted.timer
```

`played` never edits `.wanted`; each line is settled once (tracked in the state dir), so
the file stays append-only on both ends and never conflicts. Downloads land in the same
folder and sync back to the phone.

A ready-made phone side for the Unihertz Titan 2 lives in
[titan-hooks](https://github.com/mellen9999/titan-hooks).

## deleting songs

Delete a song and it stays deleted — hearing it again will not bring it back:

```sh
played delete                      # the song playing right now
played delete ~/Music/flume/skin.opus
```

The file is removed and its name goes in `MUSIC_DIR/.deleted.log`. That log lives in the
music folder, so if you sync the folder, a delete on any machine counts on all of them.
Anything else that deletes songs (a file manager action, a phone app) can append to it too:
one line per song, ending in the deleted file's path.

Changed your mind, or want a rejected song tried again:

```sh
played retry flume skin
```

## quality

| `QUALITY=` | what you get |
|---|---|
| `best` | zero re-encode — webm/m4a native; best fidelity, larger files |
| `opus` *(default)* | opus 192k; passthrough if YT serves opus, one transcode if not |
| `opus-compact` | opus 128k; smaller files, audible loss vs `opus` |

YouTube usually serves opus 160k for popular tracks. `opus` keeps that as-is; `opus-compact` re-encodes 160k → 128k.

## how it picks the right version

When a track ends played-past-threshold, `played` writes it down, then asks YouTube for 10 candidates and scores each:

| weight | factor | what it rewards |
|---|---|---|
| 40% | duration match | within ±5s of Spotify's reported length |
| 25% | title match | clean artist + title; penalized ×0.5 for `remix`/`live`/`extended`/`demo` words not in the original |
| 25% | uploader trust | `Topic` channels (label auto-uploads) and the artist's own channel > VEVO > known labels > random uploaders |
| 7%  | popularity | view count, broad bands |
| 3%  | freshness | newer uploads slightly preferred |

If no candidate scores ≥ `SCORE_THRESHOLD` (default 70), nothing is saved — saving the wrong version is worse than not saving. After download, the file's actual duration is re-checked. If it's >`DURATION_TOLERANCE_SEC` off Spotify's, the file is deleted and the next candidate is tried.

Tune `SCORE_THRESHOLD` to taste: 60 is permissive (more saves, more wrong matches), 90 is strict (fewer saves, cleaner library).

A song only appears in your library once it is whole: downloaded, checked, tagged, cover in place.

### when YouTube says no

Sometimes YouTube refuses to serve (a bot check, a rate limit), or the network is down. That is not a verdict on the song, so nothing is thrown away: the song stays written down and is tried again — after an hour, then two, then four, up to once a day for 30 days. Stopping or restarting `played` mid-song loses nothing either.

### cover art

The picture comes from your player, captured while the song plays. A song that arrives without one (heard on a phone, fed from a list) is looked up by artist and title in Deezer's public catalog; only an exact match is used — no cover beats a wrong cover. That lookup is the one request `played` makes besides YouTube; `EMBED_COVER=0` turns it off.

## commands

| | |
|---|---|
| `played watch` | run the daemon (default; usually invoked via systemd) |
| `played status` | is it running, what is waiting, how many songs it saved and turned away |
| `played doctor` | check the whole setup; every problem comes with the command that fixes it |
| `played download` | force-download the currently playing track |
| `played delete [FILE]` | delete the playing song (or `FILE`) and never save it again |
| `played retry WORDS` | give a rejected or deleted song another chance |
| `played wanted [FILE]` | fetch tracks another device heard (see [from your phone](#from-your-phone)); with `FILE`, settle any list in the same format |
| `played history` | list everything `played` has saved or skipped |
| `played history rejected` | the songs it could not find a good copy of |
| `played history search QUERY` | search history by artist or title |
| `played config show` | print current effective config |
| `played config edit` | open config in `$EDITOR` |
| `played init` | first-run setup; run again after changing the config |
| `played version` | print version and build |

## what's saved where

```
$MUSIC_DIR/
├── flume/
│   └── skin.opus
├── new_constellations/
│   └── hot_blooded.opus
…
```

History: `~/.local/state/played/history.tsv` — tab-separated, append-only:

```
spotify_uri	artist	title	timestamp	status	source	score	bitrate
```

`status` is one of: `ok`, `exists` (already in the library), `rejected` (no upload met the bar), `deleted` (you deleted it, so it was not saved), `error` (YouTube would not serve it), `no-candidates` (YouTube had nothing), `diskfull`. Only `ok`, `exists` and `rejected` are verdicts; after any of the others, the next listen tries again.

Songs heard but not fetched yet wait in `~/.local/state/played/heard.tsv`, in the same format as the phone list.

Dedupe compares songs, not strings: artist and title are lowercased and stripped of release
noise (`(Official Audio)`, `[HD]`, `- 2009 Remaster`, `(Lyrics)` ...) before matching, both
against history and against the files already in the artist's folder, whatever they are named.
Live, remix, acoustic and extended versions stay distinct.

Logs: `~/.local/state/played/played.log`.

## what's filtered out

Skipped automatically:

- ads (`Spotify` artist + `Advertisement` title)
- podcasts (`spotify:episode:` URIs)
- tracks shorter than `MIN_DURATION_SEC`
- tracks longer than `MAX_DURATION_SEC`
- anything you didn't actually listen to for `THRESHOLD`% of its length (seeking or a dj skipping ahead doesn't count)
- anything you deleted (see [deleting songs](#deleting-songs))

## troubleshooting

**Start here:** `played doctor`. It checks the programs, YouTube, the music folder, the service and the player, and prints the command to run for anything that is off.

**Nothing's downloading.** Run `played status`. If `watcher:` says it is not running, the line tells you how to start it. If `playing:` says nothing, your player isn't exposing MPRIS — check `playerctl --list-all`, and add its name to `PLAYERS=` in the config if it is listed there.

**`waiting:` keeps growing.** YouTube is refusing or the network is down; the songs are safe and will be fetched. If it lasts more than a day, update yt-dlp (`pipx upgrade yt-dlp` or your distro's package). If your IP is flagged, a residential VPN switch usually clears it.

**It saved the wrong version (live/remix/cover).** Raise `SCORE_THRESHOLD` toward 80–90, then `played delete` the bad file and `played retry` it.

**Nothing saved for an obscure track.** YouTube didn't have a confident match: `played history rejected` lists them. Lower `SCORE_THRESHOLD` (e.g. 60) to be more permissive at the cost of more wrong matches, then `played retry` the song. Or set `DRY_RUN=1` and re-listen to see what scored what.

**It's running but no MPRIS event ever fires.** You may not have a D-Bus session bus. On most desktop sessions this is automatic; on headless boxes, run `systemctl --user start dbus.socket` and `loginctl enable-linger $USER`.

## why YouTube and not Spotify directly?

Spotify's audio is DRM-encrypted; capturing the stream requires bypassing DRM, which is illegal in most jurisdictions and against the terms of service. YouTube hosts the same recordings — often uploaded by the labels themselves on `- Topic` channels — at comparable bitrate. `played` matches Spotify's metadata against YouTube's catalog and grabs the closest version. No DRM bypass, no audio-stream capture.

## legal

`played` downloads tracks the user actively listens to past a high threshold, sourced from YouTube via yt-dlp. Whether that's permitted depends on your jurisdiction and on YouTube's and Spotify's current terms of service. `played` does not bypass DRM and does not interact with Spotify's audio stream. You are responsible for using it within the law where you live.

## license

MIT
