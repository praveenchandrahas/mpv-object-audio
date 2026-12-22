# Usage

## Running it

```bash
mpv-object-audio film.mkv
```

or right-click a film in Dolphin and choose **mpv-object-audio**.

Entry points: `mpv-object-audio FILE` in a terminal; the Dolphin right-click submenu "mpv-object-audio" (play,
fullscreen, play with log in Konsole, show streams); "Open with" in any KDE file dialog. It is not made the default
handler.

## Wrapper flags

The `mpv-object-audio` wrapper (`scripts/mpv-object-audio`) itself takes:

```bash
mpv-object-audio FILE...        # play
mpv-object-audio --oa-info      # show what it would run and whether the bridges load
mpv-object-audio --oa-check     # play a Dolby Digital test tone through the engine and show the engine/bridge log lines
mpv-object-audio --2d FILE      # play a 3D film here, flat, instead of handing it to the 3D player
mpv-object-audio --3d FILE      # hand it to the 3D player even if it does not look 3D
```

Any other arguments are passed straight through to the underlying mpv.

### 3D films

If [`mpv-object-audio-3d`](https://github.com/praveenchandrahas/mpv-3d-framepacking) is on your PATH, the wrapper
hands 3D films to it, so one command plays everything: the 3D player sends them to a 3D projector or TV as
frame-packed 3D, with the same engine, bridges and config folder. Without it, nothing changes. The wrapper counts as 3D:

- a Blu-ray (ISO or disc folder) with an MVC 3D playlist (checked with the 3D player's `bd3d.py info`; a few seconds for a streamed ISO);
- a file whose name says SBS, OU, TAB or MVC (HSBS, Half-SBS, Half-OU, HTAB, ...);
- a file whose name says 3D and that has a stereo tag or a second MVC view (a quick probe with the 3D player's ffprobe).

Other files are not probed, so a 2D film starts as before. With more than one file it plays them here. The 3D
player's own options (`--sbs`, `--ou`, `--tab`, `--swap`, `--keep-3d`) also hand the film over. `--2d` or
`OBJECT_AUDIO_3D=0` keeps it here.

Opened from a file manager (no terminal), a 3D film starts in a Konsole window: on a leased projector mpv takes its
keys (space, arrows, `q`) from the terminal it runs in. The window closes when the film ends, or stays open with the
error if playback fails. Blu-ray ISOs are in the launcher's file types, so Dolphin offers it under Open with; a 2D
ISO plays in the normal player, which opens Blu-ray ISOs itself.

## Environment variables

| Variable | Effect |
|---|---|
| `OA_HOME` | Install folder (default `~/.local/opt/mpv-object-audio`). |
| `OBJECT_AUDIO_DSP=0` | Skip the `eq ensure` / `eq prepare FILE` CamillaDSP profile-switching hooks before playback. |
| `OBJECT_AUDIO_CACHE=0` | Keep the cache in memory (512 MB) for films on network mounts too. |
| `OBJECT_AUDIO_CACHE_DIR` | Folder for the disk cache (default `~/.cache/mpv-object-audio`). |
| `OBJECT_AUDIO_3D=0` | Never hand 3D films to `mpv-object-audio-3d`; play everything here. |
| `OA_MPV_TAG` / `OA_OMNIPHONY_TAG` / `OA_BRIDGE_TAG` | Pin the installer to a specific player (`mpv-v*`) / Omniphony engine / harletty-bridge release, if the latest of each do not agree with one another. |
| `GITHUB_TOKEN` | Used by the installer's download step, which calls GitHub's API and can otherwise be rate-limited. |
| `THEATER_MPV_SOCK` | Overrides the IPC socket path the wrapper passes to mpv (default `${XDG_RUNTIME_DIR:-/tmp}/theater-mpv.sock`). |

## What the wrapper sets up for you

`mpv-object-audio` is a separate player from `mpv-atmos`: its own mpv binary, engine and bridges, and its own mpv
config folder `~/.config/mpv-object-audio` (a one-time copy of `~/.config/mpv`: keys, uosc, the overlay script). It
carries a video configuration tuned for a 1080p projector (VAAPI hardware decoding, `gpu-next` on Vulkan,
BT.709/BT.1886, 60 nit target peak, bt.2390 tone mapping, mitchell downscaling with linear downscaling, debanding, a
512 MiB demuxer cache). Films on a network mount or an http address get a cache on disk instead: up to 10 minutes ahead,
and everything already played for seeking back. It grows to about the film's size, is deleted when mpv closes, and is
used only when the disk has room for the whole film plus 20 GB. The DSP hooks (`eq ensure`, `eq prepare`) and the IPC socket are shared with `mpv-atmos` on
purpose, so the router and automatic profile switching keep working across both players; `OBJECT_AUDIO_DSP=0` turns
them off.

See [Install](install.md#adapting-it-to-your-system) if you need to change the display target or install folder for
your own machine — the paths and video settings above are tuned for the author's own 1080p projector.

## On-screen status and controls

The status panel and controls for mpv (press **C**) moved to
[Roomtone](https://github.com/praveenchandrahas/Roomtone) (`overlay/`), next to the status page it shares its code
path with. Install it from there.

## Optional companions

Two small mpv add-ons are built to work next to this player; neither is needed for Atmos, and neither has yet been
confirmed in a real mpv session alongside it.

- **[seekthumbs](https://github.com/praveenchandrahas/seekthumbs)**: preview thumbnails on the seek bar for a film
  library. `./seekthumbs.py install-viewer` writes into `~/.config/mpv-object-audio` by default, so it reaches films
  started with `mpv-atmos`.
- **[mpv-shelf](https://github.com/praveenchandrahas/mpv-shelf)**: a poster browser for the same library (Ctrl+b). Its
  installer adds the script and the key to `~/.config/mpv`, and to `~/.config/mpv-object-audio` if that folder exists.
  It starts films by their real file path, so the codec-profile detection of the router (Atmos, DTS:X) and the
  wrapper's per-file handling are meant to keep working; whether they do when a film is started from the shelf has
  not been checked on the rig.
