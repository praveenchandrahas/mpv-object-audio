# Changelog

## [Unreleased]

- Films on a network mount or an http address use a disk cache: up to 10 minutes ahead instead of 512 MB, and what has played stays for seeking back. Only when the disk has room for the film plus 20 GB; local files are unchanged. `OBJECT_AUDIO_CACHE=0` turns it off. Checked with stand-ins (`tests/cache.sh`) and with this mpv build playing a real film without video or sound output; not yet watched on the projector.
- The wrapper hands 3D films to `mpv-object-audio-3d` (mpv-3d-framepacking) when that is on PATH: 3D Blu-rays with an MVC playlist, files named SBS/OU/TAB/MVC, and files named 3D that carry a stereo tag or a second MVC view. Only those are probed, so 2D films start as before. `--2d` (or `OBJECT_AUDIO_3D=0`) plays a film here, `--3d` hands it over. Without the 3D player nothing changes. Checked: the decisions on 14 real and made-up inputs with stand-in players; the hand-over itself not yet watched on the projector.
- A 3D film opened with no terminal (from Dolphin) starts in Konsole, so mpv's keys work on the leased projector; Konsole stays open only on an error. `file://` URLs from a file manager are accepted.
- The launcher and the Dolphin menu list Blu-ray ISO types (`application/x-cd-image`, `application/x-iso9660-image`, `application/vnd.efi.iso`). The installer still does not make itself the default handler.

## [0.2.0] - 2026-12-20

Second packaged pre-release. Experimental. The installer of 0.1.0 compiles mpv and is expected to fail now that mpv-omniphony needs a newer libplacebo than Ubuntu ships; use this version instead.

- The installer no longer compiles mpv. It downloads the mpv-omniphony AppImage that upstream publishes (releases `mpv-v*` of mgth/Omniphony) and unpacks it. mpv-omniphony moved to mpv 0.42, which needs libplacebo 7.387 to build; neither Ubuntu 24.04 nor 26.04 ships it. `OA_MPV_TAG` pins a player release; `OA_JOBS` is gone, and `deps` prints a short list without compilers.
- Downloads are compared with the sha256 GitHub publishes. A new version is tested next to the installed one and replaces it only when the engine and all three bridges load; the replaced version is kept in `previous/`.
- The test tone (installer, `status`, `--oa-check`) is now Dolby Digital. The engine does not open its bridges for plain PCM, so the old test passed even when every bridge was refused, which engine 0.8.0 does below a folder that another account may write. The installer prints the `chmod` for that case.
- The wrapper passes `--target-colorspace-hint-strict=no`, so that its BT.1886 and 60 nit target also apply with mpv 0.42 on Wayland.
- What was checked: install, upgrade, rollback, pinned older releases, a damaged download and removal in a separate home folder; then the update on the author's laptop, where an Atmos and a DTS:X clip started the object renderer without sound output or a window. Not yet checked on this version: sound through the DAC, and the picture on the projector. SDR, HDR and Dolby Vision films look darker than with the mpv 0.41 build (see the install page).

## [0.1.0] - 2026-11-01

First packaged pre-release. Experimental. The code on main at the time of tagging is packaged as it is.

- Debian package `mpv-object-audio` (Architecture: all): the `mpv-object-audio` wrapper and the installer script only, as `mpv-object-audio` and `mpv-object-audio-install` in /usr/bin. The package contains no player, no decoder and no third-party binary.
- `mpv-object-audio-install` runs the existing installer, which downloads other people's releases (Omniphony, harletty-bridge) and builds mpv-omniphony into ~/.local/opt/mpv-object-audio when YOU run it. `--dry-run` prints what it would do without downloading anything. The installer no longer copies the wrapper into ~/.local/bin when run from the package (a copy there would hide the packaged one).
- The package scripts never enable or start a service, never write into a home folder and never touch audio configuration.
