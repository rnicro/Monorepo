#!/usr/bin/env bash
set -euo pipefail

packages=(aria2 brightnessctl dwl foot labwc librewolf linux7.3 tofi velotype wlsunset)

for package in "${packages[@]}"; do
  template="srcpkgs/$package/template"
  [[ -s "$template" ]] || {
    echo "$package: package template is missing" >&2
    exit 1
  }

  pkgname="$(sed -n 's/^pkgname=//p' "$template" | head -n 1)"
  version="$(sed -n 's/^version=//p' "$template" | head -n 1)"
  revision="$(sed -n 's/^revision=//p' "$template" | head -n 1)"

  [[ "$pkgname" == "$package" ]] || {
    echo "$package: pkgname does not match its directory ($pkgname)" >&2
    exit 1
  }
  [[ "$version" =~ ^[0-9]+(\.[0-9]+)+$ ]] || {
    echo "$package: invalid upstream version: $version" >&2
    exit 1
  }
  [[ "$revision" =~ ^[1-9][0-9]*$ ]] || {
    echo "$package: invalid package revision: $revision" >&2
    exit 1
  }

  grep -Fq 'archs="x86_64 x86_64-musl"' "$template" || {
    echo "$package: template must support both x86_64 glibc and musl targets" >&2
    exit 1
  }

  if [[ "$package" == "librewolf" ]]; then
    source_revision="$(sed -n 's/^_rev=//p' "$template" | head -n 1)"
    [[ "$source_revision" =~ ^[0-9]+$ ]] || {
      echo "librewolf: invalid upstream source revision: $source_revision" >&2
      exit 1
    }
  fi

  for field in short_desc maintainer license homepage distfiles; do
    grep -Eq "^[[:space:]]*$field[+]?=" "$template" || {
      echo "$package: required template field '$field' is missing" >&2
      exit 1
    }
  done

  checksum_count="$(sed -n '/^checksum=/,$p' "$template" | grep -Eo '[0-9a-f]{64}' | wc -l | tr -d ' ')"
  [[ "$checksum_count" -ge 1 ]] || {
    echo "$package: template has no 64-character SHA-256 checksum" >&2
    exit 1
  }

  printf '%-14s version=%-12s revision=%s\n' "$package" "$version" "$revision"
done

[[ ! -e srcpkgs/noctalia/template ]] || {
  echo "Noctalia has been removed from this package collection." >&2
  exit 1
}

# Keep package metadata in the template and central maintenance documentation.
# Per-package README files duplicated version/checksum information and drifted.
package_readme="$(find srcpkgs -mindepth 2 -maxdepth 2 -type f \
  \( -iname 'README.md' -o -iname 'README.*.md' \) -print -quit)"
[[ -z "$package_readme" ]] || {
  echo "Per-package README files are not maintained: $package_readme" >&2
  exit 1
}

echo "all ten package templates support glibc/musl and have valid metadata/checksums"
