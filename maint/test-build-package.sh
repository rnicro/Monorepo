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

[[ "$1" == "-A" ]] || {
  echo "expected -A target argument: $*" >&2
  exit 64
}
target_arch="$2"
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
    output="hostdir/binpkgs/brightnessctl-${version}_${revision}.${target_arch}.xbps"
    printf '%s\n' 'mock package for brightnessctl' > "$output"
    ;;
  "pkg dwl")
    test -f hostdir/bootstrap-complete
    version="$(sed -n 's/^version=//p' "$XBPS_TEST_REPO_ROOT/srcpkgs/dwl/template")"
    revision="$(sed -n 's/^revision=//p' "$XBPS_TEST_REPO_ROOT/srcpkgs/dwl/template")"
    printf '%s\n' 'mock dwl compositor' > "hostdir/binpkgs/dwl-${version}_${revision}.${target_arch}.xbps"
    ;;
  "pkg foot")
    test -f hostdir/bootstrap-complete
    version="$(sed -n 's/^version=//p' "$XBPS_TEST_REPO_ROOT/srcpkgs/foot/template")"
    revision="$(sed -n 's/^revision=//p' "$XBPS_TEST_REPO_ROOT/srcpkgs/foot/template")"
    printf '%s\n' 'mock foot executable' > "hostdir/binpkgs/foot-${version}_${revision}.${target_arch}.xbps"
    printf '%s\n' 'mock foot terminfo data' > "hostdir/binpkgs/foot-terminfo-${version}_${revision}.${target_arch}.xbps"
    ;;
  "pkg linux7.3")
    test -f hostdir/bootstrap-complete
    version="$(sed -n 's/^version=//p' "$XBPS_TEST_REPO_ROOT/srcpkgs/linux7.3/template")"
    revision="$(sed -n 's/^revision=//p' "$XBPS_TEST_REPO_ROOT/srcpkgs/linux7.3/template")"
    printf '%s\n' 'mock kernel package' > \
      "hostdir/binpkgs/linux7.3-${version}_${revision}.${target_arch}.xbps"
    printf '%s\n' 'mock kernel headers package' > \
      "hostdir/binpkgs/linux7.3-headers-${version}_${revision}.${target_arch}.xbps"
    ;;
  *)
    echo "unexpected xbps-src arguments: -A $target_arch $*" >&2
    exit 64
    ;;
esac
XBPS_SRC
chmod +x "$void_packages/xbps-src"

export PATH="$fake_bin:$PATH"
export XBPS_TARGET_ARCH=x86_64-musl
export DIST_DIR="$dist_dir"
export XBPS_TEST_REPO_ROOT="$repo_root"

# Build the same package for both ABIs and verify the architecture suffix.
version="$(sed -n 's/^version=//p' "$repo_root/srcpkgs/brightnessctl/template")"
revision="$(sed -n 's/^revision=//p' "$repo_root/srcpkgs/brightnessctl/template")"
for target_arch in x86_64 x86_64-musl; do
  export XBPS_TARGET_ARCH="$target_arch"
  bash "$repo_root/maint/build-package.sh" brightnessctl "$void_packages"
  brightnessctl_file="$dist_dir/brightnessctl-${version}_${revision}.${target_arch}.xbps"
  [[ -s "$void_packages/srcpkgs/brightnessctl/template" ]]
  [[ -f "$void_packages/hostdir/bootstrap-complete" ]]
  [[ -s "$brightnessctl_file" ]]
  grep -Fq 'mock package for brightnessctl' "$brightnessctl_file"
done

# Building one ABI must not overwrite or delete the other ABI's output.
[[ -s "$dist_dir/brightnessctl-${version}_${revision}.x86_64.xbps" ]]
[[ -s "$dist_dir/brightnessctl-${version}_${revision}.x86_64-musl.xbps" ]]

# A failed retry must remove the earlier architecture-specific output.
target_arch=x86_64-musl
export XBPS_TARGET_ARCH="$target_arch"
brightnessctl_file="$dist_dir/brightnessctl-${version}_${revision}.${target_arch}.xbps"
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
[[ -s "$dist_dir/brightnessctl-${version}_${revision}.x86_64.xbps" ]] || {
  echo "failed musl retry removed the valid glibc output" >&2
  exit 1
}

# The custom kernel recipe emits kernel and headers for both libc targets.
version="$(sed -n 's/^version=//p' "$repo_root/srcpkgs/linux7.3/template")"
revision="$(sed -n 's/^revision=//p' "$repo_root/srcpkgs/linux7.3/template")"
for target_arch in x86_64 x86_64-musl; do
  export XBPS_TARGET_ARCH="$target_arch"
  bash "$repo_root/maint/build-package.sh" linux7.3 "$void_packages"
  kernel_file="$dist_dir/linux7.3-${version}_${revision}.${target_arch}.xbps"
  headers_file="$dist_dir/linux7.3-headers-${version}_${revision}.${target_arch}.xbps"
  [[ -s "$kernel_file" ]]
  [[ -s "$headers_file" ]]
  grep -Fq 'mock kernel package' "$kernel_file"
  grep -Fq 'mock kernel headers package' "$headers_file"
done

# The kernel and headers from both ABIs must remain side-by-side.
for target_arch in x86_64 x86_64-musl; do
  [[ -s "$dist_dir/linux7.3-${version}_${revision}.${target_arch}.xbps" ]]
  [[ -s "$dist_dir/linux7.3-headers-${version}_${revision}.${target_arch}.xbps" ]]
done

# Foot emits a second package; the shared helper must copy both for both ABIs.
version="$(sed -n 's/^version=//p' "$repo_root/srcpkgs/foot/template")"
revision="$(sed -n 's/^revision=//p' "$repo_root/srcpkgs/foot/template")"
for target_arch in x86_64 x86_64-musl; do
  export XBPS_TARGET_ARCH="$target_arch"
  bash "$repo_root/maint/build-package.sh" foot "$void_packages"
  [[ -s "$dist_dir/foot-${version}_${revision}.${target_arch}.xbps" ]]
  [[ -s "$dist_dir/foot-terminfo-${version}_${revision}.${target_arch}.xbps" ]]
done

# dwl emits one compositor package for both supported ABIs.
version="$(sed -n 's/^version=//p' "$repo_root/srcpkgs/dwl/template")"
revision="$(sed -n 's/^revision=//p' "$repo_root/srcpkgs/dwl/template")"
for target_arch in x86_64 x86_64-musl; do
  export XBPS_TARGET_ARCH="$target_arch"
  bash "$repo_root/maint/build-package.sh" dwl "$void_packages"
  dwl_file="$dist_dir/dwl-${version}_${revision}.${target_arch}.xbps"
  [[ -s "$dwl_file" ]]
  grep -Fq 'mock dwl compositor' "$dwl_file"
done

echo "shared build helper overlay/bootstrap/artifact tests passed"
