# LibreWolf

A hardware-specific Void Linux package for [LibreWolf](https://librewolf.net/),
built for `x86_64-musl` with a native GTK3 Wayland toolkit and PipeWire audio.

## Package profile

| Field | Value |
| --- | --- |
| Upstream version | `161.0` |
| Source revision | `1` |
| Package revision | `9` |
| Target | `x86_64-musl` |
| CPU baseline | Intel Skylake |
| Toolchain | LLVM / Clang / LLD 23 |
| Display backend | GTK3 Wayland |
| Audio backend | PipeWire through `pipewire-pulse` |
| Source | [LibreWolf source archive](https://librewolf.dev/librewolf/source/releases) |
| SHA-256 | `81646ff5d0fda58239270ede958bd6655f502b2e3891cc7e9ce95c33629640d3` |

The build enables LTO by default, uses sccache, and builds the browser with
`cairo-gtk3-wayland`. The installed `librewolf-wayland` launcher sets both
`MOZ_ENABLE_WAYLAND=1` and `GDK_BACKEND=wayland`, including desktop actions.

Audio is built against the PulseAudio *client protocol* because PipeWire's
`pipewire-pulse` service implements that protocol. The package depends on
PipeWire, does not enable Firefox's direct ALSA backend, and does not require
the PulseAudio sound-server daemon. Configure PipeWire's PulseAudio interface
as described in the [device profile](../../docs/hp-pavilion-x360-t0y58pa.md). The
build also installs `alsa-lib-devel` because Mozilla's configure step probes
for ALSA's pkg-config metadata even when the direct ALSA backend is disabled;
this is a build-only dependency and does not enable or require the ALSA backend
at runtime.

PGO is optional and is no longer enabled in the default build profile. The
optional CI profile-training path uses an isolated Xvfb session; that tooling
is not the display backend of the installed browser. The ordinary build keeps
the shipped application Wayland-native.

The template and all downstream patches, browser preferences, desktop
integration files and stylesheets are stored under this package directory.
The build does not fetch packaging files from another `rnicro` repository.

## Additional upstream source files

Some LibreWolf source archives omit Mozilla's host-side
`config/nsinstall.c` and `config/pathsub.c`. The build helper downloads
these files from a fixed Mozilla Gecko commit and verifies their SHA-256
before placing them in the overlaid package's `files/` directory. The pinned
commit and expected hashes are recorded in
[prepare-source-fallbacks.sh](../../maint/librewolf/scripts/prepare-source-fallbacks.sh).

Do not replace these sources with files from a moving branch. When updating
the pinned Mozilla commit, update both hashes and verify the source files
against that exact commit.

## Build

From the repository root:

```sh
git clone https://github.com/void-linux/void-packages.git ../void-packages
bash maint/build-package.sh librewolf ../void-packages
```

The shared helper verifies the template, overlays the package, prepares the
hash-verified Mozilla fallbacks, bootstraps `x86_64-musl` and builds the
browser with LTO. The generated package is placed in `dist/`.

## Maintenance

Update `version`, `_rev`, `distfiles` and `checksum` together when
changing the LibreWolf source release. Increment `revision` when package
files, patches, build options or packaging logic change without an upstream
source version change.

Before publishing a new build, review the patch set against the new source,
validate that LLVM, Clang, LLD, Rust and wasi-sdk remain compatible, and
complete a real `xbps-src` package build. Keep the browser's normal content
sandbox enabled. Review the [LibreWolf source releases](https://librewolf.net/librewolf/source/releases)
and [Void's Firefox recipe](https://github.com/void-linux/void-packages/tree/master/srcpkgs/firefox)
for upstream build-system changes.

The recipe intentionally disables extension-signature enforcement. Only
install extensions from sources you trust.
