#!/usr/bin/env bash
set -euo pipefail

template="srcpkgs/foot/template"
[[ -s "$template" ]] || {
  echo "Missing foot template: $template" >&2
  exit 1
}
bash -n "$template"

grep -Fxq 'pkgname=foot' "$template"
grep -Eq '^version=[0-9]+(\.[0-9]+)+$' "$template"
grep -Eq '^revision=[1-9][0-9]*$' "$template"
grep -Fq 'build_style=meson' "$template"
grep -Fq 'configure_args="-Doptimization=2 -Db_lto=true"' "$template"
grep -Fq 'archs="x86_64 x86_64-musl"' "$template"
grep -Fq 'CFLAGS+=" -march=skylake -mtune=skylake -fno-plt"' "$template"
grep -Fq 'foot-terminfo_package()' "$template"
grep -Fq 'vmove usr/share/terminfo' "$template"
grep -Fq 'fcft-devel libutf8proc-devel libxkbcommon-devel ncurses-devel tllist' "$template"
grep -Fq 'depends="${pkgname}-terminfo>=' "$template"
grep -Eq '^conf_files="(/etc/xdg/foot/foot\.ini|\$HOME/\.config/foot/foot\.ini)"

checksum="$(sed -n 's/^checksum=//p' "$template")"
[[ "$checksum" =~ ^[0-9a-f]{64}$ ]] || {
  echo "foot must have a lowercase SHA-256 checksum" >&2
  exit 1
}

echo "foot Wayland, terminfo, glibc/musl and Skylake checks passed"
 "$template"

checksum="$(sed -n 's/^checksum=//p' "$template")"
[[ "$checksum" =~ ^[0-9a-f]{64}$ ]] || {
  echo "foot must have a lowercase SHA-256 checksum" >&2
  exit 1
}

echo "foot Wayland, terminfo, glibc/musl and Skylake checks passed"
