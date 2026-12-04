#!/usr/bin/env bash
set -euo pipefail

# Exercise the shared build entry point without network access or a real compiler.
repo_root="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
fake_bin="$tmp/bin"
void_packages="$tmp/void-packages"
dist_dir="$tmp/dist"
mkdir -p "$fake_bin" "$void_packages/hostdir" "$dist_dir"

cat > "$fake_bin/xbps-install" <<'XBPS_INSTALL'
#!/bin/sh
exit 0
XBPS_INSTALL
chmod +x "$fake_bin/xbps-install"

cat > "$void_packages/xbps-src" <<'XBPS_SRC'
#!/usr/bin/env bash
set -euo pipefail
[[ "${XBPS_CCACHE:-}" == "1" ]] || {
  echo "XBPS_CCACHE must be enabled for every package build" >&2
  exit 65
}
[[ "$1" == "-A" && "$2" == "x86_64-musl" ]] || {
  echo "build helper did not select x86_64-musl: $*" >&2
  exit 64
}
shift 2
case "$*" in
  "binary-bootstrap")
    mkdir -p hostdir/binpkgs
    : > hostdir/bootstrap-complete
    ;;
  "pkg brightnessctl")
    test -f hostdir/bootstrap-complete
    if [[ "${XBPS_TEST_FAIL_PACKAGE:-}" == brightnessctl ]]; then
      echo "simulated package build failure" >&2
      exit 77
    fi
    version="$(sed -n 's/^version=//p' "$XBPS_TEST_REPO_ROOT/srcpkgs/brightnessctl/template")"
    revision="$(sed -n 's/^revision=//p' "$XBPS_TEST_REPO_ROOT/srcpkgs/brightnessctl/template")"
    printf '%s\n' 'mock brightnessctl package' > "hostdir/binpkgs/brightnessctl-${version}_${revision}.x86_64-musl.xbps"
    ;;
  "pkg dwl")
    test -f hostdir/bootstrap-complete
    version="$(sed -n 's/^version=//p' "$XBPS_TEST_REPO_ROOT/srcpkgs/dwl/template")"
    revision="$(sed -n 's/^revision=//p' "$XBPS_TEST_REPO_ROOT/srcpkgs/dwl/template")"
    printf '%s\n' 'mock dwl compositor' > "hostdir/binpkgs/dwl-${version}_${revision}.x86_64-musl.xbps"
    ;;
  "pkg foot")
    test -f hostdir/bootstrap-complete
    version="$(sed -n 's/^version=//p' "$XBPS_TEST_REPO_ROOT/srcpkgs/foot/template")"
    revision="$(sed -n 's/^revision=//p' "$XBPS_TEST_REPO_ROOT/srcpkgs/foot/template")"
    printf '%s\n' 'mock foot executable' > "hostdir/binpkgs/foot-${version}_${revision}.x86_64-musl.xbps"
    printf '%s\n' 'mock foot terminfo data' > "hostdir/binpkgs/foot-terminfo-${version}_${revision}.x86_64-musl.xbps"
    ;;
  "pkg linux7.3")
    test -f hostdir/bootstrap-complete
    version="$(sed -n 's/^version=//p' "$XBPS_TEST_REPO_ROOT/srcpkgs/linux7.3/template")"
    revision="$(sed -n 's/^revision=//p' "$XBPS_TEST_REPO_ROOT/srcpkgs/linux7.3/template")"
    printf '%s\n' 'mock kernel package' > "hostdir/binpkgs/linux7.3-${version}_${revision}.x86_64-musl.xbps"
    printf '%s\n' 'mock kernel headers package' > "hostdir/binpkgs/linux7.3-headers-${version}_${revision}.x86_64-musl.xbps"
    ;;
  *)
    echo "unexpected xbps-src arguments: $*" >&2
    exit 64
    ;;
esac
XBPS_SRC
chmod +x "$void_packages/xbps-src"

export PATH="$fake_bin:$PATH"
export XBPS_TARGET_ARCH=x86_64-musl
export DIST_DIR="$dist_dir"
export XBPS_TEST_REPO_ROOT="$repo_root"

# Reject unsupported target architectures before attempting a build.
if XBPS_TARGET_ARCH=unsupported bash "$repo_root/maint/build-package.sh" brightnessctl "$void_packages"; then
  echo "build helper accepted an unsupported target" >&2
  exit 1
fi

version="$(sed -n 's/^version=//p' "$repo_root/srcpkgs/brightnessctl/template")"
revision="$(sed -n 's/^revision=//p' "$repo_root/srcpkgs/brightnessctl/template")"
bash "$repo_root/maint/build-package.sh" brightnessctl "$void_packages"
brightnessctl_file="$dist_dir/brightnessctl-${version}_${revision}.x86_64-musl.xbps"
[[ -s "$void_packages/srcpkgs/brightnessctl/template" ]]
[[ -f "$void_packages/hostdir/bootstrap-complete" ]]
[[ -s "$brightnessctl_file" ]]
grep -Fq 'mock brightnessctl package' "$brightnessctl_file"

# A failed retry must remove the earlier musl output.
printf '%s\n' 'stale package from an earlier run' > "$brightnessctl_file"
export XBPS_TEST_FAIL_PACKAGE=brightnessctl
if bash "$repo_root/maint/build-package.sh" brightnessctl "$void_packages"; then
  echo "the simulated package failure unexpectedly succeeded" >&2
  exit 1
fi
unset XBPS_TEST_FAIL_PACKAGE
[[ ! -e "$brightnessctl_file" ]] || {
  echo "stale XBPS output survived a failed build attempt" >&2
  exit 1
}

# The custom kernel recipe emits the kernel and headers for musl.
version="$(sed -n 's/^version=//p' "$repo_root/srcpkgs/linux7.3/template")"
revision="$(sed -n 's/^revision=//p' "$repo_root/srcpkgs/linux7.3/template")"
bash "$repo_root/maint/build-package.sh" linux7.3 "$void_packages"
kernel_file="$dist_dir/linux7.3-${version}_${revision}.x86_64-musl.xbps"
headers_file="$dist_dir/linux7.3-headers-${version}_${revision}.x86_64-musl.xbps"
[[ -s "$kernel_file" && -s "$headers_file" ]]
grep -Fq 'mock kernel package' "$kernel_file"
grep -Fq 'mock kernel headers package' "$headers_file"

# Foot emits a second package; the helper must copy both outputs.
version="$(sed -n 's/^version=//p' "$repo_root/srcpkgs/foot/template")"
revision="$(sed -n 's/^revision=//p' "$repo_root/srcpkgs/foot/template")"
bash "$repo_root/maint/build-package.sh" foot "$void_packages"
[[ -s "$dist_dir/foot-${version}_${revision}.x86_64-musl.xbps" ]]
[[ -s "$dist_dir/foot-terminfo-${version}_${revision}.x86_64-musl.xbps" ]]

# dwl emits one compositor package.
version="$(sed -n 's/^version=//p' "$repo_root/srcpkgs/dwl/template")"
revision="$(sed -n 's/^revision=//p' "$repo_root/srcpkgs/dwl/template")"
bash "$repo_root/maint/build-package.sh" dwl "$void_packages"
dwl_file="$dist_dir/dwl-${version}_${revision}.x86_64-musl.xbps"
[[ -s "$dwl_file" ]]
grep -Fq 'mock dwl compositor' "$dwl_file"

echo "musl build helper overlay/bootstrap/artifact tests passed"
