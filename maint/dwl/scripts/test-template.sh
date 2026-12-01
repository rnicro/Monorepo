#!/usr/bin/env bash
set -euo pipefail

template="srcpkgs/dwl/template"
files_dir="srcpkgs/dwl/files"
[[ -s "$template" ]] || {
  echo "Missing dwl template: $template" >&2
  exit 1
}
bash -n "$template"

grep -Fxq 'pkgname=dwl' "$template"
grep -Fxq 'version=0.9.20261201.102658' "$template"
grep -Fxq 'revision=1' "$template"
grep -Fq 'build_style=gnu-makefile' "$template"
grep -Fq 'wlroots0.20-devel' "$template"
grep -Fq 'wayland-protocols' "$template"
grep -Fq 'archs="x86_64 x86_64-musl"' "$template"
grep -Fq 'CFLAGS+=" -march=skylake -mtune=skylake -fno-plt"' "$template"
grep -Fq 'make ${makejobs} CFLAGS="${CFLAGS}" LDFLAGS="${LDFLAGS}"' "$template"
if grep -Eq 'VERSION=|_VERSION|0\.10' "$template"; then
  echo "dwl: package metadata must not override the archive's upstream 0.9 version" >&2
  exit 1
fi
grep -Fq 'raw.githubusercontent.com/rnicro/setup/6c047483507d0cfdb71137a5ae31b8e48f16e531/HOME/dwl.tar' "$template"

checksum="$(sed -n 's/^checksum=//p' "$template")"
[[ "$checksum" == "75066d97f97a6d85dd059aa820050eed5e08f2d113c4c2c0a3f699c948398744" ]]

for file in LICENSE LICENSE.dwm LICENSE.sway LICENSE.tinywl dwl.desktop; do
  [[ -s "$files_dir/$file" ]] || {
    echo "Missing dwl packaging file: $file" >&2
    exit 1
  }
done

grep -Fq '[Desktop Entry]' "$files_dir/dwl.desktop"
grep -Fq 'Exec=dwl' "$files_dir/dwl.desktop"
echo "dwl 0.9 archive version, timestamp, source pin, checksum, session entry and license checks passed"
