#!/usr/bin/env bash
set -euo pipefail

template="${1:-srcpkgs/linux7.3/template}"
[ -s "$template" ] || { echo "Missing package template: $template" >&2; exit 1; }
bash -n "$template"

pkgname="$(sed -n 's/^pkgname=//p' "$template")"
version="$(sed -n 's/^version=//p' "$template")"
revision="$(sed -n 's/^revision=//p' "$template")"
[[ "$pkgname" == linux7.3 ]]
[[ "$version" =~ ^[0-9]+\.[0-9]+\.(rc[0-9]+|[0-9]+)$ ]]
[[ "$revision" =~ ^[1-9][0-9]*$ ]]
grep -Fq 'archs="x86_64 x86_64-musl"' "$template"
grep -Fq 'export KCFLAGS="-march=skylake -mtune=skylake -ffile-prefix-map=$wrksrc=."' "$template"
grep -Fq 'local makejobs="-j2"' "$template" || {
    echo "kernel compilation must be capped at two parallel jobs to protect objtool memory" >&2
    exit 1
}
grep -Fq 'dotconfig-custom' "$template"
[ -s srcpkgs/linux7.3/files/x86_64-dotconfig-custom ]
[ -s srcpkgs/linux7.3/files/60-hp-pavilion-hdd-bfq.rules ]
grep -Fq 'vinstall ${FILESDIR}/60-hp-pavilion-hdd-bfq.rules 644 usr/lib/udev/rules.d' "$template"
if grep -A4 '^post_install()' "$template" | grep -Fq 'vinstall'; then
    echo "BFQ udev rule must be installed during do_install, not post_install" >&2
    exit 1
fi
grep -Fq 'Install the HDD-specific scheduler rule into the package payload' "$template"
grep -Fq 'IOSCHED_BFQ' srcpkgs/linux7.3/files/validate-config.sh
grep -Fq 'ZRAM_BACKEND_LZ4' srcpkgs/linux7.3/files/validate-config.sh
grep -Fq 'validate-config.sh' "$template"

checksums="$(sed -n '/^checksum="/,/"/p' "$template" | grep -Eo '[0-9a-f]{64}')"
[[ "$(printf '%s\n' "$checksums" | wc -l)" -eq 2 ]]
grep -Fq '87363c24f10e06321eb362765521094e94471f6bff8bce2d6b3e40f39f004953' <<< "$checksums"
grep -Fq '7a53f55a22c96e36e092bc48b503762825fcb8992c24cae7dc25be5175ead9dc' <<< "$checksums"

sh srcpkgs/linux7.3/files/validate-config.sh srcpkgs/linux7.3/files/x86_64-dotconfig-custom
echo "linux7.3 x86_64 glibc/musl template and kernel configuration checks passed"
