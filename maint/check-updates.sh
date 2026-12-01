#!/usr/bin/env bash
set -Eeuo pipefail

repo_root="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
target_arch="$(printenv XBPS_TARGET_ARCH || true)"
[ -n "$target_arch" ] || target_arch=x86_64-musl
void_packages=""
check_cache=true
check_sources=true
download_cache=false

usage() {
  cat <<'EOF'
Usage: bash maint/check-updates.sh [options] [void-packages-directory]

Checks upstream releases for all nine package templates and checks binary
package upgrades in the xbps-src build root. It never edits templates.

Options:
  --download-cache  Download available binary-package upgrades into repocache
                    without installing them in the build root.
  --source-only     Only check upstream source releases.
  --cache-only      Only refresh/check cached binary dependencies.
  -h, --help        Show this help.

Environment:
  XBPS_TARGET_ARCH  x86_64 (glibc) or x86_64-musl (default: x86_64-musl)

The cache check operates on void-packages' masterdir and hostdir, not on the
host operating system. Run as an unprivileged user, as required by xbps-src.
EOF
}

while (($#)); do
  case "$1" in
    --download-cache) download_cache=true ;;
    --source-only) check_cache=false ;;
    --cache-only) check_sources=false ;;
    -h|--help) usage; exit 0 ;;
    --*) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    *)
      if [ -n "$void_packages" ]; then
        echo "Only one void-packages directory may be specified." >&2
        exit 2
      fi
      void_packages="$1"
      ;;
  esac
  shift
done

if [ "$check_cache" = false ] && [ "$check_sources" = false ]; then
  echo "Choose at most one of --source-only and --cache-only." >&2
  exit 2
fi
if [ "$download_cache" = true ] && [ "$check_cache" = false ]; then
  echo "--download-cache requires the binary cache check." >&2
  exit 2
fi
case "$target_arch" in
  x86_64|x86_64-musl) ;;
  *)
    echo "Unsupported target: $target_arch (choose x86_64 for glibc or x86_64-musl for musl)." >&2
    exit 1
    ;;
esac
if [ -z "$void_packages" ]; then
  void_packages="$repo_root/../void-packages"
fi
if [[ "$void_packages" != /* ]]; then
  void_parent="$(cd -- "$(dirname -- "$void_packages")" && pwd)"
  void_packages="$void_parent/$(basename -- "$void_packages")"
fi
if [ ! -x "$void_packages/xbps-src" ]; then
  echo "Void build tree not found: $void_packages" >&2
  echo "Clone https://github.com/void-linux/void-packages.git first." >&2
  exit 1
fi
if [ "$(id -u)" -eq 0 ]; then
  echo "Do not run this script as root; xbps-src requires an unprivileged user." >&2
  exit 1
fi

packages="aria2 brightnessctl foot labwc librewolf linux7.3 tofi velotype wlsunset"

if [ "$check_sources" = true ]; then
  echo "== Overlay local package templates =="
  for package in $packages; do
    rm -rf -- "$void_packages/srcpkgs/$package"
    mkdir -p -- "$void_packages/srcpkgs/$package"
    cp -a -- "$repo_root/srcpkgs/$package/." "$void_packages/srcpkgs/$package/"
  done

  echo
  echo "== Check upstream source releases =="
  source_failures=0
  source_updates=0
  manual_checks=0
  for package in $packages; do
    echo
    echo "--- $package ---"
    set +e
    output="$(
      cd "$void_packages"
      ./xbps-src -A "$target_arch" update-check "$package" 2>&1
    )"
    status=$?
    set -e
    printf '%s\n' "$output"

    if [ "$status" -ne 0 ]; then
      echo "ERROR: xbps-src update-check failed for $package (status $status)." >&2
      source_failures=$((source_failures + 1))
    elif grep -Fq 'NO VERSION found' <<< "$output"; then
      echo "REVIEW: upstream version was not detected automatically for $package."
      manual_checks=$((manual_checks + 1))
    elif grep -Eq -- ' -> ' <<< "$output"; then
      echo "UPDATE AVAILABLE: review $package's source URL, checksum and patches."
      source_updates=$((source_updates + 1))
    else
      echo "No upstream version change detected for $package."
    fi
  done
  echo
  echo "Source check summary: $source_updates update(s), $manual_checks manual review(s), $source_failures check failure(s)."
  if [ "$source_failures" -gt 0 ]; then
    exit 1
  fi
fi

if [ "$check_cache" = true ]; then
  if ! command -v xbps-install >/dev/null 2>&1; then
    echo "xbps-install is required. Add Void's xbps-static tools to PATH first." >&2
    exit 1
  fi

  echo
  echo "== Ensure the xbps-src build root exists =="
  (
    cd "$void_packages"
    ./xbps-src -A "$target_arch" binary-bootstrap
  )

  show_var() {
    (
      cd "$void_packages"
      ./xbps-src -A "$target_arch" show-var "$1"
    )
  }

  masterdir="$(show_var XBPS_MASTERDIR)"
  hostdir="$(show_var XBPS_HOSTDIR)"
  machine="$(show_var XBPS_MACHINE)"
  [ -n "$masterdir" ] && [ -d "$masterdir" ] || {
    echo "Could not resolve an existing XBPS masterdir: $masterdir" >&2
    exit 1
  }
  [ -n "$hostdir" ] || {
    echo "Could not resolve XBPS_HOSTDIR." >&2
    exit 1
  }
  [ -n "$machine" ] || {
    echo "Could not resolve XBPS_MACHINE for the repocache directory." >&2
    exit 1
  }

  cachedir="$hostdir/repocache-$machine"
  mkdir -p -- "$cachedir"

  echo "Build root: $masterdir"
  echo "Binary-package cache: $cachedir"
  echo
  echo "== Refresh build-root repository indexes (xbps-install -Sy) =="
  XBPS_ARCH="$target_arch" XBPS_TARGET_ARCH="$target_arch" \
    xbps-install -r "$masterdir" -c "$cachedir" -C etc/xbps.d -Sy

  echo
  echo "== Preview available upgrades in the build root (xbps-install -un) =="
  XBPS_ARCH="$target_arch" XBPS_TARGET_ARCH="$target_arch" \
    xbps-install -r "$masterdir" -c "$cachedir" -C etc/xbps.d -un

  if [ "$download_cache" = true ]; then
    echo
    echo "== Download available upgrades into repocache only (xbps-install -uDy) =="
    XBPS_ARCH="$target_arch" XBPS_TARGET_ARCH="$target_arch" \
      xbps-install -r "$masterdir" -c "$cachedir" -C etc/xbps.d -uDy
    echo "Downloaded updates are cached; they were not installed into the build root."
  fi
fi

echo
echo "Update check completed. Package templates were not modified."
