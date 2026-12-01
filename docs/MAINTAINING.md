# Maintaining packages

This repository is the source of truth for all ten package recipes. It contains each XBPS template, patch, configuration file, package-specific test, and source-preparation helper. **A build does not clone or read any other `rnicro` package repository.** The required external build inputs remain the upstream Void `void-packages` tree and the source archives specified by each package.

The build still uses the upstream [Void `void-packages` tree](https://github.com/void-linux/void-packages) for `xbps-src`, common build helpers and dependency templates. Each application source is fetched from the official upstream URL recorded in its local package template.

## Build a package

Use the same helper locally and in GitHub Actions:

```sh
git clone https://github.com/rnicro/repo.git
git clone https://github.com/void-linux/void-packages.git
cd repo
# musl target
XBPS_TARGET_ARCH=x86_64-musl bash maint/build-package.sh tofi ../void-packages

# glibc target
XBPS_TARGET_ARCH=x86_64 bash maint/build-package.sh tofi ../void-packages
```

Replace `tofi` with `aria2`, `brightnessctl`, `dwl`, `foot`, `labwc`, `librewolf`, `linux7.3`, `velotype` or `wlsunset`. Void names the glibc x86_64 target `x86_64` and its musl target `x86_64-musl`. The helper validates the package, overlays its complete local directory into Void's `srcpkgs/`, prepares pinned source inputs, and copies architecture-suffixed packages into `dist/`. Running it once per target keeps both ABI outputs in the same directory.

The host must have the normal tools required by `xbps-src` and a working `xbps-install`. GitHub Actions installs Void's static xbps tools automatically. For other host/target combinations, follow Void's current `xbps-src` cross-build guidance.

## Update a package safely

1. Review the package template and the upstream project's release notes.
2. Update the source version, source URL and SHA-256 together in `srcpkgs/<package>/template`. For Velotype, also update its pinned commit. For LibreWolf, update its source revision.
3. Download the official archive independently and verify its SHA-256. Never replace a checksum with a value calculated from an unverified or moving download.
4. Set `revision=1` for a new upstream version. Increment the existing revision when packaging-only changes affect the output for the same upstream version.
5. Review patches, build dependencies, target flags and package-specific tests.
6. Run `bash maint/<package>/scripts/test-template.sh`, any focused tests under that package's `maint/` directory, and a complete build with `bash maint/build-package.sh <package> ../void-packages`.

The recipes target both `x86_64` (glibc) and `x86_64-musl` (musl). Void uses `x86_64`—not `x86_64-glibc`—as its glibc XBPS target. The workflow can build either ABI or both; caches and artifacts are kept separate. Where `-march=skylake` is set, the result requires an Intel Skylake-compatible or newer CPU. Do not replace target flags with `-march=native`: GitHub's build runner is not the target laptop. C/C++ templates inherit Void's baseline build flags and add `-march=skylake -mtune=skylake -fno-plt`; dwl tracks the upstream 0.10 development line with a pinned source timestamp in its XBPS snapshot version, while leaving the executable's upstream `0.10-dev` version string unchanged; Meson packages enable LTO where supported. Tofi additionally uses `-Os` because its small launcher prioritizes executable size. LibreWolf keeps its default LTO build with optional PGO, Velotype uses Rust release optimization with `target-cpu=skylake`, and the kernel uses its normal optimized kernel build with target-specific `KCFLAGS`.

## GitHub Actions and caches

`.github/workflows/build.yml` validates local templates, prepares binary dependency caches, and dispatches the selected package builds; `.github/workflows/build-abi.yml` runs one ABI's package matrix. Validation does not clone Void or install xbps tools because its checks are local. Manual dispatch selects one package or all packages, plus `glibc`, `musl` or `both`; selecting package `none` runs validation only. ABI-specific preparation jobs refresh the corresponding binary dependency caches before package builds. Successful manual builds publish the compiled `.xbps` files as public GitHub Release pre-releases.

The build workflow maintains these caches:

- **Static xbps tools:** one stable cache key for all packages, at `/opt/xbps`. Only a cache miss downloads and extracts `xbps-static`. Bump the `xbps-static` cache-key version in the shared workflow when intentionally refreshing the cached toolchain.
- **Downloaded Void packages:** `hostdir/repocache-*` stores downloaded binary packages used by xbps-src, including compiler/toolchain packages such as GCC. `maint/check-updates.sh` checks only binary dependencies from the configured Void repositories: it refreshes the build chroot's repository indexes with `xbps-install -Sy`, previews available upgrades with `xbps-install -un`, and, when passed `--download-cache`, downloads available upgrades with `xbps-install -uDy` into this cache. It does not run `xbps-src update-check` for this repository's packages. `-Sy` refreshes repository metadata; it does not itself upgrade or download package archives.
- **Locally built XBPS packages:** `hostdir/binpkgs` stores the repository of locally compiled packages, so package builds can reuse those outputs as dependencies.
- **Compiler objects:** `hostdir/ccache` is enabled unconditionally with `XBPS_CCACHE=1` in both the workflow and shared build helper. It reuses compiled C/C++ objects across package builds.
- **Shared cache ordering:** a preparation job refreshes repository indexes and pre-downloads binary upgrades separately for each selected ABI. Package jobs are serialized within each ABI lane, so each job saves its additions before the next package restores the same ABI-specific cache prefix. When `both` is selected, the glibc and musl lanes run concurrently because their caches are separated by target architecture. Keys include the exact Void `master` commit and target architecture.
- **Source archives:** cached per package. Velotype's source helper checks the pinned SHA-256 before reusing an archive.
- **Rust and browser caches:** Velotype uses the Cargo registry cache; LibreWolf's sccache/PGO data is cached separately.

On Ubuntu 24.04 GitHub-hosted runners, the shared build workflow temporarily relaxes AppArmor's unprivileged-user-namespace restriction because `xbps-src` requires rootless namespaces for its build chroot. This setting applies only to that ephemeral runner job, not to the installed Void system.

GitHub Actions caches are an optimization, not a build input. Deleting a cache must only make the next build slower, never change which source versions are selected or bypass checksum verification.

## What to update when changing the build

- Keep package-specific commands and flags in the package template or its helper.
- Keep dispatch, validation and publication in `.github/workflows/build.yml`; keep the per-ABI package matrix, checkout, xbps installation, caching, building and artifact upload in `.github/workflows/build-abi.yml`.
- Keep package-specific tests close to their package under `maint/<package>/scripts/`.
- Change the shared build helper and this document together if build steps or cache paths move.

## Check binary build dependencies

The dependency-cache check is intentionally separate from upstream source-version discovery. This repository does not automatically run xbps-src update-check for its own packages (aria2, brightnessctl, dwl, foot, labwc, LibreWolf, linux7.3, tofi, Velotype or wlsunset). Update those templates deliberately by reviewing upstream releases and verifying source checksums.

The cache checker runs xbps-src binary-bootstrap if required, asks xbps-src show-var for the target masterdir and host cache, refreshes only that build root's repositories with xbps-install -Sy, and previews available binary dependency upgrades with xbps-install -un. This includes toolchain/build dependencies such as GCC; it does not update the host operating system or install upgrades into the build root.

To pre-download available binary dependency upgrades into the shared repocache without installing them, use:

```sh
bash maint/check-updates.sh --download-cache ../void-packages
```

The build workflow runs this mode in a separate preparation job for each selected ABI before package builds. It does not perform upstream version checks for repository packages.

## Public package downloads

The manual **Build Void packages** workflow waits for every selected package job to finish, then publishes the `.xbps` files that were uploaded successfully. A failed package does not discard artifacts from other matrix jobs: the workflow remains failed, while the release is marked partial and lists selected packages with no artifact. If no package produces an artifact, no release is created. Each release is a pre-release with a unique build tag and contains the unique `.xbps` package files collected from the per-package build artifacts. Duplicate filenames are included once; conflicting files with the same package filename stop publication instead of silently replacing one another.

Download the files from the repository's **Releases** page. Install each package only on a system with the matching libc ABI: `x86_64` for glibc or `x86_64-musl` for musl. Use `sudo xbps-install ./package-file.xbps` on the compatible Void system. These are standalone package files, not a signed XBPS repository; dependencies still need to be available from configured Void repositories or supplied as package files. Install matching kernel and headers outputs together. The publishing job needs `contents: write` permission; other workflow jobs remain read-only.
