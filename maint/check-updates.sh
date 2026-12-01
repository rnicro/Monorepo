#!/usr/bin/env bash
set -Eeuo pipefail

repo_root="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
target_arch="$(printenv XBPS_TARGET_ARCH || true)"
[ -n "$target_arch" ] || target_arch=x86_64-musl
void_packages=""
download_cache=false

usage() {
  cat <<'EOF'
Usage: bash maint/check-updates.sh [--download-cache] [void-packages-directory]

Refreshes and checks binary dependency upgrades in the xbps-src build root.
It does not check upstream versions of this repository's package templates.

Options:
  --download-cache  Download available binary dependency upgrades into repocache
                    without installing them in the build root.
  -h, --help        Show this help.

Environment:
  XBPS_TARGET_ARCH  x86_64 (glibc) or x86_64-musl (default: x86_64-musl)

The check operates on void-packages' masterdir and hostdir, not on the host
operating system. Run as an unprivileged user, as required by xbps-src.
EOF
}

while (($#)); do
  case "$1" in
    --download-cache) download_cache=true ;;
    -h|--help) usage; exit 0 ;;
    --*) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    *)
      if [ -n "$void_packages" ]; then
        echo "Only one void-packages directory may be specified." >&2; exit 2; fi
      void_packages="$1" ;;
  esac
  shift
done

case "$target_arch" in
  x86_64|x86_64-musl) ;;
  *) echo "Unsupported target: $target_arch (choose x86_64 for glibc or x86_64-musl for musl)." >&2; exit 1 ;;
esac
if [ -z "$void_packages" ]; then void_packages="$repo_root/../void-packages"; fi
if [[ "$void_packages" != /* ]]; then
  void_parent="$(cd -- "$(dirname -- "$void_packages")" && pwd)"
  void_packages="$void_parent/$(basename -- "$void_packages")"
fi
if [ ! -x "$void_packages/xbps-src" ]; then
  echo "Void build tree not found: $void_packages" >&2
  echo "Clone https://github.com/void-linux/void-packages.git first." >&2; exit 1; fi
if [ "$(id -u)" -eq 0 ]; then
  echo "Do not run this script as root; xbps-src requires an unprivileged user." >&2; exit 1; fi
if ! command -v xbps-install >/dev/null 2>&1; then
  echo "xbps-install is required. Add Void's xbps-static tools to PATH first." >&2; exit 1; fi

echo "== Ensure the xbps-src build root exists =="
( cd "$void_packages"; ./xbps-src -A "$target_arch" binary-bootstrap )

show_var() { ( cd "$void_packages"; ./xbps-src -A "$target_arch" show-var "$1" ); }
masterdir="$(show_var XBPS_MASTERDIR)"
hostdir="$(show_var XBPS_HOSTDIR)"
machine="$(show_var XBPS_MACHINE)"
[ -n "$masterdir" ] && [ -d "$masterdir" ] || { echo "Could not resolve an existing XBPS masterdir: $masterdir" >&2; exit 1; }
[ -n "$hostdir" ] || { echo "Could not resolve XBPS_HOSTDIR." >&2; exit 1; }
[ -n "$machine" ] || { echo "Could not resolve XBPS_MACHINE for the repocache directory." >&2; exit 1; }
cachedir="$hostdir/repocache-$machine"
mkdir -p -- "$cachedir"
echo "Build root: $masterdir"
echo "Binary dependency cache: $cachedir"

echo "== Refresh build-root repository indexes (xbps-install -Sy) =="
XBPS_ARCH="$target_arch" XBPS_TARGET_ARCH="$target_arch" \
  xbps-install -r "$masterdir" -c "$cachedir" -C etc/xbps.d -Sy

echo "== Preview available binary dependency upgrades (xbps-install -un) =="
XBPS_ARCH="$target_arch" XBPS_TARGET_ARCH="$target_arch" \
  xbps-install -r "$masterdir" -c "$cachedir" -C etc/xbps.d -un

if [ "$download_cache" = true ]; then
  echo "== Download available binary dependency upgrades into repocache only (xbps-install -uDy) =="
  XBPS_ARCH="$target_arch" XBPS_TARGET_ARCH="$target_arch" \
    xbps-install -r "$masterdir" -c "$cachedir" -C etc/xbps.d -uDy
  echo "Downloaded dependency upgrades are cached; they were not installed into the build root."
fi

echo "Binary dependency update check completed. Repository package templates were not checked or modified."
