# Maintaining packages

This repository is the source of truth for all nine packages. It contains each XBPS template, patch, configuration file, package-specific test, source-preparation helper and package guide. **A build does not clone or read any other `rnicro` repository.** The old standalone repositories can be archived or deleted without removing packaging inputs from this monorepo.

The build still uses the upstream [Void `void-packages` tree](https://github.com/void-linux/void-packages) for `xbps-src`, common build helpers and dependency templates. Each application source is fetched from the official upstream URL recorded in its local package template.

## Build a package

Use the same helper locally and in GitHub Actions:

```sh
git clone https://github.com/rnicro/Monorepo.git
git clone https://github.com/void-linux/void-packages.git
cd Monorepo
bash maint/build-package.sh tofi ../void-packages
```

Replace `tofi` with `aria2`, `brightnessctl`, `labwc`, `librewolf`, `linux7.3`, `noctalia`, `velotype` or `wlsunset`. The helper validates the package, overlays its complete local directory into Void's `srcpkgs/`, prepares any pinned extra source files, bootstraps `x86_64-musl`, and copies built packages into `dist/`.

The host must have the normal tools required by `xbps-src` and a working `xbps-install`. GitHub Actions installs Void's static xbps tools automatically. To build on a non-Void host, use Void's documented [cross-build instructions](https://github.com/void-linux/void-packages#building-packages-natively-for-the-musl-c-library).

## Update a package safely

1. Read the package-local `README.<package>.md` and the upstream project's release notes.
2. Update the source version, source URL and SHA-256 together in `srcpkgs/<package>/template`. For Velotype, also update its pinned commit. For LibreWolf, update its source revision.
3. Download the official archive independently and verify its SHA-256. Never replace a checksum with a value calculated from an unverified or moving download.
4. Set `revision=1` for a new upstream version. Increment the existing revision when packaging-only changes affect the output for the same upstream version.
5. Review patches, build dependencies, target flags and package-specific tests.
6. Run `bash maint/<package>/scripts/test-template.sh`, any focused tests under that package's `maint/` directory, and a complete build with `bash maint/build-package.sh <package> ../void-packages`.

The recipes target `x86_64-musl`. Where `-march=skylake` is set, the result requires an Intel Skylake-compatible or newer CPU. Do not replace target flags with `-march=native`: GitHub's build runner is not the target laptop.

## GitHub Actions and caches

The single `.github/workflows/build.yml` workflow validates every package on pushes and pull requests. Its manual dispatch can build one selected package or all packages in a matrix; selecting `none` runs validation only.

The build workflow maintains these caches:

- **Static xbps tools:** one stable cache key for all packages, at `/opt/xbps`. Only a cache miss downloads and extracts `xbps-static`. Bump the `xbps-static` cache-key version in the shared workflow when intentionally refreshing the cached toolchain.
- **Downloaded Void packages:** `hostdir/repocache-*` stores downloaded binary packages used by xbps-src, including compiler/toolchain packages such as GCC. This is the important download cache: it is restored before bootstrap/build and reused for every package.
- **Locally built XBPS packages:** `hostdir/binpkgs` stores the repository of locally compiled packages, so package builds can reuse those outputs as dependencies.
- **Compiler objects:** `hostdir/ccache` is enabled unconditionally with `XBPS_CCACHE=1` in both the workflow and shared build helper. It reuses compiled C/C++ objects across package builds.
- **Shared cache ordering:** the package matrix is deliberately limited to one concurrent job. Each job saves a unique cache snapshot with a common restore prefix before the next package starts, so later package jobs can see binary downloads and compiled outputs created earlier in the same run. Cache keys include the exact Void `master` commit and target architecture so an incompatible package set is not reused.
- **Source archives:** cached per package. Velotype's source helper checks the pinned SHA-256 before reusing an archive.
- **Rust and browser caches:** Velotype uses the Cargo registry cache; LibreWolf's sccache/PGO data is cached separately.

On Ubuntu 24.04 GitHub-hosted runners, the shared build workflow temporarily relaxes AppArmor's unprivileged-user-namespace restriction because `xbps-src` requires rootless namespaces for its build chroot. This setting applies only to that ephemeral runner job, not to the installed Void system.

GitHub Actions caches are an optimization, not a build input. Deleting a cache must only make the next build slower, never change which source versions are selected or bypass checksum verification.

## What to update when changing the build

- Keep package-specific commands and flags in the package template or its helper.
- Keep validation, checkout, xbps installation, caching, building and artifact upload in the single `.github/workflows/build.yml` workflow.
- Keep package-specific tests close to their package under `maint/<package>/scripts/`.
- Change the shared build helper and this document together if build steps or cache paths move.
