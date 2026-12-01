#!/bin/sh
set -eu

template="srcpkgs/labwc/template"
[ -s "$template" ] || { echo "Missing labwc template: $template" >&2; exit 1; }

grep -Eq '^pkgname=labwc$' "$template"
grep -Eq '^version=[0-9]+\.[0-9]+\.[0-9]+$' "$template"
grep -Eq '^revision=[0-9]+$' "$template"
grep -Fq 'build_style=meson' "$template"
grep -Fq 'wlroots0.20-devel' "$template"
grep -Fq -- '-Dxwayland=disabled' "$template"
if grep -Eq 'xorg-server-xwayland|xwayland=enabled' "$template"; then
    echo "labwc must not enable or depend on Xwayland" >&2
    exit 1
fi
grep -Fq -- '-Dsystemd-session=disabled' "$template"
grep -Fq 'archs="x86_64 x86_64-musl"' "$template"
grep -Fq 'configure_args="-Doptimization=2 -Db_lto=true' "$template"
grep -Fq 'CFLAGS+=" -march=skylake -mtune=skylake -fno-plt"' "$template"

checksum="$(sed -n 's/^checksum=//p' "$template")"
checksum_length="$(printf '%s' "$checksum" | wc -c | tr -d ' ')"
[ "$checksum_length" -eq 64 ] || {
    echo "Expected a 64-character source SHA-256 checksum." >&2
    exit 1
}
case "$checksum" in
    *[!0-9a-f]*)
        echo "labwc checksum must be lowercase hexadecimal." >&2
        exit 1
        ;;
esac

echo "labwc release, wlroots ABI and Wayland session checks passed"
