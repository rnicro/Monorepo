# rnicro Void packages

An XBPS source-package collection for Void Linux. The recipes are maintained in this repository and use Void's standard `srcpkgs/<package>/` layout.

**This repository contains the complete package-specific source of truth for its nine packages.** Templates, patches, configuration, tests, helpers and guides live here; builds do not depend on the former standalone `rnicro` package repositories. It is not an offline or fully self-contained build system: builds also use the upstream Void `void-packages` tree (`xbps-src`, shared build helpers and dependency templates) and fetch the upstream source archives declared by each template.

## Packages

| Package | Purpose | Guide |
| --- | --- | --- |
| [aria2](srcpkgs/aria2/) | CLI-only downloader; OpenSSL and Skylake tuning | [README](srcpkgs/aria2/README.aria2.md) |
| [brightnessctl](srcpkgs/brightnessctl/) | Brightness and LED control utility | [README](srcpkgs/brightnessctl/README.brightnessctl.md) |
| [labwc](srcpkgs/labwc/) | Stacking Wayland compositor; wlroots 0.20 | [README](srcpkgs/labwc/README.labwc.md) |
| [librewolf](srcpkgs/librewolf/) | Native Wayland browser build | [README](srcpkgs/librewolf/README.librewolf.md) |
| [linux7.3](srcpkgs/linux7.3/) | Device-specific Linux kernel and headers | [README](srcpkgs/linux7.3/README.linux7.3.md) |
| [noctalia](srcpkgs/noctalia/) | Customizable Wayland desktop shell | [README](srcpkgs/noctalia/README.noctalia.md) |
| [tofi](srcpkgs/tofi/) | Wayland launcher; Meson and LTO | [README](srcpkgs/tofi/README.tofi.md) |
| [velotype](srcpkgs/velotype/) | Native Rust/GPUI Markdown editor | [README](srcpkgs/velotype/README.velotype.md) |
| [wlsunset](srcpkgs/wlsunset/) | Wayland colour-temperature utility | [README](srcpkgs/wlsunset/README.wlsunset.md) |

All recipes target `x86_64-musl`. Packages using `-march=skylake` require an Intel Skylake-compatible or newer CPU. The custom `linux7.3` configuration is for the HP Pavilion x360 Convertible T0Y58PA; read its package guide before installing it on other hardware.

## Reference device profile

The application set is built around the HP Pavilion x360 T0Y58PA: Intel Skylake Core i3-6100U, 4 GiB DDR3, Intel HD Graphics 520, Intel Wireless 3165, Realtek RTL810xE Ethernet, Intel HDA audio, and ELAN touch input. Wayland applications use labwc, Noctalia, tofi, wlsunset and the Wayland-only Velotype build. Audio-capable desktop applications are configured for PipeWire; LibreWolf uses PipeWire's PulseAudio-protocol compatibility service rather than a PulseAudio sound server.

See [the HP Pavilion x360 profile](docs/hp-pavilion-x360-t0y58pa.md) for the hardware mapping, BFQ/HDD and ext4 tuning, zram profile, package choices and PipeWire session setup.

## Build with GitHub Actions

Open **Actions → Build Void packages → Run workflow**. Choose one package or `all`; choosing `none` runs validation only. Every run checks upstream package versions and refreshes/downloads available binary dependencies during **Validate package sources**, before any build starts. Pushes and pull requests also run these checks. Package builds run one at a time so each package can restore the shared cache updated during validation and by earlier builds. Manual builds publish every available successful `.xbps` artifact as a public GitHub Release pre-release, even when another selected package fails. The workflow remains failed if any package build fails; release notes list selected packages with no artifact. If no package produces an artifact, no release is created. The same artifacts are attached to the Actions run for 14 days.

The separate **Check package and build-cache updates** workflow is retained for daily scheduled checks and manual runs. It performs the same upstream-version and binary-cache refresh independently of a package build.

To install a downloaded package on a compatible Void Linux system:

```sh
sudo xbps-install ./package-version_revision.x86_64-musl.xbps
```

For `linux7.3`, install the kernel and headers packages from the same build artifact and keep a known-working kernel installed until the new kernel is verified.

## Build locally

Clone this repository and the official Void build tree:

```sh
git clone https://github.com/rnicro/repo.git
git clone https://github.com/void-linux/void-packages.git
cd repo
bash maint/build-package.sh tofi ../void-packages
```

Replace `tofi` with the required package name. The same helper is used by CI. It validates and overlays the local recipe, prepares any pinned extra source inputs, runs `xbps-src` for `x86_64-musl`, and places the generated packages in `dist/`. See [package maintenance](docs/MAINTAINING.md) for source updates, checksums, revisions, tests and package-specific notes.

## Repository layout

- `srcpkgs/<package>/`: full XBPS template, package files, patches, config and package guide.
- `maint/build-package.sh`: shared local and CI build entry point.
- `maint/<package>/scripts/`: package validation and source preparation helpers.
- `.github/workflows/build.yml`: validation, pre-build updates, package builds and public release publishing.
- `.github/workflows/check-updates.yml`: separate scheduled/manual updater (retained).
- `examples/<package>/`: optional runtime configuration examples.
- `docs/MAINTAINING.md`: maintenance and cache policy.

For packaging conventions, follow the official Void Linux [contribution guide](https://github.com/void-linux/void-packages/blob/master/CONTRIBUTING.md) and [XBPS manual](https://github.com/void-linux/void-packages/blob/master/Manual.md).
