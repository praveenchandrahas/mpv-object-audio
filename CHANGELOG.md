# Changelog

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
